import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format/price_format.dart';
import '../../core/l10n/checkout_strings.dart';
import '../../core/l10n/doory_strings.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_typography.dart';
import '../../core/widgets/ui_kit.dart';
import '../../data/models/commerce_models.dart';
import '../cart/cart_line_row.dart';
import '../cart/cart_widgets.dart';
import 'checkout_providers.dart';

/// «العنوان» — «الدفع» — «تم!» (Trendyol's Arabic step strings).
class CheckoutStepper extends StatelessWidget {
  const CheckoutStepper({required this.current, super.key});

  /// 0, 1, or 3 for «all done».
  final int current;

  static const _labels = [
    CheckoutStrings.stepAddress,
    CheckoutStrings.stepPayment,
    CheckoutStrings.stepDone,
  ];

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    for (var i = 0; i < 3; i++) {
      if (i > 0) {
        children.add(
          Expanded(
            child: Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 18),
              child: Container(
                height: 2,
                color: i <= current ? DooryColors.success : DooryColors.border,
              ),
            ),
          ),
        );
      }
      final done = i < current;
      final now = i == current;
      children.add(
        Column(
          key: ValueKey('checkout-step-$i'),
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 24,
              height: 24,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done
                    ? DooryColors.success
                    : now
                    ? DooryColors.primary
                    : DooryColors.surface,
                border: done || now
                    ? null
                    : Border.all(color: DooryColors.border, width: 1.5),
              ),
              child: done
                  ? const Icon(
                      Icons.check,
                      size: 16,
                      color: DooryColors.textOnStrong,
                    )
                  : Text(
                      '${i + 1}',
                      style: DooryTypography.cardMeta(
                        context,
                        color: now
                            ? DooryColors.textOnStrong
                            : DooryColors.textMuted,
                      ).copyWith(fontWeight: FontWeight.w700),
                    ),
            ),
            const SizedBox(height: 4),
            Text(
              _labels[i],
              style: DooryTypography.cardMeta(
                context,
                color: now
                    ? DooryColors.textPrimary
                    : DooryColors.textSecondary,
              ).copyWith(fontWeight: now ? FontWeight.w700 : FontWeight.w400),
            ),
          ],
        ),
      );
    }
    return Container(
      height: 64,
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 24),
      decoration: const BoxDecoration(
        color: DooryColors.surface,
        border: Border(bottom: BorderSide(color: DooryColors.border)),
      ),
      child: Row(children: children),
    );
  }
}

/// White section card (8 margin, radius 8, padding 16) with a 16 sp title.
class CheckoutSection extends StatelessWidget {
  const CheckoutSection({
    required this.child,
    this.title,
    this.trailing,
    super.key,
  });

  final String? title;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsetsDirectional.fromSTEB(8, 8, 8, 0),
      padding: const EdgeInsetsDirectional.all(16),
      decoration: BoxDecoration(
        color: DooryColors.surface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (title != null) ...[
            Row(
              children: [
                Expanded(
                  child: Text(title!, style: DooryTypography.section(context)),
                ),
                ?trailing,
              ],
            ),
            const SizedBox(height: 12),
          ],
          child,
        ],
      ),
    );
  }
}

/// One delivery-method tile (72 dp).
class DeliveryMethodTile extends StatelessWidget {
  const DeliveryMethodTile({
    required this.icon,
    required this.label,
    required this.caption,
    required this.selected,
    required this.onTap,
    this.error = false,
    super.key,
  });

