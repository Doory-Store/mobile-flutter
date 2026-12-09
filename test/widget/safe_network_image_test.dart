import 'package:cached_network_image/cached_network_image.dart';
import 'package:doory_mobile/core/widgets/safe_network_image.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _host(String url) => MaterialApp(
  home: Scaffold(
    body: SizedBox(
      width: 120,
      height: 120,
      child: SafeNetworkImage(
        imageUrl: url,
        memCacheWidth: 360,
        errorWidget: (context, _, _) => const Icon(Icons.image_outlined),
      ),
    ),
  ),
);

void main() {
  tearDown(BrokenImageUrls.clear);

  testWidgets('an SVG photo shows the placeholder without loading it', (
    tester,
  ) async {
    await tester.pumpWidget(
      _host('https://example.test/storage/media/product-placeholder.svg'),
    );
    expect(find.byType(CachedNetworkImage), findsNothing);
    expect(find.byIcon(Icons.image_outlined), findsOneWidget);
  });

  testWidgets('a URL that failed to decode is not decoded again', (
    tester,
  ) async {
    const url = 'https://example.test/storage/brands/stub.webp';
    await tester.pumpWidget(_host(url));
    // First time: the normal cached image (it may fail).
    expect(find.byType(CachedNetworkImage), findsOneWidget);

    // Its decode failed once (errorListener).
    final image = tester.widget<CachedNetworkImage>(
      find.byType(CachedNetworkImage),
    );
    image.errorListener!(Exception('Input contained an error'));
    expect(BrokenImageUrls.contains(url), isTrue);

    // Rebuilt later (e.g. back on Home): the placeholder at once.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(_host(url));
    expect(find.byType(CachedNetworkImage), findsNothing);
    expect(find.byIcon(Icons.image_outlined), findsOneWidget);
  });

  testWidgets('good photos still use the cached network image', (tester) async {
    await tester.pumpWidget(
      _host('https://example.test/storage/products/1/card.webp'),
    );
    final image = tester.widget<CachedNetworkImage>(
      find.byType(CachedNetworkImage),
    );
    expect(image.memCacheWidth, 360);
    expect(BrokenImageUrls.contains(image.imageUrl), isFalse);
  });

  test('the remembered set is bounded', () {
    for (var i = 0; i < 600; i++) {
      BrokenImageUrls.add('https://example.test/$i.webp');
    }
    expect(BrokenImageUrls.contains('https://example.test/0.webp'), isFalse);
    expect(BrokenImageUrls.contains('https://example.test/599.webp'), isTrue);
  });
}
