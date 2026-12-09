import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';

/// Image URLs this app run has failed to decode, plus SVGs (the app has no
/// SVG decoder). A failed image is never cached by Flutter, so without this
/// every rebuild (each return to Home, each scroll back) would read the file
/// again, run the platform decoder again and fail again.
// BACKEND: the live API sends some photos the app cannot decode:
// `storage/media/product-placeholder.svg` (GET /home → featured[].photo) and
// 44-byte `.webp` stubs (brand logos, store banners).
class BrokenImageUrls {
  BrokenImageUrls._();

  static const _max = 500;
  static final _urls = <String>{};

  /// True when [url] is known not to decode (shown as the error widget
  /// straight away, without a request or a decode).
  static bool contains(String url) =>
      _urls.contains(url) ||
      Uri.tryParse(url)?.path.toLowerCase().endsWith('.svg') == true;

  static void add(String url) {
    if (_urls.length >= _max) _urls.remove(_urls.first);
    _urls.add(url);
  }

  @visibleForTesting
  static void clear() => _urls.clear();
}

/// [CachedNetworkImage] that remembers URLs which failed to decode and
/// shows [errorWidget] for them at once instead of decoding them again.
/// Same look as [CachedNetworkImage] for every other URL.
class SafeNetworkImage extends StatelessWidget {
  const SafeNetworkImage({
    required this.imageUrl,
    this.placeholder,
    this.errorWidget,
    this.width,
    this.height,
    this.fit,
    this.alignment = Alignment.center,
    this.color,
    this.memCacheWidth,
    this.fadeInDuration = const Duration(milliseconds: 500),
    super.key,
  });

  final String imageUrl;
  final PlaceholderWidgetBuilder? placeholder;
  final LoadingErrorWidgetBuilder? errorWidget;
  final double? width;
  final double? height;
  final BoxFit? fit;
  final Alignment alignment;
  final Color? color;
  final int? memCacheWidth;
  final Duration fadeInDuration;

  @override
  Widget build(BuildContext context) {
    final error = errorWidget;
    if (error != null && BrokenImageUrls.contains(imageUrl)) {
      return SizedBox(
        width: width,
        height: height,
        child: error(context, imageUrl, const _KnownBroken()),
      );
    }
    return CachedNetworkImage(
      imageUrl: imageUrl,
      placeholder: placeholder,
      errorWidget: errorWidget,
      width: width,
      height: height,
      fit: fit,
      alignment: alignment,
      color: color,
      memCacheWidth: memCacheWidth,
      fadeInDuration: fadeInDuration,
      errorListener: (_) => BrokenImageUrls.add(imageUrl),
    );
  }
}

class _KnownBroken {
  const _KnownBroken();

  @override
  String toString() => 'Image failed to decode earlier in this run';
}
