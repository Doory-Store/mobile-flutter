import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format/price_format.dart';
import '../../core/l10n/checkout_strings.dart';
import '../../core/l10n/doory_strings.dart';
import '../../core/l10n/shop_strings.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_typography.dart';
import '../../core/util/uuid.dart';
import '../../core/widgets/chrome.dart';
import '../../core/widgets/ui_kit.dart';
import '../../data/models/commerce_models.dart';
import '../../data/repositories/commerce/commerce_providers.dart';
import '../account/account_providers.dart';
import '../cart/cart_widgets.dart';
import 'checkout_providers.dart';
import 'checkout_widgets.dart';

/// «تم!» (`/checkout/success`): order number, store orders, next steps and,
/// for wallets, the transfer reference (`POST /checkouts/{id}/payment`).
// BACKEND: AVAILABLE checkout result (store_orders, delivery_promise,
// payment_window_hours, expires_at); payment with reference.
// BACKEND: MISSING human order number (first 8 of public_id shown).
class CheckoutSuccessScreen extends ConsumerWidget {
  const CheckoutSuccessScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final result = ref.watch(lastCheckoutProvider);
    final method =
        result?.paymentMethod ?? ref.watch(lastPaymentMethodProvider) ?? 'cod';
    if (result == null) {
      return Scaffold(
        appBar: AppBar(),
        body: EmptyState(
          icon: Icons.receipt_long_outlined,
          title: ShopStrings.noRecentOrder,
          actionLabel: ShopStrings.myOrders,
          onAction: () => context.pushReplacement('/orders'),
        ),
      );
    }
    final cod = method == 'cod';
    final total = result.grandTotalSyp;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) context.go('/');
      },
      child: Scaffold(
        backgroundColor: DooryColors.surfaceSubtle,
        appBar: AppBar(
          backgroundColor: DooryColors.surface,
          automaticallyImplyLeading: false,
          leading: IconButton(
            tooltip: DooryStrings.close,
            icon: const Icon(Icons.close),
            onPressed: () => context.go('/'),
          ),
          title: Text(
            CheckoutStrings.title,
            style: DooryTypography.page(context).copyWith(fontSize: 18),
          ),
        ),
        body: ListView(
          key: const ValueKey('checkout-success'),
          padding: const EdgeInsetsDirectional.only(bottom: 24),
          children: [
            const CheckoutStepper(current: 3),
            if (result.sample)
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 16, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        CheckoutStrings.sampleOrder,
                        key: const ValueKey('checkout-sample-note'),
                        style: DooryTypography.cardMeta(
                          context,
                          color: DooryColors.backendMissing,
                        ),
                      ),
                    ),
                    const DemoLabel(),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsetsDirectional.all(24),
              child: Column(
                children: [
                  Container(
                    width: 88,
                    height: 88,
                    decoration: const BoxDecoration(
                      color: DooryColors.shortcutGreen,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.check_circle,
                      size: 56,
                      color: DooryColors.success,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    cod ? CheckoutStrings.received : CheckoutStrings.createdPay,
                    textAlign: TextAlign.center,
                    style: DooryTypography.page(context)
                        .copyWith(fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        CheckoutStrings.orderNumber(result.shortId),
                        key: const ValueKey('checkout-order-number'),
                        style: DooryTypography.labelStrong(context),
                      ),
                      IconButton(
                        tooltip: ShopStrings.copy,
                        iconSize: 16,
                        icon: const Icon(Icons.copy),
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: result.shortId),
                          );
                          if (context.mounted) {
                            showToast(context, ShopStrings.copied);
                          }
                        },
                      ),
                    ],
                  ),
                  Text(
                    CheckoutStrings.seeOrders,
                    textAlign: TextAlign.center,
                    style: DooryTypography.body(
                      context,
                    ).copyWith(fontSize: 13, color: DooryColors.textSecondary),
                  ),
                ],
              ),
            ),
            if (result.storeOrders.isNotEmpty)
              CheckoutSection(
                title: ShopStrings.storeOrders,
                child: Column(
                  children: [
                    for (final order in result.storeOrders)
                      _StoreOrderRow(order: order),
                  ],
                ),
              ),
            CheckoutSection(
              title: CheckoutStrings.nextSteps,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _NextStep(
                    icon: Icons.storefront_outlined,
                    text: CheckoutStrings.stepStore,
                  ),
                  _NextStep(
                    icon: Icons.delivery_dining_outlined,
                    text: CheckoutStrings.stepCourier,
                    detail: result.deliveryPromise,
                  ),
                  if (cod)
                    _NextStep(
                      icon: Icons.payments_outlined,
                      text: CheckoutStrings.stepCod(
                        total == null
                            ? DooryStrings.toBeDetermined
                            : formatSyp(total),
                      ),
                      last: true,
                    )
                  else
                    _WalletPayment(result: result, method: method),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(16, 16, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    height: 48,
                    child: DooryPrimaryButton(
                      key: const ValueKey('checkout-track'),
                      label: CheckoutStrings.track,
                      onPressed: () => result.storeOrders.length == 1
                          ? context.go(
                              '/orders/${result.storeOrders.single.publicId}',
                            )
                          : context.go('/orders'),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 48,
                    child: DooryOutlineButton(
                      label: CheckoutStrings.continueShopping,
                      onPressed: () => context.go('/'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StoreOrderRow extends StatelessWidget {
  const _StoreOrderRow({required this.order});

  final CheckoutStoreOrder order;

  @override
  Widget build(BuildContext context) {
    final items = order.itemsTotalSyp;
    final fee = order.deliveryFeeSyp;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.storefront_outlined),
      title: Text(
        order.storeName,
        style: DooryTypography.labelStrong(context).copyWith(fontSize: 13),
      ),
      subtitle: Text(
        [
          OrderStatus.label(order.status),
          if (items != null) formatSyp(items),
          if (fee != null)
            '${ShopStrings.deliveryFee} ${fee == 0 ? CartStrings.free : formatSyp(fee)}',
        ].join(' · '),
        style: DooryTypography.cardMeta(
          context,
          color: DooryColors.textSecondary,
        ),
      ),
    );
  }
}

class _NextStep extends StatelessWidget {
  const _NextStep({
    required this.icon,
    required this.text,
    this.detail,
    this.last = false,
  });

  final IconData icon;
  final String text;
  final String? detail;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Column(
            children: [
              Icon(icon, size: 24, color: DooryColors.primary),
              if (!last)
                Expanded(child: Container(width: 2, color: DooryColors.border)),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 16, top: 2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(text, style: DooryTypography.body(context)),
                  if (detail != null && detail!.isNotEmpty)
                    Text(
                      detail!,
                      style: DooryTypography.cardMeta(
                        context,
                        color: DooryColors.success,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Wallet transfer: guide steps, receiving account, reference (+ payer
/// account for Syriatel Cash / PayMera), «تأكيد الدفع».
class _WalletPayment extends ConsumerStatefulWidget {
  const _WalletPayment({required this.result, required this.method});

  final CheckoutResult result;
  final String method;

  @override
  ConsumerState<_WalletPayment> createState() => _WalletPaymentState();
}

class _WalletPaymentState extends ConsumerState<_WalletPayment> {
  final _form = GlobalKey<FormState>();
  final _reference = TextEditingController();
  final _payer = TextEditingController();
  late final String _key = uuidV4();
  bool _busy = false;
  bool _sent = false;

  bool get _needsPayer =>
      widget.method == 'syriatel_cash' || widget.method == 'paymera';

  @override
  void dispose() {
    _reference.dispose();
    _payer.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    final repo = ref.read(checkoutRepositoryProvider);
    if (repo.isSample || widget.result.sample) {
      await showNotWired(context, feature: ShopStrings.submitPaymentFeature);
      return;
    }
    final amount = widget.result.grandTotalSyp;
    if (amount == null) return;
    setState(() => _busy = true);
    try {
      await repo.pay(
        checkoutPublicId: widget.result.publicId,
        method: widget.method,
        amountSyp: amount,
        idempotencyKey: _key,
        reference: _reference.text.trim(),
        payerAccount: _needsPayer ? _payer.text.trim() : null,
        reportedPaidAt: _needsPayer
            ? DateTime.now().toUtc().toIso8601String()
            : null,
      );
      if (!mounted) return;
      setState(() {
        _busy = false;
        _sent = true;
      });
      showToast(context, CheckoutStrings.paymentSent);
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      showToast(context, CheckoutStrings.paymentFailed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final guide = ref.watch(paymentGuideProvider).asData?.value ?? const [];
    final selected = guide
        .where((item) => item.method == widget.method)
        .firstOrNull;
    final account = ref
        .read(checkoutRepositoryProvider)
        .receivingAccounts[widget.method];
    final result = widget.result;
    final hours =
        result.paymentWindowHours ??
        (result.expiresAt == null
            ? null
            : result.expiresAt!.difference(DateTime.now()).inHours + 1);
    final total = result.grandTotalSyp;
    return Form(
      key: _form,
      child: Column(
        key: const ValueKey('checkout-wallet'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.account_balance_wallet_outlined,
                size: 24,
                color: DooryColors.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  ShopStrings.payWith(selected?.label ?? widget.method),
                  style: DooryTypography.body(context),
                ),
              ),
              Text(
                total == null ? DooryStrings.toBeDetermined : formatSyp(total),
                style: DooryTypography.labelStrong(context),
              ),
            ],
          ),
          if (hours != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 36, top: 2),
              child: Text(
                ShopStrings.payWithin(hours),
                style: DooryTypography.cardMeta(
                  context,
                  color: DooryColors.danger,
                ),
              ),
            ),
          const SizedBox(height: 8),
          if (selected != null)
            for (var i = 0; i < selected.steps.length; i++)
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 36, bottom: 4),
                child: Text(
                  '${i + 1}. ${selected.steps[i]}',
                  style: DooryTypography.cardMeta(context),
                ),
              ),
          if (account != null)
            Container(
              margin: const EdgeInsetsDirectional.only(top: 8),
              padding: const EdgeInsetsDirectional.fromSTEB(12, 4, 4, 4),
              decoration: BoxDecoration(
                color: DooryColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ShopStrings.receivingAccount,
                          style: DooryTypography.cardMeta(context),
                        ),
                        Text(
                          account,
                          textDirection: TextDirection.ltr,
                          style: DooryTypography.labelStrong(context),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: ShopStrings.copy,
                    icon: const Icon(Icons.copy, size: 20),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: account));
                      if (context.mounted) {
                        showToast(context, ShopStrings.copied);
                      }
                    },
                  ),
                ],
              ),
            )
          else
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      ShopStrings.receivingAccount,
                      style: DooryTypography.cardMeta(
                        context,
                        color: DooryColors.backendMissing,
                      ),
                    ),
                  ),
                  const UnsupportedTag(),
                ],
              ),
            ),
          const SizedBox(height: 12),
          DooryTextField(
            key: const ValueKey('checkout-wallet-reference'),
            label: ShopStrings.transactionReference,
            controller: _reference,
            hint: ShopStrings.transactionReferenceHint,
            textDirection: TextDirection.ltr,
            enabled: !_sent,
            validator: (value) => (value == null || value.trim().length < 4)
                ? ShopStrings.referenceInvalid
                : null,
          ),
          if (_needsPayer) ...[
            const SizedBox(height: 12),
            DooryTextField(
              key: const ValueKey('checkout-wallet-payer'),
              label: CheckoutStrings.payerAccount,
              controller: _payer,
              textDirection: TextDirection.ltr,
              enabled: !_sent,
              validator: (value) => (value == null || value.trim().isEmpty)
                  ? CheckoutStrings.payerAccountInvalid
                  : null,
            ),
          ],
          const SizedBox(height: 12),
          DooryPrimaryButton(
            key: const ValueKey('checkout-wallet-submit'),
            label: ShopStrings.confirmPayment,
            busy: _busy,
            onPressed: _sent ? null : _submit,
          ),
        ],
      ),
    );
  }
}
