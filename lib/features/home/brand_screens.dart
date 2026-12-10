import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/doory_strings.dart';
import '../../core/l10n/home_strings.dart';
import '../../core/routing/home_collection.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_typography.dart';
import '../../core/widgets/chrome.dart';
import '../../core/widgets/safe_network_image.dart';
import '../../data/models/home_models.dart';
import '../../data/repositories/providers.dart';
import '../../data/repositories/repo_result.dart';
import '../listing/listing_screen.dart';
import 'home_brands.dart';

/// One brand's products: the regular listing (sort, filters, paging) on
/// `GET /products?brand_id=<id>`, under a logo + name header.
// BACKEND: AVAILABLE `brand_id` on `GET /products` (live: brand 1 → 50).
class BrandListingScreen extends StatelessWidget {
  const BrandListingScreen({
    required this.brandId,
    this.name,
    this.logoUrl,
    super.key,
  });

  final int brandId;
  final String? name;

  /// From the tapped tile; without it the header looks the brand up.
  final String? logoUrl;

  @override
  Widget build(BuildContext context) {
    final title = (name == null || name!.trim().isEmpty)
        ? HomeStrings.brandsPage
        : name!;
    return ListingScreen(
      slug: brandListingKey(brandId),
      title: title,
      header: BrandHeader(brandId: brandId, name: title, logoUrl: logoUrl),
    );
  }
}

/// The brand page's logo, or (deep links) the brand's `logo_url` looked up on
/// `GET /brands`; null while loading or when the brand has none.
// BACKEND: MISSING `GET /brands/{id}` (404 on live, 9 Dec 2026), so a deep
// link reads one `GET /brands` page.
final brandLogoProvider = FutureProvider.autoDispose.family<String?, int>((
  ref,
  brandId,
) async {
  final result = await ref.read(catalogRepositoryProvider).brands(perPage: 100);
  if (result case RepoOk<BrandPage>(:final data)) {
    for (final brand in data.items) {
      if (brand.id == brandId) return brand.logoUrl;
    }
  }
  return null;
});

/// Brand page header: the logo in a white tile (the name on grey when there
/// is no logo or it fails to load) next to the brand name.
// BACKEND: AVAILABLE `logo_url` on `GET /brands` / `GET /home` → `brands[]`.
class BrandHeader extends ConsumerWidget {
  const BrandHeader({
    required this.brandId,
    required this.name,
    this.logoUrl,
    super.key,
  });

  final int brandId;
  final String name;
  final String? logoUrl;

  static const logoKey = ValueKey<String>('brand-header-logo');
  static const fallbackKey = ValueKey<String>('brand-header-fallback');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final given = logoUrl?.trim();
    final logo = (given != null && given.isNotEmpty)
        ? given
        : ref.watch(brandLogoProvider(brandId)).asData?.value?.trim();
    final fallback = ColoredBox(
      key: fallbackKey,
      color: DooryColors.surfaceSubtle,
      child: Center(
        child: Padding(
          padding: const EdgeInsetsDirectional.all(4),
          child: Text(
            name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: DooryTypography.family,
              fontSize: 11,
              height: 14 / 11,
              fontWeight: FontWeight.w700,
              color: DooryColors.textPrimary,
            ),
          ),
        ),
      ),
    );
    return Container(
      color: DooryColors.surface,
      padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 12, 8),
      child: Row(
        children: [
          Container(
            width: 72,
            height: 48,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: DooryColors.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: DooryColors.border),
            ),
            child: logo == null || logo.isEmpty
                ? fallback
                : Padding(
                    padding: const EdgeInsetsDirectional.all(6),
                    child: SafeNetworkImage(
                      key: logoKey,
                      imageUrl: logo,
                      fit: BoxFit.contain,
                      memCacheWidth: 220,
                      errorWidget: (context, url, error) => fallback,
                    ),
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: DooryTypography.body(context).copyWith(
                fontSize: 16,
                height: 22 / 16,
                fontWeight: FontWeight.w700,
                color: DooryColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// «الماركات»: every brand in a 3-column grid, paged from `GET /brands`.
// BACKEND: AVAILABLE `GET /brands` (`data[]`, `meta`).
class BrandsScreen extends ConsumerStatefulWidget {
  const BrandsScreen({super.key});

  @override
  ConsumerState<BrandsScreen> createState() => _BrandsScreenState();
}

class _BrandsScreenState extends ConsumerState<BrandsScreen> {
  final _brands = <BrandTile>[];
  var _page = 0;
  var _lastPage = 1;
  var _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_load);
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading) return;
    if (!reset && _page >= _lastPage) return;
    setState(() {
      _loading = true;
      _error = null;
      if (reset) {
        _brands.clear();
        _page = 0;
        _lastPage = 1;
      }
    });
    final result = await ref
        .read(catalogRepositoryProvider)
        .brands(page: _page + 1);
    if (!mounted) return;
    setState(() {
      _loading = false;
      switch (result) {
        case RepoOk<BrandPage>(:final data):
          final seen = {for (final brand in _brands) brand.id};
          _brands.addAll(data.items.where((brand) => seen.add(brand.id)));
          _page = data.meta.page;
          _lastPage = data.meta.lastPage;
        case RepoRejected<BrandPage>(:final message):
          _error = message;
        case RepoUnavailable<BrandPage>(:final message):
          _error = message ?? DooryStrings.unavailable;
        case RepoNotFound<BrandPage>():
          _lastPage = 0;
      }
    });
  }

  bool _nearEnd(ScrollNotification notification) {
    if (notification.metrics.extentAfter < 300) _load();
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final Widget body;
    if (_brands.isEmpty && _loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_brands.isEmpty && _error != null) {
      body = StatusMessage(
        title: _error!,
        actionLabel: DooryStrings.retry,
        onAction: () => _load(reset: true),
      );
    } else if (_brands.isEmpty) {
      body = const StatusMessage(title: DooryStrings.unavailable);
    } else {
      body = NotificationListener<ScrollNotification>(
        onNotification: _nearEnd,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final tileWidth = (constraints.maxWidth - 32) / 3;
            return GridView.builder(
              padding: const EdgeInsetsDirectional.all(8),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                mainAxisExtent: 64,
              ),
              itemCount: _brands.length,
              itemBuilder: (context, index) =>
                  HomeBrandTile(brand: _brands[index], width: tileWidth),
            );
          },
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text(HomeStrings.brandsPage)),
      body: body,
    );
  }
}
