import 'package:material_ui/material_ui.dart';

import '../../core/l10n/home_strings.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_typography.dart';
import '../../core/widgets/safe_network_image.dart';
import '../../data/models/home_models.dart';
import 'home_widgets.dart';

/// §3 «تسوق حسب الماركة»: white 88×64 logo tiles; a tap opens the brand's
/// own listing, «عرض الكل» every brand.
// BACKEND: AVAILABLE `GET /home` → `brands[]` in `cms_sections[brands_row]`
// order; listing `GET /products?brand_id=`; all brands `GET /brands`.
// BACKEND: AVAILABLE `logo_url` (MD-39); a missing or broken logo shows the
// name on grey.
class HomeBrandsRow extends StatelessWidget {
  const HomeBrandsRow({required this.brands, super.key});

  final List<BrandTile> brands;

  @override
  Widget build(BuildContext context) {
    if (brands.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsetsDirectional.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HomeSectionHeader(
            title: HomeStrings.brandsTitle,
            onViewAll: () => pushBrands(context),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 64,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsetsDirectional.symmetric(horizontal: 8),
              itemCount: brands.length,
              separatorBuilder: (context, index) => const SizedBox(width: 8),
              itemBuilder: (context, index) =>
                  HomeBrandTile(brand: brands[index]),
            ),
          ),
        ],
      ),
    );
  }
}

class HomeBrandTile extends StatelessWidget {
  const HomeBrandTile({required this.brand, this.width = 88, super.key});

  final BrandTile brand;
  final double width;

  @override
  Widget build(BuildContext context) {
    final logo = brand.logoUrl?.trim();
    final name = ColoredBox(
      color: DooryColors.surfaceSubtle,
      child: Center(
        child: Padding(
          padding: const EdgeInsetsDirectional.all(6),
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: Text(
              brand.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: DooryTypography.family,
                fontSize: 12,
                height: 16 / 12,
                fontWeight: FontWeight.w700,
                color: DooryColors.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
    return Semantics(
      button: true,
      label: HomeStrings.brandSemantics(brand.name, brand.productCount),
      excludeSemantics: true,
      child: Material(
        color: DooryColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: const BorderSide(color: DooryColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => pushBrand(
            context,
            brand.id,
            name: brand.name,
            logoUrl: brand.logoUrl,
          ),
          child: SizedBox(
            width: width,
            height: 64,
            child: logo == null || logo.isEmpty
                ? name
                : Padding(
                    padding: const EdgeInsetsDirectional.all(10),
                    child: SafeNetworkImage(
                      imageUrl: logo,
                      fit: BoxFit.contain,
                      memCacheWidth: 220,
                      errorWidget: (context, url, error) => name,
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
