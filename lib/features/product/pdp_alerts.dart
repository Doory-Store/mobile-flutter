import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/pdp_strings.dart';
import '../../core/l10n/shop_strings.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_typography.dart';
import '../../core/widgets/ui_kit.dart';
import '../account/local_preferences.dart';
import 'pdp_widgets.dart';

TextStyle _strong(BuildContext context, {Color? color}) =>
    DooryTypography.labelStrong(context)
        .copyWith(color: color ?? DooryColors.textPrimary);

Future<void> toggleStockWatch(
  BuildContext context,
  WidgetRef ref,
  int productId,
) async {
  final now = await ref
      .read(localIdSetProvider(stockWatchesKey).notifier)
      .toggle('$productId');
  if (context.mounted) {
    showToast(
      context,
      now ? PdpStrings.stockWatchOn : PdpStrings.stockWatchOff,
    );
  }
}

/// Price-drop and back-in-stock alerts: the account's when signed in, on the
/// device for a guest.
class PdpAlertsCard extends ConsumerWidget {
  const PdpAlertsCard({required this.productId, super.key});

  final int productId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = '$productId';
    final priceOn = ref.watch(localIdSetProvider(priceWatchesKey)).contains(id);
    final stockOn = ref.watch(localIdSetProvider(stockWatchesKey)).contains(id);
    return PdpBlock(
      padding: EdgeInsetsDirectional.zero,
      child: Column(
        children: [
          // BACKEND: AVAILABLE POST /product-watches {product_id, price_drop}
          // (auth). Signed in: the account watch (AccountListsController); guest:
          // on this device. Watch flags are not on GET /products/{id}.
          _PdpAlertRow(
            icon: Icons.trending_down,
            title: PdpStrings.priceDropAlert,
            value: priceOn,
            onChanged: () => _toggle(
              context,
              ref,
              key: priceWatchesKey,
              id: id,
              onText: ShopStrings.priceWatchOn,
              offText: ShopStrings.priceWatchOff,
            ),
          ),
          const PdpSectionDivider(),
          // BACKEND: AVAILABLE POST /product-watches {product_id, back_in_stock}
          // (auth). Signed in: the account watch (AccountListsController); guest:
          // on this device. Watch flags are not on GET /products/{id}.
          _PdpAlertRow(
            icon: Icons.notifications_active_outlined,
            title: PdpStrings.backInStockAlert,
            value: stockOn,
            onChanged: () => toggleStockWatch(context, ref, productId),
          ),
        ],
      ),
    );
  }
}

class _PdpAlertRow extends StatelessWidget {
  const _PdpAlertRow({
    required this.icon,
    required this.title,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final bool value;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onChanged,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 12, 12),
          child: Row(
            children: [
              Icon(icon, size: 20, color: DooryColors.primary),
              const SizedBox(width: 10),
              Expanded(child: Text(title, style: _strong(context))),
              // MD-61: a checkbox in place of the switch; same toggle.
              Checkbox(
                value: value,
                onChanged: (_) => onChanged(),
                activeColor: DooryColors.primary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<void> _toggle(
  BuildContext context,
  WidgetRef ref, {
  required String key,
  required String id,
  required String onText,
  required String offText,
}) async {
  final now = await ref.read(localIdSetProvider(key).notifier).toggle(id);
  if (context.mounted) showToast(context, now ? onText : offText);
}
