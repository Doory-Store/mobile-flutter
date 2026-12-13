import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/categories/categories_landing_screen.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_transport.dart';

// MD-56: the «كل الفئات» cards (every card in the grid) give the photo less
// room, 35% of the card width and 76 dp tall (was 50% and 87 dp), so a long
// title such as «مستلزمات الحيوانات الأليفة» is shown whole.

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

// The ten roots of the live GET /categories (cats-live.json, 13 Dec 2026).
const _liveRoots = [
  'عام',
  'مخبوزات',
  'بقالة',
  'ألبان وأجبان',
  'خضار وفواكه',
  'حلويات',
  'منظفات',
  'العناية الشخصية',
  'القرطاسية والمكتب',
  'مستلزمات الحيوانات الأليفة',
];

final _categories = [
  for (var i = 0; i < _liveRoots.length; i++)
    {
      'id': i + 1,
      'name': _liveRoots[i],
      'slug': 'root-${i + 1}',
      'parent_id': null,
      'image': 'https://example.test/${i + 1}.webp',
    },
];

Future<void> _cairo() async {
  final loader = FontLoader('Cairo');
  for (final a in ['Regular', 'SemiBold', 'Bold']) {
    loader.addFont(rootBundle.load('assets/fonts/Cairo-$a.ttf'));
  }
  await loader.load();
}

Future<void> _pump(WidgetTester tester, double width, double scale) async {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiTransportProvider.overrideWith(
          (ref) => FakeTransport((path, query) async {
            if (path == '/categories') return _categories;
            throw const ApiException(ApiFailureKind.notFound, 'no');
          }),
        ),
        appConfigProvider.overrideWithValue(_config),
      ],
      child: MaterialApp(
        theme: dooryTheme(),
        locale: const Locale('ar'),
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: const CategoriesLandingScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(_cairo);

  for (final (width, scale) in [(411.0, 1.15), (360.0, 1.0), (360.0, 1.3)]) {
    testWidgets('landing cards show every live label whole at '
        '${width.toInt()} dp, text x$scale', (tester) async {
      await _pump(tester, width, scale);
      expect(tester.takeException(), isNull);
      expect(find.byType(CategoryLandingCard), findsWidgets);

      for (final name in _liveRoots) {
        final title = find.descendant(
          of: find.byType(CategoryLandingCard),
          matching: find.text(name),
        );
        // The grid is lazy: scroll the card in before measuring.
        await tester.ensureVisible(title);
        await tester.pump();
        expect(title, findsOneWidget, reason: name);
        final paragraph = tester.renderObject<RenderParagraph>(title);
        expect(paragraph.didExceedMaxLines, isFalse, reason: '$name cut');
        // No single word wider than the title box (it would be broken).
        final box = paragraph.size.width;
        for (final word in name.split(' ')) {
          final painter = TextPainter(
            text: TextSpan(text: word, style: paragraph.text.style),
            textDirection: TextDirection.rtl,
            textScaler: paragraph.textScaler,
          )..layout();
          expect(
            painter.width,
            lessThanOrEqualTo(box + 0.5),
            reason: '«$word» of «$name» is wider than its box',
          );
        }
        // The title box stays inside the card.
        final card = tester.getRect(
          find.ancestor(of: title, matching: find.byType(CategoryLandingCard)),
        );
        final rect = tester.getRect(title);
        expect(rect.left, greaterThanOrEqualTo(card.left - 0.5));
        expect(rect.right, lessThanOrEqualTo(card.right + 0.5));
        expect(rect.bottom, lessThanOrEqualTo(card.bottom + 0.5));
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('every card gets the same smaller photo: 35% wide, 76 dp tall', (
    tester,
  ) async {
    await _pump(tester, 360, 1);
    expect(CategoryLandingCard.photoFraction, 0.35);
    expect(CategoryLandingCard.photoHeight, 76);
    final cards = find.byType(CategoryLandingCard);
    expect(cards, findsWidgets);
    for (final element in cards.evaluate()) {
      final card = find.byElementPredicate((e) => e == element);
      final size = tester.getSize(card);
      final photos = find.descendant(
        of: card,
        matching: find.byWidgetPredicate(
          (w) => w is Positioned && w.height == 76,
        ),
      );
      expect(photos, findsOneWidget);
      final photo = tester.widget<Positioned>(photos);
      expect(photo.width, closeTo(size.width * 0.35, 0.01));
      expect(size.height, 87);
    }
  });
}
