import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/l10n/home_strings.dart';
import '../../core/routing/nav.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_typography.dart';
import '../../core/widgets/safe_network_image.dart';
import '../../core/widgets/sample_badge.dart';
import '../../core/widgets/ui_kit.dart';
import '../../data/models/home_models.dart';

/// §2 Promo carousel: swipeable, `n/N` pill, auto-advance every 5 s.
///
/// Real `banners[]` when the server has any; otherwise 4 sample banners
/// drawn in code with the red «تجريبي».
// BACKEND: AVAILABLE `GET /home` → `banners[]` (= `GET /banners?placement=
// home_hero`), EMPTY on live (9 Dec 2026) → sample.
class HomeBannerCarousel extends StatefulWidget {
  const HomeBannerCarousel({required this.banners, super.key});

  final List<HomeBanner> banners;

  @override
  State<HomeBannerCarousel> createState() => _HomeBannerCarouselState();
}

class _HomeBannerCarouselState extends State<HomeBannerCarousel> {
  final _controller = PageController();
  Timer? _timer;
  var _page = 0;
  var _touching = false;

  bool get _sample => widget.banners.isEmpty;

  int get _count =>
      _sample ? HomeStrings.sampleBanners.length : widget.banners.length;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncTimer();
  }

  @override
  void didUpdateWidget(HomeBannerCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_page >= _count) _page = 0;
    _syncTimer();
  }

  void _syncTimer() {
    final run =
        _count > 1 &&
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context);
    if (!run) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _timer ??= Timer.periodic(const Duration(seconds: 5), (_) => _advance());
  }

  void _advance() {
    if (!mounted || _touching || !_controller.hasClients) return;
    final next = (_page + 1) % _count;
    _controller.animateToPage(
      next,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _open(HomeBanner banner) {
    final link = banner.linkUrl;
    if (link == null) return;
    final uri = Uri.tryParse(link);
    if (uri == null) return;
    final segments = uri.pathSegments;
    // Only in-app paths; an external URL is never opened.
    if (segments.length >= 3 && segments[0] == 'ar') {
      switch (segments[1]) {
        case 'p':
          pushProduct(context, segments[2]);
        case 'c':
          pushCategory(context, segments[2]);
        case 's':
          pushStore(context, segments[2]);
      }
      return;
    }
    if (segments.length == 2 &&
        segments[0] == 'ar' &&
        segments[1] == 'search') {
      pushSearch(context, uri.queryParameters['q'] ?? '');
    }
  }

  @override
  Widget build(BuildContext context) {
    final count = _count;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(8, 8, 8, 0),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final height = constraints.maxWidth * 0.26;
          return SizedBox(
            height: height,
            // «إعلان n من N» is announced when the page changes.
            child: Semantics(
              container: true,
              liveRegion: true,
              label: HomeStrings.bannerOf(_page + 1, count),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Listener(
                  onPointerDown: (_) => _touching = true,
                  onPointerUp: (_) => _touching = false,
                  onPointerCancel: (_) => _touching = false,
                  child: Stack(
                    children: [
                      PageView.builder(
                        controller: _controller,
                        itemCount: count,
                        onPageChanged: (page) => setState(() => _page = page),
                        itemBuilder: (context, index) {
                          if (_sample) {
                            final (headline, subline) =
                                HomeStrings.sampleBanners[index];
                            return _SampleBanner(
                              headline: headline,
                              subline: subline,
                            );
                          }
                          final banner = widget.banners[index];
                          return Semantics(
                            label: banner.title,
                            image: true,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: banner.linkUrl == null
                                  ? null
                                  : () => _open(banner),
                              child: SafeNetworkImage(
                                imageUrl: banner.imageUrl,
                                fit: BoxFit.cover,
                                memCacheWidth: 900,
                                errorWidget: (context, url, error) =>
                                    const ColoredBox(
                                      color: DooryColors.surfaceSubtle,
                                    ),
                              ),
                            ),
                          );
                        },
                      ),
                      if (_sample)
                        const PositionedDirectional(
                          top: 8,
                          end: 8,
                          child: SampleBadge(),
                        ),
                      if (count > 1)
                        PositionedDirectional(
                          end: 8,
                          bottom: 8,
                          child: _PagePill(index: _page + 1, total: count),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _PagePill extends StatelessWidget {
  const _PagePill({required this.index, required this.total});

  final int index;
  final int total;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(4),
        ),
        child: SizedBox(
          height: 17,
          child: Padding(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 6),
            child: Center(
              widthFactor: 1,
              child: MediaQuery.withNoTextScaling(
                child: Text(
                  '$index/$total',
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(
                    fontFamily: DooryTypography.family,
                    fontSize: 12,
                    height: 14 / 12,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SampleBanner extends StatelessWidget {
  const _SampleBanner({required this.headline, required this.subline});

  final String headline;
  final String subline;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => showToast(context, HomeStrings.sampleBanner),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: AlignmentDirectional(1, -0.36),
            end: AlignmentDirectional(-1, 0.36),
            colors: [DooryColors.homeBannerStart, DooryColors.homeBannerEnd],
          ),
        ),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 72, 8),
          child: Align(
            alignment: AlignmentDirectional.centerStart,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.15,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      headline,
                      style: const TextStyle(
                        fontFamily: DooryTypography.family,
                        fontSize: 20,
                        height: 26 / 20,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      subline,
                      style: TextStyle(
                        fontFamily: DooryTypography.family,
                        fontSize: 12,
                        height: 16 / 12,
                        color: Colors.white.withValues(alpha: 0.85),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      height: 28,
                      padding: const EdgeInsetsDirectional.symmetric(
                        horizontal: 14,
                      ),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Text(
                        HomeStrings.shopNow,
                        style: TextStyle(
                          fontFamily: DooryTypography.family,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: DooryColors.primary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
