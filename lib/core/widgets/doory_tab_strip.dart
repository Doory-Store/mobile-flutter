import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/doory_colors.dart';
import '../theme/doory_typography.dart';

/// Underline tabs in equal widths (MD-67), over a stock [TabBar].
///
/// Every tab gets the same width; the 2 dp [DooryColors.primary] underline
/// spans the selected tab's full width over a 1 dp [DooryColors.border]
/// divider. Labels are Cairo 14 sp w600 in both states (only the colour
/// changes, so nothing moves on selection) and wrap to two centred lines when
/// they do not fit (no ellipsis, no scaling).
///
/// In an [AppBar.bottom], wrap it in a [PreferredSize] of [heightFor] so the
/// strip grows with large text.
class DooryTabStrip extends StatelessWidget implements PreferredSizeWidget {
  const DooryTabStrip({
    required this.labels,
    this.tabKeys,
    this.controller,
    this.barKey,
    super.key,
  }) : assert(tabKeys == null || tabKeys.length == labels.length);

  final List<String> labels;

  /// One key per tab, on its [Tab].
  final List<Key>? tabKeys;

  /// Falls back to the [DefaultTabController] above when null.
  final TabController? controller;

  /// Key on the inner [TabBar] (keeps existing finders working).
  final Key? barKey;

  static const double indicatorHeight = 2;
  static const double minTabHeight = 46;

  /// Tab height: 46 dp, or taller when two lines of 18 dp text need more.
  static double tabHeightFor(BuildContext context) => math.max(
    minTabHeight,
    (2 * MediaQuery.textScalerOf(context).scale(18)).ceilToDouble() + 4,
  );

  /// Strip height: the tab plus the indicator (48 dp up to text scale 1.15).
  static double heightFor(BuildContext context) =>
      tabHeightFor(context) + indicatorHeight;

  @override
  Size get preferredSize =>
      const Size.fromHeight(minTabHeight + indicatorHeight);

  static const _labelStyle = TextStyle(
    fontFamily: DooryTypography.family,
    fontSize: 14,
    height: 18 / 14,
    fontWeight: FontWeight.w600,
  );

  @override
  Widget build(BuildContext context) {
    final tabHeight = tabHeightFor(context);
    return ColoredBox(
      color: DooryColors.surface,
      child: TabBar(
        key: barKey,
        controller: controller,
        isScrollable: false,
        tabAlignment: TabAlignment.fill,
        labelPadding: const EdgeInsets.symmetric(horizontal: 8),
        labelColor: DooryColors.primary,
        unselectedLabelColor: DooryColors.textSecondary,
        labelStyle: _labelStyle,
        unselectedLabelStyle: _labelStyle,
        indicatorColor: DooryColors.primary,
        indicator: const UnderlineTabIndicator(
          borderSide: BorderSide(
            width: indicatorHeight,
            color: DooryColors.primary,
          ),
        ),
        indicatorSize: TabBarIndicatorSize.tab,
        indicatorWeight: indicatorHeight,
        dividerColor: DooryColors.border,
        dividerHeight: 1,
        overlayColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.pressed)
              ? DooryColors.primarySubtle
              : null,
        ),
        tabs: [
          for (var i = 0; i < labels.length; i++)
            Tab(
              key: tabKeys?[i],
              height: tabHeight,
              child: Text(
                labels[i],
                maxLines: 2,
                softWrap: true,
                textAlign: TextAlign.center,
                // A wrapped label's box hugs its longest line, so it is
                // centred in the tab like a one-line label.
                textWidthBasis: TextWidthBasis.longestLine,
              ),
            ),
        ],
      ),
    );
  }
}
