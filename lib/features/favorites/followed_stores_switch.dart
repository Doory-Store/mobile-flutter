import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/favorites_strings.dart';
import '../../core/theme/doory_colors.dart';

/// What the «المتاجر المتابعة» tab lists.
enum FollowedStoresMode { stores, products }

/// Kept across tab switches while the app runs.
final followedStoresModeProvider = StateProvider<FollowedStoresMode>(
  (ref) => FollowedStoresMode.stores,
);

/// Trendyol's two-option pill switch «المتاجر» / «المنتجات»: a white 40 dp
/// track with a grey border; the selected half is filled orange.
class FollowedStoresSwitch extends StatelessWidget {
  const FollowedStoresSwitch({
    required this.mode,
    required this.onChanged,
    super.key,
  });

  final FollowedStoresMode mode;
  final ValueChanged<FollowedStoresMode> onChanged;

  static const height = 40.0;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('stores-mode-switch'),
      height: height,
      padding: const EdgeInsetsDirectional.all(3),
      decoration: BoxDecoration(
        color: DooryColors.surface,
        borderRadius: BorderRadius.circular(height / 2),
        border: Border.all(color: DooryColors.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Segment(
            key: const ValueKey('stores-mode-stores'),
            label: FavoritesStrings.storesModeStores,
            icon: Icons.storefront_outlined,
            selected: mode == FollowedStoresMode.stores,
            onTap: () => onChanged(FollowedStoresMode.stores),
          ),
          _Segment(
            key: const ValueKey('stores-mode-products'),
            label: FavoritesStrings.storesModeProducts,
            icon: Icons.grid_view_outlined,
            selected: mode == FollowedStoresMode.products,
            onTap: () => onChanged(FollowedStoresMode.products),
          ),
        ],
      ),
    );
  }
}

class _Segment extends StatelessWidget {
  const _Segment({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? DooryColors.textOnStrong : DooryColors.textPrimary;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? DooryColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(17),
          child: InkWell(
            borderRadius: BorderRadius.circular(17),
            onTap: selected ? null : onTap,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(icon, size: 16, color: color),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 14,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