  final IconData icon;
  final String label;
  final String caption;
  final bool selected;
  final bool error;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final border = error
        ? DooryColors.danger
        : selected
        ? DooryColors.primary
        : DooryColors.border;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 72,
        padding: const EdgeInsetsDirectional.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          color: selected ? DooryColors.primarySubtle : DooryColors.surface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: border, width: selected || error ? 1.5 : 1),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 22,
              color: selected ? DooryColors.primary : DooryColors.textSecondary,
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: DooryTypography.labelStrong(context)
                  .copyWith(fontSize: 13),
            ),
            Text(
              caption,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: DooryTypography.cardMeta(
                context,
                color: error ? DooryColors.danger : DooryColors.textSecondary,
              ).copyWith(fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}

/// Per-store delivery card: items preview, sample promise, fee.
// BACKEND: AVAILABLE fee per store for `standard` (store_groups).
// BACKEND: MISSING fee preview for other methods (?delivery_method= on
// GET /carts/{id}) and the promise before checkout (red sample).
class StoreDeliveryCard extends StatelessWidget {
  const StoreDeliveryCard({
    required this.group,
    required this.method,
    required this.sample,
    super.key,
  });

  final CartStoreGroup group;
  final DeliveryMethod method;
  final bool sample;

  @override
  Widget build(BuildContext context) {
    final lines = [
      for (final line in group.lines)
        if (line.purchasable) line,
    ];
    final count = lines.fold<int>(0, (sum, line) => sum + line.quantity);
    final fee = group.deliveryFeeSyp;
    final feeColor = sample
        ? DooryColors.backendMissing
        : fee == 0
        ? DooryColors.success
        : DooryColors.textPrimary;
    return Container(
      key: ValueKey('checkout-store-${group.storeId}'),
      margin: const EdgeInsetsDirectional.only(top: 8),
      padding: const EdgeInsetsDirectional.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: DooryColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.storefront_outlined,
                size: 16,
                color: DooryColors.textSecondary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  group.storeName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: DooryTypography.labelStrong(context)
                      .copyWith(fontSize: 13),
                ),
              ),
              Text(
                CheckoutStrings.itemsCount(count),
                style: DooryTypography.cardMeta(
                  context,
                  color: DooryColors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final line in lines.take(5))
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: CartLineImage(line: line, width: 40, height: 56),
                ),
              if (lines.length > 5)
                Text(
                  '+${lines.length - 5}',
                  style: DooryTypography.labelStrong(context),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(
                Icons.schedule,
                size: 14,
                color: DooryColors.backendMissing,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  '${CheckoutStrings.expected} ${CheckoutStrings.samplePromise}',
                  style: DooryTypography.cardMeta(
                    context,
                    color: DooryColors.backendMissing,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            CheckoutStrings.deliveryFee(
              fee == 0 ? CartStrings.free : formatSyp(fee),
            ),
            key: ValueKey('checkout-store-fee-${group.storeId}'),
            style: DooryTypography.cardMeta(
              context,
              color: feeColor,
            ).copyWith(fontWeight: FontWeight.w600),
          ),
          if (method != DeliveryMethod.standard)
            Text(
              CheckoutStrings.finalFeeNote,
              style: DooryTypography.cardMeta(
                context,
                color: DooryColors.textSecondary,
              ).copyWith(fontSize: 11),
            ),
        ],
      ),
    );
  }
}

/// A 64 dp radio card for one payment method.
class PaymentOptionCard extends StatelessWidget {
  const PaymentOptionCard({
    required this.icon,
    required this.label,
    required this.caption,
    required this.selected,
    required this.onTap,
    this.chip,
    this.steps = const [],
    this.unsupported = false,
    super.key,
  });

  final IconData icon;
  final String label;
  final String caption;
  final bool selected;
  final VoidCallback onTap;
  final String? chip;
  final List<String> steps;
  final bool unsupported;

