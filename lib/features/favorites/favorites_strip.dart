import 'package:material_ui/material_ui.dart';

import '../../core/l10n/favorites_strings.dart';
import '../../core/theme/doory_colors.dart';

enum FavoritesTab {
  favorites(
    'favorites',
    FavoritesStrings.tabFavorites,
    Icons.favorite,
    DooryColors.shortcutTerracotta,
    DooryColors.primary,
  ),
  alerts(
    'alerts',
    FavoritesStrings.tabAlerts,
    Icons.notifications,
    DooryColors.shortcutRose,
    DooryColors.tileRose,
  ),
  stores(
    'stores',
    FavoritesStrings.tabStores,
    Icons.storefront,
    DooryColors.shortcutGreen,
    DooryColors.tileGreen,
  ),
  history(
    'history',
    FavoritesStrings.tabHistory,
    Icons.history,
    DooryColors.shortcutTeal,
    DooryColors.tileTeal,
  );

  const FavoritesTab(this.key, this.label, this.icon, this.fill, this.tint);

  /// The `?tab=` value.
  final String key;
  final String label;
  final IconData icon;
  final Color fill;
  final Color tint;

  static FavoritesTab? parse(String? value) {
    for (final tab in values) {
      if (tab.key == value) return tab;
    }
    return null;
  }
}

/// The pinned white strip of four equal tab cards (right to left:
/// المفضلات، التنبيهات، المتاجر المتابعة، سجل التصفح), each with an icon
/// circle overlapping its top edge, after Trendyol.
class FavoritesStrip extends StatelessWidget {
  const FavoritesStrip({
    required this.selected,
    required this.onSelected,
    super.key,
  });

  final FavoritesTab selected;
  final ValueChanged<FavoritesTab> onSelected;

  static const height = 97.0;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: DooryColors.surface,
        border: Border(bottom: BorderSide(color: DooryColors.border)),
      ),
      child: SizedBox(
        key: const ValueKey('fav-strip'),
        height: height,
        child: Padding(
          padding: const EdgeInsetsDirectional.symmetric(horizontal: 12),
          child: Row(
            children: [
              for (final tab in FavoritesTab.values) ...[
                if (tab != FavoritesTab.values.first) const SizedBox(width: 8),
                Expanded(
                  child: _TabCard(
                    tab: tab,
                    selected: tab == selected,
                    onTap: () => onSelected(tab),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TabCard extends StatelessWidget {
  const _TabCard({
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  final FavoritesTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      selected: selected,
      button: true,
      label: '${FavoritesStrings.tabSemantics} ${tab.label}',
      excludeSemantics: true,
      child: MediaQuery.withNoTextScaling(
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            PositionedDirectional(
              top: 22,
              start: 0,
              end: 0,
              height: 63,
              child: Material(
                key: ValueKey('fav-tab-${tab.key}'),
                color: selected
                    ? DooryColors.primary
                    : DooryColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: selected ? null : onTap,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(4, 28, 4, 4),
                    child: Center(
                      child: Text(
                        tab.label,
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13,
                          height: 14 / 13,
                          fontWeight: FontWeight.w700,
                          color: selected
                              ? DooryColors.textOnStrong
                              : DooryColors.textPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            PositionedDirectional(
              top: 12,
              start: 0,
              end: 0,
              child: IgnorePointer(
                child: Center(
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: tab.fill,
                      shape: BoxShape.circle,
                      border: selected
                          ? Border.all(color: DooryColors.surface, width: 2)
                          : null,
                    ),
                    child: Icon(tab.icon, size: 20, color: tab.tint),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
