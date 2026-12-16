import 'package:material_ui/material_ui.dart';

import '../../core/l10n/doory_strings.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_typography.dart';
import '../../core/widgets/product_card.dart';
import '../../core/widgets/sample_badge.dart';
import '../../data/models/catalog_models.dart';

/// Home section title: Cairo 18/24 w700 (Trendyol), the old shelves' 20 sp
/// `shelf` style stays on other screens.
TextStyle homeSectionStyle(BuildContext context) =>
    DooryTypography.shelf(context).copyWith(
      fontSize: 18,
      height: 24 / 18,
      fontWeight: FontWeight.w700,
      color: DooryColors.textPrimary,
    );

/// Shared Home header: title, optional red «تجريبي», optional «عرض الكل».
class HomeSectionHeader extends StatelessWidget {
  const HomeSectionHeader({
    required this.title,
    this.sample = false,
    this.onViewAll,
    this.trailing,
    this.padding = const EdgeInsetsDirectional.fromSTEB(12, 0, 12, 0),
    super.key,
  });

  final String title;
  final bool sample;
  final VoidCallback? onViewAll;
  final Widget? trailing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 28),
        child: Row(
          children: [
            // The title block takes every pixel the trailing widgets leave,
            // so «عرض الكل» always sits at the far end (left in RTL). (A
            // Flexible title next to a Spacer split the free space in two:
            // long titles were cut at half width, short ones left «عرض
            // الكل» short of the edge.) A long title shrinks, never ellipsizes.
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: AlignmentDirectional.centerStart,
                      child: Semantics(
                        header: true,
                        child: Text(
                          title,
                          maxLines: 1,
                          softWrap: false,
                          style: homeSectionStyle(context),
                        ),
                      ),
                    ),
                  ),
                  if (sample) ...[
                    const SizedBox(width: 8),
                    const SampleBadge(),
                  ],
                ],
              ),
            ),
            ?trailing,
            if (onViewAll != null)
              TextButton(
                onPressed: onViewAll,
                style: TextButton.styleFrom(
                  minimumSize: const Size(44, 44),
                  padding: const EdgeInsetsDirectional.symmetric(horizontal: 4),
                  foregroundColor: DooryColors.primary,
                  backgroundColor: Colors.transparent,
                ),
                child: Text(
                  DooryStrings.viewAll,
                  style: DooryTypography.labelStrong(context).copyWith(
                    fontSize: 14,
                    height: 20 / 14,
                    fontWeight: FontWeight.w700,
                    color: DooryColors.primary,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Rounded gradient container of «عروض اليوم» (peach) and «وصل حديثًا»
/// (teal): margin 8, radius 16, 1.5 dp border in a stronger tint of the
/// section colour, 12 dp top and bottom. Put the rail in [HomeTintedRail].
class HomeTintedBox extends StatelessWidget {
  const HomeTintedBox({
    required this.top,
    required this.bottom,
    required this.child,
    super.key,
  });

  final Color top;
  final Color bottom;
  final Widget child;

  /// Border width (MD-30: clearer than the 1 dp hairline).
  static const borderWidth = 1.5;

  /// Fixed coloured strip on each side of the rail (MD-30).
  static const railInset = 16.0;

  /// The section colour, 15 points darker: peach #FBD7BA → ≈ #F7AD72,
  /// teal #CDEBE9 → ≈ #96D5D1.
  static Color borderFor(Color top) {
    final hsl = HSLColor.fromColor(top);
    return hsl.withLightness((hsl.lightness - 0.15).clamp(0.0, 1.0)).toColor();
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    // The rounded box stays put, 8 dp in from both screen edges; only the
    // rail inside it scrolls, clipped to the rounded shape so cards never
    // bleed past its edges (MD-29). The border is painted on top, so cards
    // sliding under the edge do not cover it.
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 8),
      child: DecoratedBox(
        position: DecorationPosition.foreground,
        decoration: BoxDecoration(
          borderRadius: radius,
          border: Border.all(color: borderFor(top), width: borderWidth),
        ),
        child: ClipRRect(
          borderRadius: radius,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [top, bottom],
              ),
            ),
            child: Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(0, 12, 0, 12),
              child: child,
            ),
          ),
        ),
      ),
    );
  }
}

/// The rail inside a [HomeTintedBox]: a fixed 16 dp coloured strip on each
/// side and the scrolling cards clipped to the area between them, so the
/// strips stay equal and visible before and during a swipe (MD-30).
class HomeTintedRail extends StatelessWidget {
  const HomeTintedRail({required this.products, super.key});

  final List<ProductCardModel> products;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.symmetric(
        horizontal: HomeTintedBox.railInset,
      ),
      child: ClipRect(
        child: HomeRail(
          products: products,
          edgePadding: 0,
          // Cards keep the size they had with the full box width.
          sizingExtra: HomeTintedBox.railInset * 2,
        ),
      ),
    );
  }
}

/// Horizontal product rail: the same list and card sizes as `ProductShelf`
/// (≈ 0.335 of the row per card), without the shelf header.
class HomeRail extends StatelessWidget {
  const HomeRail({
    required this.products,
    this.edgePadding = ProductCardMetrics.gap,
    this.sizingExtra = 0,
    super.key,
  });

  final List<ProductCardModel> products;

  /// Scrolling padding before the first and after the last card.
  final double edgePadding;

  /// Added to the rail width when sizing cards.
  final double sizingExtra;

  @override
  Widget build(BuildContext context) {
    final scale = ProductCardMetrics.scaleOf(context);
    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cardWidth = ProductCardMetrics.shelfCardWidth(
            constraints.maxWidth + sizingExtra,
            scale,
          );
          final viewers = ProductCardMetrics.anyViewers(products);
          return SizedBox(
            height: ProductCardMetrics.cardHeight(
              cardWidth,
              scale,
              showViewers: viewers,
            ),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: EdgeInsetsDirectional.symmetric(horizontal: edgePadding),
              itemCount: products.length,
              separatorBuilder: (context, index) =>
                  const SizedBox(width: ProductCardMetrics.gap),
              itemBuilder: (context, index) => ProductCard(
                product: products[index],
                width: cardWidth,
                showViewers: viewers,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// A plain shelf section (§5 «مختارات») or a tinted one (§6 «وصل حديثًا»).
class HomeProductSection extends StatelessWidget {
  const HomeProductSection({
    required this.title,
    required this.products,
    this.onViewAll,
    this.tint,
    super.key,
  });

  final String title;
  final List<ProductCardModel> products;
  final VoidCallback? onViewAll;

  /// (top, bottom) gradient; null keeps the white background.
  final (Color, Color)? tint;

  @override
  Widget build(BuildContext context) {
    if (products.isEmpty) return const SizedBox.shrink();
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HomeSectionHeader(title: title, onViewAll: onViewAll),
        SizedBox(height: tint == null ? 12 : 8),
        if (tint == null)
          HomeRail(products: products)
        else
          HomeTintedRail(products: products),
      ],
    );
    final colors = tint;
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 16),
      child: colors == null
          ? body
          : HomeTintedBox(top: colors.$1, bottom: colors.$2, child: body),
    );
  }
}
