import 'package:material_ui/material_ui.dart';

import '../theme/doory_colors.dart';

/// Trendyol-style in-card gallery for large product cards: swipe sideways
/// through the photos without leaving the list, small dots show the
/// position, and a tap opens the product.
///
/// With one photo (or none) nothing swipes: [imageBuilder] is drawn once,
/// so the card behaves exactly like a static one.
class CardImageCarousel extends StatefulWidget {
  const CardImageCarousel({
    required this.urls,
    required this.imageBuilder,
    this.onTap,
    this.dotsBottom = 6,
    this.maxDots = 6,
    super.key,
  });

  /// Photo URLs in display order; the first is the card photo.
  final List<String> urls;

  /// Draws one photo (null when [urls] is empty).
  final Widget Function(BuildContext context, String? url) imageBuilder;

  final VoidCallback? onTap;

  /// Distance of the dots from the bottom edge (raise it above overlays).
  final double dotsBottom;

  /// At most this many photos are offered, so the dots stay small.
  final int maxDots;

  static const galleryKey = ValueKey<String>('card-gallery');

  /// Key of the dots row; carries the active page for tests.
  static ValueKey<String> activeKey(int page) =>
      ValueKey<String>('card-gallery-active-$page');

  @override
  State<CardImageCarousel> createState() => _CardImageCarouselState();
}

class _CardImageCarouselState extends State<CardImageCarousel> {
  final _controller = PageController();
  int _page = 0;

  List<String> get _urls => widget.urls.length > widget.maxDots
      ? widget.urls.sublist(0, widget.maxDots)
      : widget.urls;

  @override
  void didUpdateWidget(covariant CardImageCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_page >= _urls.length && _urls.isNotEmpty) {
      _page = 0;
      if (_controller.hasClients) _controller.jumpToPage(0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final urls = _urls;
    if (urls.length < 2) {
      final single = widget.imageBuilder(
        context,
        urls.isEmpty ? null : urls.first,
      );
      if (widget.onTap == null) return single;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onTap,
        child: single,
      );
    }
    return Stack(
      key: CardImageCarousel.galleryKey,
      fit: StackFit.expand,
      children: [
        // A horizontal PageView only claims horizontal drags, so vertical
        // list scrolling keeps working; ClampingScrollPhysics stops at the
        // first and last photo instead of bouncing.
        PageView.builder(
          controller: _controller,
          physics: const ClampingScrollPhysics(),
          itemCount: urls.length,
          onPageChanged: (page) => setState(() => _page = page),
          itemBuilder: (context, index) => GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: widget.imageBuilder(context, urls[index]),
          ),
        ),
        PositionedDirectional(
          start: 0,
          end: 0,
          bottom: widget.dotsBottom,
          child: IgnorePointer(
            child: Row(
              key: CardImageCarousel.activeKey(_page),
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var i = 0; i < urls.length; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    margin: const EdgeInsetsDirectional.symmetric(
                      horizontal: 2,
                    ),
                    width: i == _page ? 7 : 5,
                    height: i == _page ? 7 : 5,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i == _page
                          ? DooryColors.textPrimary
                          : DooryColors.surface,
                      border: Border.all(color: DooryColors.border, width: 0.5),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
