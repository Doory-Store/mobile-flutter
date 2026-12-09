import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format/price_format.dart';
import '../../core/l10n/checkout_strings.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_typography.dart';
import '../../core/widgets/ui_kit.dart';
import 'cart_controller.dart';
import 'cart_selection.dart';
import 'cart_widgets.dart';

/// «رموز الخصم» card at the top of the cart (MD-24, Trendyol order): an
/// outlined «⊕ استخدم رمز الخصم» button (opens the coupon sheet) and the
/// applied codes.
// BACKEND: AVAILABLE POST/DELETE /carts/{id}/coupons (server carts, guest
// too). MISSING «كوبوناتي» (no list endpoint): not shown.
class CartCouponRow extends ConsumerWidget {
  const CartCouponRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    final coupons = cart.snapshot.coupons;
    final partial = ref.watch(selectionHasUnselectedProvider);
    return Container(
      key: const ValueKey('cart-coupon-card'),
      margin: const EdgeInsetsDirectional.fromSTEB(8, 0, 8, 8),
      padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 12, 12),
      decoration: BoxDecoration(
        color: DooryColors.surface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Flexible(
                child: Text(
                  CartStrings.couponCodes,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: DooryTypography.labelStrong(context)
                      .copyWith(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
              if (cart.sample) ...[
                const SizedBox(width: 6),
                const UnsupportedTag(),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                height: 36,
                child: OutlinedButton.icon(
                  key: const ValueKey('cart-coupon-row'),
                  onPressed: () => showCouponSheet(context),
                  icon: const Icon(Icons.add_circle_outline, size: 18),
                  label: const Text(
                    CartStrings.useCoupon,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: DooryColors.textPrimary,
                    iconColor: DooryColors.textPrimary,
                    backgroundColor: DooryColors.surface,
                    side: const BorderSide(color: DooryColors.borderControl),
                    shape: const StadiumBorder(),
                    padding: const EdgeInsetsDirectional.symmetric(
                      horizontal: 12,
                    ),
                    textStyle: DooryTypography.labelStrong(context)
                        .copyWith(fontSize: 13),
                  ),
                ),
              ),
              for (final coupon in coupons)
                Container(
                  key: ValueKey('cart-coupon-${coupon.code}'),
                  padding: const EdgeInsetsDirectional.fromSTEB(10, 4, 4, 4),
                  decoration: BoxDecoration(
                    color: DooryColors.shortcutGreen,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          coupon.discountSyp > 0
                              ? '${coupon.code} · ${formatSyp(-coupon.discountSyp)}'
                              : coupon.code,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: DooryTypography.cardMeta(
                            context,
                            color: DooryColors.success,
                          ).copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      InkResponse(
                        onTap: () => ref
                            .read(cartProvider.notifier)
                            .removeCoupon(coupon.code),
                        child: const Padding(
                          padding: EdgeInsetsDirectional.all(4),
                          child: Icon(
                            Icons.close,
                            size: 16,
                            color: DooryColors.success,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (partial && coupons.isNotEmpty)
                Text(
                  CartStrings.discountNextStep,
                  style: DooryTypography.cardMeta(
                    context,
                    color: DooryColors.textSecondary,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

Future<void> showCouponSheet(BuildContext context) async {
  final applied = await showDoorySheet<bool>(
    context,
    title: CartStrings.couponSheetTitle,
    builder: (_) => const _CouponSheet(),
  );
  if (applied == true && context.mounted) {
    showToast(context, CartStrings.couponApplied);
  }
}

class _CouponSheet extends ConsumerStatefulWidget {
  const _CouponSheet();

  @override
  ConsumerState<_CouponSheet> createState() => _CouponSheetState();
}

class _CouponSheetState extends ConsumerState<_CouponSheet> {
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _apply() async {
    final code = _code.text.trim();
    if (code.isEmpty) {
      setState(() => _error = CartStrings.couponHint);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final failure = await ref.read(cartProvider.notifier).applyCoupon(code);
    if (!mounted) return;
    if (failure == null) {
      Navigator.of(context).pop(true);
      return;
    }
    setState(() {
      _busy = false;
      _error = failure;
    });
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim();
    if (text == null || text.isEmpty || !mounted) return;
    _code.text = text;
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('cart-coupon-field'),
            controller: _code,
            autofocus: true,
            textDirection: TextDirection.ltr,
            textCapitalization: TextCapitalization.characters,
            onSubmitted: (_) => _apply(),
            decoration: InputDecoration(
              hintText: CartStrings.couponHint,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: const BorderSide(color: DooryColors.border),
              ),
              suffixIcon: TextButton(
                onPressed: _paste,
                child: const Text(CartStrings.paste),
              ),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 6),
              child: Text(
                _error!,
                key: const ValueKey('cart-coupon-error'),
                style: DooryTypography.cardMeta(
                  context,
                  color: DooryColors.danger,
                ),
              ),
            ),
          const SizedBox(height: 12),
          SizedBox(
            height: 44,
            child: DooryPrimaryButton(
              key: const ValueKey('cart-coupon-apply'),
              label: CartStrings.apply,
              busy: _busy,
              onPressed: _apply,
            ),
          ),
        ],
      ),
    );
  }
}
