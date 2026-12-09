import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format/price_format.dart';
import '../../core/l10n/checkout_strings.dart';
import '../../core/l10n/doory_strings.dart';
import '../../core/l10n/shop_strings.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_typography.dart';
import '../../core/util/uuid.dart';
import '../../core/widgets/ui_kit.dart';
import '../../data/account/account_scope.dart';
import '../../data/account/address_marks.dart';
import '../../data/checkout/neighborhood_centroids.dart';
import '../../data/models/commerce_models.dart';
import '../../data/repositories/commerce/commerce_providers.dart';
import '../../data/repositories/commerce/mock_repositories.dart';
import '../../data/repositories/providers.dart';
import '../account/account_providers.dart';
import '../addresses/address_mark_note.dart';
import '../auth/session_controller.dart';
import '../cart/cart_controller.dart';
import '../cart/cart_line_row.dart';
import '../cart/cart_selection.dart';
import '../cart/cart_widgets.dart';
import 'checkout_otp_sheet.dart';
import 'checkout_providers.dart';
import 'checkout_widgets.dart';

/// Checkout (MD-22): «العنوان» → «الدفع» → «تم!» over the ticked lines (the
/// rest are parked on the device and come back when this page closes).
///
/// Signed in: saved addresses. Guest: an inline delivery form, then a
/// 6-digit SMS check (`purpose: checkout`) that signs the buyer in, saves
/// the name and address, and attaches the cart. The order is real:
/// `POST /checkouts` + Idempotency-Key, then COD `POST /checkouts/{id}/payment`.
// BACKEND: AVAILABLE POST /checkouts, POST /checkouts/{id}/payment,
// /addresses, /auth/otp(+verify, purpose checkout), PATCH /me, attach.
// BACKEND: MISSING guest order without OTP, per-store delivery method, notes,
// card payment, line selection (parking stands in).
class CheckoutScreen extends ConsumerStatefulWidget {
  const CheckoutScreen({super.key});

