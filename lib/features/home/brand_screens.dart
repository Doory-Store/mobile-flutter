import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/doory_strings.dart';
import '../../core/l10n/home_strings.dart';
import '../../core/routing/home_collection.dart';
import '../../core/widgets/chrome.dart';
import '../../data/models/home_models.dart';
import '../../data/repositories/providers.dart';
import '../../data/repositories/repo_result.dart';
import '../listing/listing_screen.dart';
import 'home_brands.dart';

/// One brand's products: the regular listing (sort, filters, paging) on
/// `GET /products?brand_id=<id>`.
// BACKEND: AVAILABLE `brand_id` on `GET /products` (live: brand 1 → 50).
class BrandListingScreen extends StatelessWidget {
  const BrandListingScreen({required this.brandId, this.name, super.key});

  final int brandId;
  final String? name;

  @override
  Widget build(BuildContext context) {
    return ListingScreen(
      slug: brandListingKey(brandId),
      title: (name == null || name!.trim().isEmpty)
          ? HomeStrings.brandsPage
          : name,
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