  @override
  Widget build(BuildContext context) {
    final color = unsupported ? DooryColors.backendMissing : null;
    return Padding(
      padding: const EdgeInsetsDirectional.only(bottom: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: 12,
            vertical: 10,
          ),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected ? DooryColors.primary : DooryColors.border,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    selected
                        ? Icons.radio_button_checked
                        : Icons.radio_button_off,
                    size: 20,
                    color:
                        color ??
                        (selected
                            ? DooryColors.primary
                            : DooryColors.borderControl),
                  ),
                  const SizedBox(width: 8),
                  Icon(icon, size: 24, color: color ?? DooryColors.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                label,
                                style: DooryTypography.labelStrong(context)
                                    .copyWith(color: color),
                              ),
                            ),
                            if (chip != null) ...[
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
                                  chip!,
                                  style: DooryTypography.cardMeta(
                                    context,
                                    color: DooryColors.primary,
                                  ).copyWith(fontSize: 11),
                                ),
                              ),
                            ],
                            if (unsupported) ...[
                              const SizedBox(width: 6),
                              const UnsupportedTag(),
                            ],
                          ],
                        ),
                        Text(
                          caption,
                          style: DooryTypography.cardMeta(
                            context,
                            color: color ?? DooryColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              if (selected && steps.isNotEmpty)
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(28, 8, 0, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < steps.length; i++)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(bottom: 4),
                          child: Text(
                            '${i + 1}. ${steps[i]}',
                            style: DooryTypography.cardMeta(context),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Slot sheet; full slots are greyed out. [notice] shows on top (e.g. the
/// slot was just taken).
Future<DeliverySlot?> showSlotSheet(
  BuildContext context, {
  required int? neighborhoodId,
  DeliverySlot? selected,
  String? notice,
}) {
  return showDoorySheet<DeliverySlot>(
    context,
    title: CheckoutStrings.pickSlotTitle,
    builder: (_) => Consumer(
      builder: (context, ref, _) {
        final slots = ref.watch(checkoutSlotsProvider(neighborhoodId));
        return slots.when(
          loading: () => const Padding(
            padding: EdgeInsetsDirectional.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (_, _) => Padding(
            padding: const EdgeInsetsDirectional.all(24),
            child: Text(
              CheckoutStrings.noSlots,
              textAlign: TextAlign.center,
              style: DooryTypography.body(context),
            ),
          ),
          data: (items) => ListView(
            shrinkWrap: true,
            children: [
              if (notice != null)
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 8),
                  child: Text(
                    notice,
                    style: DooryTypography.label(context)
                        .copyWith(color: DooryColors.danger),
                  ),
                ),
              if (items.isEmpty)
                const Padding(
                  padding: EdgeInsetsDirectional.all(24),
                  child: Text(
                    CheckoutStrings.noSlots,
                    textAlign: TextAlign.center,
                  ),
                ),
              for (final slot in items)
                ListTile(
                  key: ValueKey('checkout-slot-${slot.id}'),
                  enabled: slot.available,
                  title: Text(slot.label),
                  subtitle: slot.available
                      ? null
                      : const Text(CheckoutStrings.slotFull),
                  trailing: selected?.id == slot.id
                      ? const Icon(Icons.check, color: DooryColors.primary)
                      : null,
                  onTap: () => Navigator.of(context).pop(slot),
                ),
            ],
          ),
        );
      },
    ),
  );
}

Future<PickupPoint?> showPickupSheet(
  BuildContext context,
  List<PickupPoint> points, {
  PickupPoint? selected,
}) {
  return showDoorySheet<PickupPoint>(
    context,
    title: CheckoutStrings.pickPointTitle,
    builder: (sheetContext) => ListView(
      shrinkWrap: true,
      children: [
        for (final point in points)
          ListTile(
            key: ValueKey('checkout-point-${point.id}'),
            leading: const Icon(Icons.store_mall_directory_outlined),
            title: Text(point.name),
            subtitle: Text(point.address),
            trailing: selected?.id == point.id
                ? const Icon(Icons.check, color: DooryColors.primary)
                : null,
            onTap: () => Navigator.of(sheetContext).pop(point),
          ),
      ],
    ),
  );
}

/// Terms / privacy text from `GET /pages/{slug}`.
Future<void> showCmsPageSheet(BuildContext context, String slug, String title) {
  return showDoorySheet<void>(
    context,
    title: title,
    builder: (_) => Consumer(
      builder: (context, ref, _) {
        final page = ref.watch(cmsPageProvider(slug));
        return page.when(
          loading: () => const Padding(
            padding: EdgeInsetsDirectional.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (_, _) => const Padding(
            padding: EdgeInsetsDirectional.all(24),
            child: Text(
              CheckoutStrings.pageUnavailable,
              textAlign: TextAlign.center,
            ),
          ),
          data: (data) => SingleChildScrollView(
            padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 24),
            child: Text(data.body, style: DooryTypography.body(context)),
          ),
        );
      },
    ),
  );
}

/// Full-screen «جارٍ إنشاء طلبك…» barrier (no back).
Future<void> showPlacingOverlay(BuildContext context) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierColor: DooryColors.surface.withValues(alpha: 0.9),
    pageBuilder: (dialogContext, _, _) => PopScope(
      canPop: false,
      child: Center(
        child: Column(
          key: const ValueKey('checkout-placing'),
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 40,
              height: 40,
              child: CircularProgressIndicator(color: DooryColors.primary),
            ),
            const SizedBox(height: 16),
            Material(
              type: MaterialType.transparency,
              child: Text(
                CheckoutStrings.placing,
                style: DooryTypography.body(dialogContext),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

enum OutOfStockChoice { removeAndContinue, backToCart }

Future<OutOfStockChoice?> showOutOfStockSheet(
  BuildContext context,
  List<CartLine> lines, {
  String? message,
}) {
  return showDoorySheet<OutOfStockChoice>(
    context,
    title: CheckoutStrings.outOfStockTitle,
    builder: (sheetContext) => SingleChildScrollView(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (message != null && message.isNotEmpty)
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 8),
              child: Text(message, style: DooryTypography.label(sheetContext)),
            ),
          for (final line in lines)
            Padding(
              padding: const EdgeInsetsDirectional.only(bottom: 8),
              child: Row(
                children: [
                  CartLineImage(
                    line: line,
                    width: 40,
                    height: 56,
                    dimmed: true,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          line.productName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          CartStrings.outOfStock,
                          style: DooryTypography.cardMeta(
                            sheetContext,
                            color: DooryColors.danger,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          if (lines.isNotEmpty) ...[
            DooryPrimaryButton(
              label: CheckoutStrings.removeUnavailable,
              onPressed: () =>
                  Navigator.of(sheetContext)
                      .pop(OutOfStockChoice.removeAndContinue),
            ),
            const SizedBox(height: 8),
          ],
          DooryOutlineButton(
            label: CheckoutStrings.backToCart,
            onPressed: () =>
                Navigator.of(sheetContext).pop(OutOfStockChoice.backToCart),
          ),
        ],
      ),
    ),
  );
}

/// The total + action bar for each checkout step.
class CheckoutStepBar extends StatelessWidget {
  const CheckoutStepBar({
    required this.total,
    required this.label,
    required this.onPressed,
    this.actionKey,
    this.note,
    super.key,
  });

  final int? total;
  final String label;
  final VoidCallback? onPressed;
  final Key? actionKey;
  final String? note;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: DooryColors.surface,
        border: Border(top: BorderSide(color: DooryColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(
            horizontal: 16,
            vertical: 10,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (note != null)
                Padding(
                  padding: const EdgeInsetsDirectional.only(bottom: 6),
                  child: Text(
                    note!,
                    style: DooryTypography.cardMeta(
                      context,
                      color: DooryColors.danger,
                    ),
                  ),
                ),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          CheckoutStrings.total,
                          style: DooryTypography.cardMeta(
                            context,
                            color: DooryColors.textSecondary,
                          ),
                        ),
                        Text(
                          total == null
                              ? DooryStrings.toBeDetermined
                              : formatSyp(total!),
                          key: const ValueKey('checkout-bar-total'),
                          style: DooryTypography.cardPrice(context).copyWith(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: DooryColors.cardPrice,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(minWidth: 168),
                    child: SizedBox(
                      height: 48,
                      child: FilledButton(
                        key: actionKey,
                        style: FilledButton.styleFrom(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        onPressed: onPressed,
                        child: Text(label),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