  @override
  ConsumerState<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends ConsumerState<CheckoutScreen> {
  final _pages = PageController();
  final _scroll1 = ScrollController();
  int _step = 0;

  // Delivery.
  DeliveryMethod _method = DeliveryMethod.standard;
  DeliverySlot? _slot;
  PickupPoint? _point;
  bool _methodError = false;
  int? _addressId;

  // Guest form.
  final _guestForm = GlobalKey<FormState>();
  final _agreeKey = GlobalKey();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _landmark = TextEditingController();
  Neighborhood? _hood;
  int? _draftHoodId;
  // BACKEND: AVAILABLE, sent as `label` (MD-25).
  final _label = TextEditingController();
  // BACKEND: MISSING, device only (AddressMarksController).
  final _mark = TextEditingController();
  String? _hoodError;

  // Payment.
  String _payment = 'cod';
  bool _agreed = false;
  bool _agreeError = false;
  bool _showItems = false;
  final _notes = TextEditingController();

  // Order.
  String? _orderKey;
  String? _payKey;
  CheckoutResult? _created;
  bool _busy = false;
  bool _completed = false;
  late final CartParking _parking;
  late final GuestCheckoutDraftStore _draftStore;

  @override
  void initState() {
    super.initState();
    _parking = ref.read(cartParkingProvider);
    _draftStore = ref.read(guestCheckoutDraftProvider);
    final draft = _draftStore.read();
    _name.text = draft.name;
    _phone.text = draft.phone;
    _landmark.text = draft.landmark;
    _draftHoodId = draft.neighborhoodId;
    _label.text = draft.label;
    _mark.text = draft.mark;
    WidgetsBinding.instance.addPostFrameCallback((_) => _guard());
  }

  /// An empty selection goes back to the cart.
  void _guard() {
    if (!mounted) return;
    // Under /checkout/success this page is built again with an empty cart.
    if (ModalRoute.of(context)?.isCurrent == false) return;
    final cart = ref.read(cartProvider);
    if (cart.loading) return;
    if (!cart.snapshot.lines.any((line) => line.purchasable)) {
      context.go('/cart');
    }
  }

  @override
  void dispose() {
    _saveDraft();
    if (!_completed) _parking.restore();
    _pages.dispose();
    _scroll1.dispose();
    _name.dispose();
    _phone.dispose();
    _landmark.dispose();
    _label.dispose();
    _mark.dispose();
    _notes.dispose();
    super.dispose();
  }

  void _saveDraft() {
    if (_completed) return;
    _draftStore.save(
      GuestCheckoutDraft(
        name: _name.text.trim(),
        phone: _phone.text.trim(),
        neighborhoodId: _hood?.id ?? _draftHoodId,
        landmark: _landmark.text.trim(),
        label: _label.text.trim(),
        mark: _mark.text.trim(),
      ),
    );
  }

  void _go(int step) {
    setState(() => _step = step);
    _pages.animateToPage(
      step,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  // ------------------------------------------------------------ Step 1

  BuyerAddress? _address(List<BuyerAddress> items) {
    if (items.isEmpty) return null;
    return items.where((item) => item.id == _addressId).firstOrNull ??
        items.where((item) => item.isDefault).firstOrNull ??
        items.first;
  }

  bool _closed(int? neighborhoodId) {
    final hoods = ref.read(neighborhoodsProvider).asData?.value ?? const [];
    final hood = hoods.where((h) => h.id == neighborhoodId).firstOrNull;
    return hood != null && !hood.isOpen;
  }

  int? get _neighborhoodId {
    if (ref.read(sessionProvider).signedIn) {
      final list = ref.read(addressesProvider).asData?.value ?? const [];
      return _address(list)?.neighborhoodId;
    }
    return _hood?.id ?? _draftHoodId;
  }

  Future<void> _pickMethod(DeliveryMethod method) async {
    setState(() {
      _method = method;
      _methodError = false;
    });
    if (method == DeliveryMethod.scheduled) {
      final slot = await showSlotSheet(
        context,
        neighborhoodId: _neighborhoodId,
        selected: _slot,
      );
      if (slot != null && mounted) setState(() => _slot = slot);
    } else if (method == DeliveryMethod.pickupPoint) {
      final points =
          ref.read(checkoutPickupPointsProvider).asData?.value ?? const [];
      final point = await showPickupSheet(context, points, selected: _point);
      if (point != null && mounted) setState(() => _point = point);
    }
  }

  Future<void> _pickHood() async {
    final hoods = await ref.read(neighborhoodsProvider.future);
    if (!mounted) return;
    final picked = await showDoorySheet<Neighborhood>(
      context,
      title: CheckoutStrings.chooseNeighborhood,
      builder: (_) => _NeighborhoodSheet(hoods: hoods, selected: _hood),
    );
    if (picked != null && mounted) {
      setState(() {
        _hood = picked;
        _hoodError = null;
      });
    }
  }

  Future<void> _changeAddress(List<BuyerAddress> items) async {
    final current = _address(items);
    final marks = ref.read(addressMarksProvider);
    final picked = await showDoorySheet<int>(
      context,
      title: CheckoutStrings.deliveryAddress,
      builder: (sheetContext) => ListView(
        shrinkWrap: true,
        children: [
          for (final item in items)
            ListTile(
              key: ValueKey('checkout-address-${item.id}'),
              minTileHeight: 64,
              leading: Icon(
                item.id == current?.id
                    ? Icons.radio_button_checked
                    : Icons.radio_button_off,
                color: item.id == current?.id
                    ? DooryColors.primary
                    : DooryColors.borderControl,
              ),
              title: Text(item.title),
              subtitle: Text(
                [
                  item.summary,
                  if (marks[item.id] != null)
                    '${CheckoutStrings.addressMark}: ${marks[item.id]}',
                ].join('\n'),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () => Navigator.of(sheetContext).pop(item.id),
            ),
          ListTile(
            leading: const Icon(
              Icons.add_location_alt_outlined,
              color: DooryColors.primary,
            ),
            title: const Text(
              CheckoutStrings.addNewAddress,
              style: TextStyle(color: DooryColors.primary),
            ),
            onTap: () => Navigator.of(sheetContext).pop(-1),
          ),
        ],
      ),
    );
    if (!mounted || picked == null) return;
    if (picked == -1) {
      await _addAddress();
    } else {
      setState(() => _addressId = picked);
    }
  }

  Future<void> _addAddress() async {
    await context.push('/addresses/new?return=checkout');
    if (!mounted) return;
    ref.invalidate(addressesProvider);
  }

  String? _validateMethod() {
    if (_method == DeliveryMethod.scheduled && _slot == null) {
      return CheckoutStrings.pickSlot;
    }
    if (_method == DeliveryMethod.pickupPoint && _point == null) {
      return CheckoutStrings.pickPointTitle;
    }
    return null;
  }

  Future<void> _continue() async {
    if (_busy) return;
    final methodError = _validateMethod();
    setState(() => _methodError = methodError != null);
    final signedIn = ref.read(sessionProvider).signedIn;
    if (signedIn) {
      final items = ref.read(addressesProvider).asData?.value ?? const [];
      final address = _address(items);
      if (address == null) {
        showToast(context, ShopStrings.chooseAddress);
        return;
      }
      if (_closed(address.neighborhoodId)) {
        showToast(context, CheckoutStrings.closedHood);
        return;
      }
      if (methodError != null) {
        showToast(context, methodError);
        return;
      }
      _addressId = address.id;
      _orderKey = null;
      _go(1);
      return;
    }
    // Guest.
    final hoods = ref.read(neighborhoodsProvider).asData?.value ?? const [];
    _hood ??= hoods.where((h) => h.id == _draftHoodId).firstOrNull;
    final formOk = _guestForm.currentState?.validate() ?? false;
    setState(() {
      _hoodError = _hood == null
          ? CheckoutStrings.chooseNeighborhood
          : !_hood!.isOpen
          ? CheckoutStrings.closedHood
          : null;
    });
    if (!formOk || _hoodError != null || methodError != null) {
      _scroll1.animateTo(
        0,
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
      );
      return;
    }
    _saveDraft();
    final phone = normalizeSyrianMobile(_phone.text)!;
    final before = {
      for (final line in ref.read(cartProvider).snapshot.lines)
        CartSelectionController.itemKey(line.productId, line.productOptionId),
    };
    final verified = await showCheckoutOtpSheet(context, phone);
    if (!verified || !mounted) return;
    setState(() => _busy = true);
    try {
      await _becomeBuyer(before);
    } catch (error) {
      if (mounted) showToast(context, accountErrorMessage(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// After the OTP: name (only when the account has none), address, attach.
  Future<void> _becomeBuyer(Set<String> before) async {
    final session = ref.read(sessionProvider);
    final name = _name.text.trim();
    if ((session.user?.name ?? '').trim().isEmpty && name.isNotEmpty) {
      try {
        await ref.read(sessionProvider.notifier).updateName(name);
      } catch (_) {
        // The order does not need the name; keep going.
      }
    }
    final point = NeighborhoodCentroids.of(_hood!.id);
    final saved = await ref
        .read(addressRepositoryProvider)
        .save(
          BuyerAddress(
            id: 0,
            lat: point.lat,
            lng: point.lng,
            label: _label.text.trim(),
            landmark: _landmark.text.trim(),
            neighborhoodId: _hood!.id,
          ),
        );
    ref.invalidate(addressesProvider);
    final newest = saved.isEmpty
        ? null
        : saved.reduce((a, b) => a.id >= b.id ? a : b);
    _addressId = newest?.id;
    if (newest != null) {
      await ref.read(addressMarksProvider.notifier).set(newest.id, _mark.text);
    }
    // The account cart attaches the guest cart on its first read.
    await ref.read(cartProvider.notifier).reload();
    if (!mounted) return;
    final extra = [
      for (final line in ref.read(cartProvider).snapshot.lines)
        if (!before.contains(
          CartSelectionController.itemKey(line.productId, line.productOptionId),
        ))
          line,
    ];
    if (extra.isNotEmpty) {
      await _parking.park(extra);
      if (!mounted) return;
      final review = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text(CheckoutStrings.addedOld),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(CheckoutStrings.addedOldBody),
              const SizedBox(height: 8),
              for (final line in extra.take(5))
                Text('• ${line.productName}', maxLines: 1),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text(CheckoutStrings.reviewCart),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text(CheckoutStrings.continueLabel),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (review == true) {
        context.go('/cart');
        return;
      }
    }
    _orderKey = null;
    _go(1);
  }

  // ------------------------------------------------------------ Step 2

  Future<void> _confirm() async {
    if (_busy) return;
    if (!_agreed) {
      setState(() => _agreeError = true);
      // Bring the agreement and its message into view.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final target = _agreeKey.currentContext;
        if (target == null || !target.mounted) return;
        Scrollable.ensureVisible(
          target,
          alignment: 0.5,
          duration: const Duration(milliseconds: 250),
        );
      });
      return;
    }
    final cart = ref.read(cartProvider);
    final shown = cart.summary.grandTotalSyp;
    final repo = ref.read(checkoutRepositoryProvider);
    final publicId = cart.publicId;
    if (!repo.isSample && publicId == null) {
      showToast(context, CheckoutStrings.cartExpired);
      context.go('/cart');
      return;
    }
    if (_addressId == null && !repo.isSample) {
      _go(0);
      return;
    }
    _orderKey ??= uuidV4();
    setState(() => _busy = true);
    final navigator = Navigator.of(context);
    showPlacingOverlay(context);
    try {
      if (repo is MockCheckoutRepository) repo.sampleCart = cart.summary;
      final created = _created ??= await repo.placeOrder(
        cartPublicId: publicId ?? 'sample',
        addressId: _addressId ?? 0,
        method: _method,
        idempotencyKey: _orderKey!,
        deliverySlotId: _method == DeliveryMethod.scheduled
            ? int.tryParse(_slot?.id ?? '')
            : null,
        pickupPointId: _method == DeliveryMethod.pickupPoint
            ? _point?.id
            : null,
      );
      final amount = created.grandTotalSyp ?? shown;
      if (_payment == 'cod' && !repo.isSample && amount != null) {
        _payKey ??= uuidV4();
        await repo.pay(
          checkoutPublicId: created.publicId,
          method: 'cod',
          amountSyp: amount,
          idempotencyKey: _payKey!,
        );
      }
      if (!mounted) return;
      navigator.pop();
      if (shown != null &&
          created.grandTotalSyp != null &&
          created.grandTotalSyp != shown) {
        await showDialog<void>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text(CheckoutStrings.priceChanged),
            content: Text(
              CheckoutStrings.newTotal(formatSyp(created.grandTotalSyp!)),
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text(CheckoutStrings.continueLabel),
              ),
            ],
          ),
        );
      }
      await _finish(created);
    } catch (error) {
      if (!mounted) return;
      navigator.pop();
      setState(() => _busy = false);
      await _failed(error);
    }
  }

  Future<void> _finish(CheckoutResult created) async {
    _completed = true;
    ref.read(lastCheckoutProvider.notifier).state = created.withPaymentMethod(
      _payment,
    );
    ref.read(lastPaymentMethodProvider.notifier).state = _payment;
    await ref.read(cartProvider.notifier).afterCheckout();
    await _parking.restore();
    await _draftStore.clear();
    if (!mounted) return;
    context.go('/checkout/success');
  }

  Future<void> _failed(Object error) async {
    if (error is ApiException) {
      switch (error.kind) {
        case ApiFailureKind.unauthorized:
          _created = null;
          showToast(context, CheckoutStrings.sessionEnded);
          _go(0);
          return;
        case ApiFailureKind.notFound:
        case ApiFailureKind.forbidden:
          if (_created == null) {
            showToast(context, CheckoutStrings.cartExpired);
            context.go('/cart');
            return;
          }
        case ApiFailureKind.validation:
          if (_created != null) break;
          await _validationFailed(error);
          return;
        default:
          break;
      }
    }
    if (!mounted) return;
    showToast(
      context,
      CheckoutStrings.placeFailed,
      actionLabel: DooryStrings.retry,
      onAction: _confirm,
    );
  }

  Future<void> _validationFailed(ApiException error) async {
    final message = error.message;
    if (error.fieldErrors.containsKey('delivery_slot_id')) {
      final slot = await showSlotSheet(
        context,
        neighborhoodId: _neighborhoodId,
        notice: CheckoutStrings.slotTaken,
      );
      if (mounted) {
        setState(() {
          _slot = slot;
          _orderKey = null;
        });
      }
      return;
    }
    if (error.fieldErrors.containsKey('address_id')) {
      showToast(context, CheckoutStrings.closedHood);
      _go(0);
      return;
    }
    // Stock: the failing lines are not listed; re-read and take the
    // unavailable ones.
    // BACKEND: MISSING errors.lines[] {line_id, available_qty}.
    await ref.read(cartProvider.notifier).reload();
    if (!mounted) return;
    final gone = [
      for (final line in ref.read(cartProvider).snapshot.lines)
        if (!line.purchasable) line,
    ];
    final choice = await showOutOfStockSheet(context, gone, message: message);
    if (!mounted) return;
    if (choice == OutOfStockChoice.removeAndContinue) {
      for (final line in gone) {
        await ref.read(cartProvider.notifier).remove(line.id);
      }
      _orderKey = null;
    } else if (choice == OutOfStockChoice.backToCart) {
      context.go('/cart');
    }
  }

  // ------------------------------------------------------------ Build

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartProvider);
    final summary = cart.summary;
    final signedIn = ref.watch(sessionProvider.select((s) => s.signedIn));
    final status = ref.watch(metaStatusProvider).asData?.value;
    final maintenance = status?.maintenanceActive ?? false;
    return PopScope(
      canPop: _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _step > 0) _go(_step - 1);
      },
      child: Scaffold(
        backgroundColor: DooryColors.surfaceSubtle,
        appBar: AppBar(
          backgroundColor: DooryColors.surface,
          automaticallyImplyLeading: false,
          leading: IconButton(
            key: const ValueKey('checkout-close'),
            tooltip: DooryStrings.close,
            icon: const Icon(Icons.close),
            onPressed: () =>
                context.canPop() ? context.pop() : context.go('/cart'),
          ),
          title: Text(
            CheckoutStrings.title,
            style: DooryTypography.page(context).copyWith(fontSize: 18),
          ),
        ),
        body: Column(
          children: [
            CheckoutStepper(current: _step),
            Expanded(
              child: PageView(
                controller: _pages,
                physics: const NeverScrollableScrollPhysics(),
                children: [
                  _addressStep(context, cart, signedIn),
                  _paymentStep(context, cart),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: _step == 0
            ? CheckoutStepBar(
                total: summary.grandTotalSyp,
                label: CheckoutStrings.saveAndContinue,
                actionKey: const ValueKey('checkout-continue'),
                onPressed: _busy ? null : _continue,
              )
            : CheckoutStepBar(
                total: summary.grandTotalSyp,
                label: CheckoutStrings.confirm,
                actionKey: const ValueKey('checkout-confirm'),
                note: maintenance
                    ? (status?.maintenanceMessageAr ?? DooryStrings.retry)
                    : null,
                onPressed: _busy || maintenance ? null : _confirm,
              ),
      ),
    );
  }

  Widget _addressStep(BuildContext context, CartState cart, bool signedIn) {
    return ListView(
      key: const ValueKey('checkout-step-address'),
      controller: _scroll1,
      padding: const EdgeInsetsDirectional.only(bottom: 16),
      children: [
        if (signedIn) _signedInAddress(context) else _guestDetails(context),
        _deliverySection(context, cart),
      ],
    );
  }

  Widget _signedInAddress(BuildContext context) {
    final async = ref.watch(addressesProvider);
    final items = async.asData?.value ?? const <BuyerAddress>[];
    final user = ref.watch(sessionProvider.select((s) => s.user));
    final address = _address(items);
    final closed = address != null && _closed(address.neighborhoodId);
    final mark = address == null
        ? null
        : ref.watch(addressMarksProvider)[address.id];
    return CheckoutSection(
      title: CheckoutStrings.deliveryAddress,
      child: async.isLoading && items.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : address == null
          ? Column(
              children: [
                const Icon(
                  Icons.location_off_outlined,
                  size: 32,
                  color: DooryColors.textMuted,
                ),
                const SizedBox(height: 8),
                Text(
                  CheckoutStrings.noAddresses,
                  textAlign: TextAlign.center,
                  style: DooryTypography.body(context),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 44,
                  child: DooryOutlineButton(
                    label: CheckoutStrings.addAddress,
                    onPressed: _addAddress,
                  ),
                ),
              ],
            )
          : Container(
              key: const ValueKey('checkout-address-card'),
              padding: const EdgeInsetsDirectional.all(12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: closed ? DooryColors.danger : DooryColors.primary,
                  width: 1.5,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.location_on,
                        size: 20,
                        color: DooryColors.primary,
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          address.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: DooryTypography.labelStrong(context),
                        ),
                      ),
                      if (address.isDefault) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsetsDirectional.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: DooryColors.primarySubtle,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            CheckoutStrings.isDefault,
                            style: DooryTypography.cardMeta(
                              context,
                              color: DooryColors.primary,
                            ).copyWith(fontSize: 11),
                          ),
                        ),
                      ],
                      const Spacer(),
                      TextButton(
                        key: const ValueKey('checkout-address-change'),
                        onPressed: () => _changeAddress(items),
                        child: const Text(CheckoutStrings.change),
                      ),
                    ],
                  ),
                  if (user != null)
                    Text(
                      [
                        if (user.name.isNotEmpty) user.name,
                        if (user.phone.isNotEmpty) formatPhone(user.phone),
                      ].join(' · '),
                      style: DooryTypography.cardMeta(
                        context,
                        color: DooryColors.textSecondary,
                      ),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    address.summary,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: DooryTypography.body(context).copyWith(fontSize: 13),
                  ),
                  if (mark != null)
                    Text(
                      '${CheckoutStrings.addressMark}: $mark',
                      key: const ValueKey('checkout-address-mark'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: DooryTypography.cardMeta(
                        context,
                        color: DooryColors.textSecondary,
                      ),
                    ),
                  if (closed)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(top: 4),
                      child: Text(
                        CheckoutStrings.closedHood,
                        style: DooryTypography.cardMeta(
                          context,
                          color: DooryColors.danger,
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }

  Widget _guestDetails(BuildContext context) {
    final hoods = ref.watch(neighborhoodsProvider).asData?.value ?? const [];
    final hood = _hood ?? hoods.where((h) => h.id == _draftHoodId).firstOrNull;
    InputDecoration field(String label, {String? hint, Widget? prefix}) =>
        InputDecoration(
          labelText: label,
          hintText: hint,
          prefixIcon: prefix,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
        );
    return CheckoutSection(
      title: CheckoutStrings.deliveryDetails,
      child: Form(
        key: _guestForm,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              key: const ValueKey('checkout-login-row'),
              onTap: () => context.push('/login?next=/checkout&back=1'),
              child: SizedBox(
                height: 44,
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        '${CheckoutStrings.haveAccount} ',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: DooryTypography.body(context),
                      ),
                    ),
                    Flexible(
                      child: Text(
                        CheckoutStrings.login,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: DooryTypography.labelStrong(context)
                            .copyWith(color: DooryColors.primary),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            TextFormField(
              key: const ValueKey('checkout-name'),
              controller: _name,
              maxLength: 120,
              decoration: field(CheckoutStrings.fullName)
                  .copyWith(counterText: ''),
              validator: (value) => (value ?? '').trim().length < 2
                  ? CheckoutStrings.nameInvalid
                  : null,
            ),
            const SizedBox(height: 12),
            Directionality(
              textDirection: TextDirection.ltr,
              child: TextFormField(
                key: const ValueKey('checkout-phone'),
                controller: _phone,
                keyboardType: TextInputType.phone,
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩ ]')),
                  LengthLimitingTextInputFormatter(12),
                ],
                decoration: field(
                  CheckoutStrings.mobile,
                  hint: CheckoutStrings.mobileHint,
                  prefix: const Padding(
                    padding: EdgeInsetsDirectional.fromSTEB(12, 14, 8, 14),
                    child: Text('+963'),
                  ),
                ),
                validator: (value) => normalizeSyrianMobile(value ?? '') == null
                    ? CheckoutStrings.mobileInvalid
                    : null,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              CheckoutStrings.mobileNote,
              style: DooryTypography.cardMeta(
                context,
                color: DooryColors.textSecondary,
              ).copyWith(fontSize: 11),
            ),
            const SizedBox(height: 12),
            Text(
              CheckoutStrings.city,
              style: DooryTypography.cardMeta(
                context,
                color: DooryColors.textSecondary,
              ),
            ),
            const SizedBox(height: 6),
            InkWell(
              key: const ValueKey('checkout-hood'),
              onTap: _pickHood,
              child: InputDecorator(
                decoration: field(CheckoutStrings.neighborhood)
                    .copyWith(errorText: _hoodError),
                isEmpty: hood == null,
                child: Row(
                  children: [
                    Expanded(child: Text(hood?.name ?? '')),
                    const Icon(
                      Icons.chevron_left,
                      color: DooryColors.textMuted,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              key: const ValueKey('checkout-landmark'),
              controller: _landmark,
              minLines: 2,
              maxLines: 3,
              maxLength: 300,
              decoration: field(
                CheckoutStrings.addressDetails,
                hint: CheckoutStrings.addressDetailsHint,
              ).copyWith(counterText: ''),
              validator: (value) => (value ?? '').trim().isEmpty
                  ? CheckoutStrings.addressDetailsInvalid
                  : null,
            ),
            const SizedBox(height: 12),
            // BACKEND: MISSING. No server field; kept on the phone only.
            TextFormField(
              key: const ValueKey('checkout-mark'),
              controller: _mark,
              maxLength: AddressMarksController.maxLength,
              decoration: field(
                '${CheckoutStrings.addressMark} (${CheckoutStrings.optional})',
                hint: CheckoutStrings.addressMarkHint,
              ).copyWith(counterText: ''),
            ),
            const SizedBox(height: 4),
            const AddressMarkNote(),
            const SizedBox(height: 12),
            // BACKEND: AVAILABLE. `label` on POST /addresses.
            TextFormField(
              key: const ValueKey('checkout-label'),
              controller: _label,
              maxLength: 80,
              decoration: field(
                '${CheckoutStrings.addressName} (${CheckoutStrings.optional})',
                hint: CheckoutStrings.addressNameHint,
              ).copyWith(counterText: ''),
            ),
            const SizedBox(height: 8),
            Row(
              key: const ValueKey('checkout-map-row'),
              children: [
                const Icon(
                  Icons.map_outlined,
                  size: 20,
                  color: DooryColors.backendMissing,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${CheckoutStrings.mapPin} (${CheckoutStrings.optional})',
                    style: DooryTypography.label(context)
                        .copyWith(color: DooryColors.backendMissing),
                  ),
                ),
                const UnsupportedTag(),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _deliverySection(BuildContext context, CartState cart) {
    final points =
        ref.watch(checkoutPickupPointsProvider).asData?.value ?? const [];
    final tiles = <Widget>[
      DeliveryMethodTile(
        key: const ValueKey('checkout-method-standard'),
        icon: Icons.local_shipping_outlined,
        label: CheckoutStrings.standard,
        caption: CheckoutStrings.standardCaption,
        selected: _method == DeliveryMethod.standard,
        onTap: () => _pickMethod(DeliveryMethod.standard),
      ),
      DeliveryMethodTile(
        key: const ValueKey('checkout-method-scheduled'),
        icon: Icons.event_outlined,
        label: CheckoutStrings.scheduled,
        caption: _slot?.label ?? CheckoutStrings.scheduledCaption,
        selected: _method == DeliveryMethod.scheduled,
        error: _methodError && _method == DeliveryMethod.scheduled,
        onTap: () => _pickMethod(DeliveryMethod.scheduled),
      ),
      if (points.isNotEmpty)
        DeliveryMethodTile(
          key: const ValueKey('checkout-method-pickup'),
          icon: Icons.store_mall_directory_outlined,
          label: CheckoutStrings.pickup,
          caption: _point?.name ?? CheckoutStrings.pickupCaption,
          selected: _method == DeliveryMethod.pickupPoint,
          error: _methodError && _method == DeliveryMethod.pickupPoint,
          onTap: () => _pickMethod(DeliveryMethod.pickupPoint),
        ),
    ];
    return CheckoutSection(
      title: CheckoutStrings.delivery,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              for (var i = 0; i < tiles.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: tiles[i]),
              ],
            ],
          ),
          const SizedBox(height: 6),
          Text(
            CheckoutStrings.oneMethodNote,
            style: DooryTypography.cardMeta(
              context,
              color: DooryColors.backendMissing,
            ).copyWith(fontSize: 11),
          ),
          for (final group in cart.summary.groups)
            if (group.lines.any((line) => line.purchasable))
              StoreDeliveryCard(
                group: group,
                method: _method,
                sample: cart.sample,
              ),
        ],
      ),
    );
  }

  Widget _paymentStep(BuildContext context, CartState cart) {
    final guide = ref.watch(paymentGuideProvider).asData?.value ?? const [];
    final wallets = [
      for (final method in guide)
        if (method.method != 'cod') method,
    ];
    final summary = cart.summary;
    final lines = [
      for (final group in summary.groups)
        for (final line in group.lines)
          if (line.purchasable) line,
    ];
    final itemCount = lines.fold<int>(0, (sum, line) => sum + line.quantity);
    final stores = summary.groups
        .where((g) => g.lines.any((l) => l.purchasable))
        .length;
    final addresses = ref.watch(addressesProvider).asData?.value ?? const [];
    final address = _address(addresses);
    final codes = summary.coupons.map((c) => c.code).join('، ');
    // A plain scroll view so the agreement can be scrolled to when unticked.
    return SingleChildScrollView(
      key: const ValueKey('checkout-step-payment'),
      padding: const EdgeInsetsDirectional.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CheckoutSection(
            title: CheckoutStrings.paymentMethod,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PaymentOptionCard(
                  key: const ValueKey('checkout-pay-cod'),
                  icon: Icons.payments_outlined,
                  label: CheckoutStrings.cod,
                  caption: CheckoutStrings.codCaption,
                  chip: CheckoutStrings.mostUsed,
                  selected: _payment == 'cod',
                  onTap: () => setState(() => _payment = 'cod'),
                ),
                for (final wallet in wallets)
                  PaymentOptionCard(
                    key: ValueKey('checkout-pay-${wallet.method}'),
                    icon: Icons.account_balance_wallet_outlined,
                    label: wallet.label.isEmpty ? wallet.method : wallet.label,
                    caption: CheckoutStrings.walletCaption,
                    steps: wallet.steps,
                    selected: _payment == wallet.method,
                    onTap: () => setState(() => _payment = wallet.method),
                  ),
                PaymentOptionCard(
                  key: const ValueKey('checkout-pay-card'),
                  icon: Icons.credit_card,
                  label: CheckoutStrings.card,
                  caption: CheckoutStrings.cardUnavailable,
                  unsupported: true,
                  selected: false,
                  onTap: () =>
                      showToast(context, CheckoutStrings.cardUnavailable),
                ),
              ],
            ),
          ),
          CheckoutSection(
            title: CheckoutStrings.orderSummary,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton(
                    key: const ValueKey('checkout-show-items'),
                    onPressed: () => setState(() => _showItems = !_showItems),
                    child: Text(CheckoutStrings.showItems(itemCount)),
                  ),
                ),
                if (_showItems)
                  for (final line in lines)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(bottom: 8),
                      child: Row(
                        children: [
                          CartLineImage(line: line, width: 40, height: 56),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              line.productName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: DooryTypography.cardMeta(context),
                            ),
                          ),
                          Text(
                            'x${line.quantity}',
                            style: DooryTypography.cardMeta(
                              context,
                              color: DooryColors.textSecondary,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            line.lineTotalSyp == null
                                ? DooryStrings.toBeDetermined
                                : formatSyp(line.lineTotalSyp!),
                            style: DooryTypography.cardMeta(context)
                                .copyWith(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                MoneyRow(
                  label: CheckoutStrings.itemsTotal,
                  amount: summary.itemsTotalSyp,
                ),
                MoneyRow(
                  label: CartStrings.deliveryStores(stores),
                  amount: summary.deliveryFeeTotalSyp,
                ),
                if (summary.discountTotalSyp > 0)
                  MoneyRow(
                    label: CartStrings.couponDiscountRow(codes),
                    amount: summary.discountTotalSyp,
                    negative: true,
                  ),
                const Divider(height: 24, color: DooryColors.border),
                Row(
                  children: [
                    Text(
                      CheckoutStrings.total,
                      style: DooryTypography.labelStrong(context),
                    ),
                    const Spacer(),
                    Text(
                      summary.grandTotalSyp == null
                          ? DooryStrings.toBeDetermined
                          : formatSyp(summary.grandTotalSyp!),
                      key: const ValueKey('checkout-summary-total'),
                      style: DooryTypography.cardPrice(context).copyWith(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: DooryColors.cardPrice,
                      ),
                    ),
                  ],
                ),
                const Divider(height: 24, color: DooryColors.border),
                Row(
                  children: [
                    const Icon(
                      Icons.location_on,
                      size: 14,
                      color: DooryColors.textSecondary,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        '${CheckoutStrings.deliverTo} ${address?.summary ?? _hood?.name ?? ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: DooryTypography.cardMeta(
                          context,
                          color: DooryColors.textSecondary,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => _go(0),
                      child: const Text(CheckoutStrings.change),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Text(
                      CheckoutStrings.notes,
                      style: DooryTypography.labelStrong(context)
                          .copyWith(color: DooryColors.backendMissing),
                    ),
                    const SizedBox(width: 6),
                    const UnsupportedTag(),
                  ],
                ),
                const SizedBox(height: 6),
                TextField(
                  key: const ValueKey('checkout-notes'),
                  controller: _notes,
                  minLines: 2,
                  maxLines: 3,
                  decoration: InputDecoration(
                    hintText: CheckoutStrings.notesHint,
                    hintStyle: const TextStyle(
                      color: DooryColors.backendMissing,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(
                        color: DooryColors.backendMissing,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            key: _agreeKey,
            padding: const EdgeInsetsDirectional.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CartCheckbox(
                      key: const ValueKey('checkout-agree'),
                      value: _agreed,
                      error: _agreeError,
                      onChanged: () => setState(() {
                        _agreed = !_agreed;
                        if (_agreed) _agreeError = false;
                      }),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(top: 6),
                        child: Wrap(
                          children: [
                            Text(
                              CheckoutStrings.agreeLead,
                              style: DooryTypography.cardMeta(context),
                            ),
                            _link(context, CheckoutStrings.terms, 'terms'),
                            Text(
                              CheckoutStrings.and,
                              style: DooryTypography.cardMeta(context),
                            ),
                            _link(context, CheckoutStrings.privacy, 'privacy'),
                            Text(
                              CheckoutStrings.agreeTail,
                              style: DooryTypography.cardMeta(context),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                if (_agreeError)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: 36,
                      top: 2,
                    ),
                    child: Text(
                      CheckoutStrings.mustAgree,
                      key: const ValueKey('checkout-agree-error'),
                      style: DooryTypography.cardMeta(
                        context,
                        color: DooryColors.danger,
                      ).copyWith(fontSize: 11),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _link(BuildContext context, String label, String slug) {
    return GestureDetector(
      onTap: () => showCmsPageSheet(context, slug, label),
      child: Text(
        label,
        style: DooryTypography.cardMeta(
          context,
          color: DooryColors.primary,
        ).copyWith(fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _NeighborhoodSheet extends StatefulWidget {
  const _NeighborhoodSheet({required this.hoods, this.selected});

  final List<Neighborhood> hoods;
  final Neighborhood? selected;

  @override
  State<_NeighborhoodSheet> createState() => _NeighborhoodSheetState();
}

class _NeighborhoodSheetState extends State<_NeighborhoodSheet> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final hood in widget.hoods)
        if (_query.isEmpty || hood.name.contains(_query)) hood,
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 8),
          child: TextField(
            onChanged: (value) => setState(() => _query = value.trim()),
            decoration: const InputDecoration(
              hintText: ShopStrings.searchNeighborhood,
              prefixIcon: Icon(Icons.search),
            ),
          ),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final hood in shown)
                ListTile(
                  key: ValueKey('checkout-hood-${hood.id}'),
                  title: Text(hood.name),
                  subtitle: hood.isOpen
                      ? null
                      : Text(
                          CheckoutStrings.notServed,
                          style: DooryTypography.cardMeta(context)
                              .copyWith(fontSize: 11),
                        ),
                  enabled: hood.isOpen,
                  trailing: widget.selected?.id == hood.id
                      ? const Icon(Icons.check, color: DooryColors.primary)
                      : null,
                  onTap: () => Navigator.of(context).pop(hood),
                ),
              if (shown.isEmpty)
                const Padding(
                  padding: EdgeInsetsDirectional.all(24),
                  child: Text(
                    DooryStrings.noResults,
                    textAlign: TextAlign.center,
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
