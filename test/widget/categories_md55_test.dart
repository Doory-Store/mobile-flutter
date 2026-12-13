import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/l10n/catalog_strings.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/categories/categories_screen.dart';
import 'package:doory_mobile/features/categories/category_rail.dart';
import 'package:doory_mobile/features/categories/category_tile_grid.dart';
import 'package:doory_mobile/features/listing/listing_screen.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_transport.dart';

// MD-55: the «الفئات» filter group shows only the entered category's
// sub-categories as checkboxes with «الكل» (several ticks cannot be sent to
// GET /products yet, so they fall back to the page category); no grey block
// under the group rows; 16 dp above the price fields; a wider categories rail
// so «مستلزمات الحيوانات الأليفة» is shown whole.

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

const _longChild = 'مستلزمات المطبخ والأدوات المنزلية المتنوعة للعائلة الكبيرة';
const _petsName = 'مستلزمات الحيوانات الأليفة';

const _categories = [
  {'id': 3, 'name': 'بقالة', 'slug': 'grocery', 'parent_id': null},
  {'id': 11, 'name': 'حبوب', 'slug': 'grocery-grains', 'parent_id': 3},
  {'id': 12, 'name': 'زيوت', 'slug': 'grocery-oil', 'parent_id': 3},
  {'id': 13, 'name': _longChild, 'slug': 'kitchen', 'parent_id': 3},
  {'id': 111, 'name': 'برغل', 'slug': 'bulgur', 'parent_id': 11},
  {'id': 20, 'name': 'ألبان', 'slug': 'dairy', 'parent_id': null},
  {'id': 21, 'name': 'أجبان', 'slug': 'cheese', 'parent_id': 20},
  {'id': 40, 'name': 'فارغة', 'slug': 'leaf', 'parent_id': null},
  {'id': 41, 'name': 'عام', 'slug': 'general', 'parent_id': null},
  {
    'id': 51,
    'name': 'القرطاسية والمكتب',
    'slug': 'stationery',
    'parent_id': null,
  },
  {'id': 56, 'name': _petsName, 'slug': 'pets', 'parent_id': null},
  {'id': 57, 'name': 'طعام الحيوانات', 'slug': 'pet-food', 'parent_id': 56},
];

Future<void> _cairo() async {
  final loader = FontLoader('Cairo');
  for (final a in ['Regular', 'SemiBold', 'Bold']) {
    loader.addFont(rootBundle.load('assets/fonts/Cairo-$a.ttf'));
  }
  await loader.load();
}

class _Rig {
  final products = <Map<String, dynamic>>[];

  FakeTransport transport() => FakeTransport((path, query) async {
    if (path == '/categories') return _categories;
    if (path == '/products') {
      products.add(Map<String, dynamic>.from(query ?? const {}));
      return {
        'data': [
          {
            'id': 1,
            'slug': '1',
            'name': 'منتج',
            'price_syp': 15000,
            'available': true,
            'can_purchase': true,
            'store_name': 'متجر',
          },
        ],
        'meta': {'page': 1, 'per_page': 24, 'total': 1, 'last_page': 1},
      };
    }
    throw const ApiException(ApiFailureKind.notFound, 'no');
  });

  Map<String, dynamic> get last => products.last;
}

void _view(WidgetTester tester, double width, double scale) {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<List<Override>> _overrides(_Rig rig) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  return [
    sharedPreferencesProvider.overrideWithValue(prefs),
    apiTransportProvider.overrideWith((ref) => rig.transport()),
    appConfigProvider.overrideWithValue(_config),
  ];
}

Widget _app(Widget home, List<Override> overrides) => ProviderScope(
  overrides: overrides,
  child: MaterialApp(
    theme: dooryTheme(),
    locale: const Locale('ar'),
    // RTL above the navigator, so the pushed filter screen is RTL too.
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: home,
  ),
);

Future<_Rig> _pumpListing(
  WidgetTester tester, {
  String slug = 'grocery',
  bool categoriesGroup = true,
  double width = 390,
  double scale = 1,
}) async {
  _view(tester, width, scale);
  final rig = _Rig();
  await tester.pumpWidget(
    _app(
      ListingScreen(slug: slug, categoriesFilterGroup: categoriesGroup),
      await _overrides(rig),
    ),
  );
  await tester.pumpAndSettle();
  return rig;
}

Future<void> _openFilter(WidgetTester tester) async {
  await tester.tap(find.text(CatalogStrings.filter));
  await tester.pumpAndSettle();
}

Future<void> _openGroup(WidgetTester tester) async {
  await _openFilter(tester);
  await tester.tap(find.text(CatalogStrings.categories));
  await tester.pumpAndSettle();
}

Finder _row(Object id) => find.byKey(ValueKey('filter-category-$id'));

Finder _checked(Object id) =>
    find.descendant(of: _row(id), matching: find.byIcon(Icons.check_box));

Future<void> _applyAndShow(WidgetTester tester) async {
  await tester.tap(find.text(CatalogStrings.apply));
  await tester.pumpAndSettle();
  await tester.tap(find.textContaining(CatalogStrings.showResults));
  await tester.pumpAndSettle();
}

final _grey120 = find.byWidgetPredicate(
  (w) => w is SizedBox && w.height == 120 && w.child == null,
);

void main() {
  setUpAll(_cairo);

  group('«الفئات» sub-page', () {
    testWidgets('shows «الكل» and only the entered category\'s children', (
      tester,
    ) async {
      await _pumpListing(tester);
      await _openGroup(tester);
      expect(_row('all'), findsOneWidget);
      expect(find.text(CatalogStrings.categoriesAll), findsOneWidget);
      for (final name in ['حبوب', 'زيوت', _longChild]) {
        expect(find.text(name), findsOneWidget, reason: name);
      }
      // Not the entered category itself, its grandchildren, or other roots.
      for (final name in ['بقالة', 'برغل', 'ألبان', 'أجبان']) {
        expect(find.text(name), findsNothing, reason: name);
      }
      // Checkboxes, «الكل» ticked by default.
      expect(find.byIcon(Icons.radio_button_checked), findsNothing);
      expect(_checked('all'), findsOneWidget);
      expect(find.byIcon(Icons.check_box), findsOneWidget);
    });

    testWidgets('one tick sends that sub-category as category', (tester) async {
      final rig = await _pumpListing(tester);
      await _openGroup(tester);
      await tester.tap(find.text('زيوت'));
      await tester.pumpAndSettle();
      expect(_checked(12), findsOneWidget);
      expect(_checked('all'), findsNothing);
      expect(
        find.byKey(const ValueKey('filter-category-multi-note')),
        findsNothing,
      );
      await _applyAndShow(tester);
      expect(rig.last['category'], 12);
    });

    testWidgets('several ticks: note shown, request falls back to the page '
        'category (BACKEND: MISSING multi-category)', (tester) async {
      final rig = await _pumpListing(tester);
      await _openGroup(tester);
      await tester.tap(find.text('زيوت'));
      await tester.pump();
      await tester.tap(find.text('حبوب'));
      await tester.pumpAndSettle();
      expect(_checked(12), findsOneWidget);
      expect(_checked(11), findsOneWidget);
      expect(
        find.byKey(const ValueKey('filter-category-multi-note')),
        findsOneWidget,
      );
      expect(find.text(CatalogStrings.categoriesMultiNote), findsOneWidget);

      await tester.tap(find.text(CatalogStrings.apply));
      await tester.pumpAndSettle();
      // Both names under the row; one active filter on the badge.
      expect(find.text('حبوب، زيوت'), findsOneWidget);
      await tester.tap(find.textContaining(CatalogStrings.showResults));
      await tester.pumpAndSettle();
      expect(rig.last['category'], 3);
      // No client-side merge: one /products call per load, never an id list.
      expect(rig.last['category'], isA<int>());
      expect(find.text('1'), findsWidgets);
    });

    testWidgets('«الكل» clears the ticks; unticking returns to «الكل»', (
      tester,
    ) async {
      final rig = await _pumpListing(tester);
      await _openGroup(tester);
      await tester.tap(find.text('زيوت'));
      await tester.pump();
      await tester.tap(find.text('حبوب'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(CatalogStrings.categoriesAll));
      await tester.pumpAndSettle();
      expect(_checked('all'), findsOneWidget);
      expect(find.byIcon(Icons.check_box), findsOneWidget);
      expect(
        find.byKey(const ValueKey('filter-category-multi-note')),
        findsNothing,
      );

      await tester.tap(find.text('زيوت'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('زيوت'));
      await tester.pumpAndSettle();
      expect(_checked('all'), findsOneWidget);
      await _applyAndShow(tester);
      expect(rig.last['category'], 3);
    });

    testWidgets('a category without sub-categories has no «الفئات» row', (
      tester,
    ) async {
      await _pumpListing(tester, slug: 'leaf');
      await _openFilter(tester);
      expect(find.text(CatalogStrings.categories), findsNothing);
      expect(find.text(CatalogStrings.price), findsOneWidget);
    });

    for (final width in [411.0, 360.0]) {
      for (final scale in [1.0, 1.15]) {
        testWidgets('layout at ${width.toInt()} dp, text x$scale', (
          tester,
        ) async {
          await _pumpListing(tester, width: width, scale: scale);
          await _openFilter(tester);
          expect(tester.takeException(), isNull);
          await tester.tap(find.text(CatalogStrings.categories));
          await tester.pumpAndSettle();
          await tester.tap(find.text('زيوت'));
          await tester.pump();
          await tester.tap(find.text(_longChild));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          for (final id in ['all', 11, 12, 13, 'multi-note']) {
            final finder = id == 'multi-note'
                ? find.byKey(const ValueKey('filter-category-multi-note'))
                : _row(id);
            final rect = tester.getRect(finder);
            expect(rect.left, greaterThanOrEqualTo(0), reason: '$id');
            expect(rect.right, lessThanOrEqualTo(width + 0.5), reason: '$id');
            if (id != 'multi-note') {
              expect(rect.height, greaterThanOrEqualTo(56), reason: '$id');
            }
          }
        });
      }
    }
  });

  group('filter screen look', () {
    testWidgets('the grey 120 dp block under the group rows is gone on the '
        'categories filter, kept on the other callers', (tester) async {
      await _pumpListing(tester);
      await _openFilter(tester);
      expect(_grey120, findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());

      await _pumpListing(tester, categoriesGroup: false);
      await _openFilter(tester);
      expect(_grey120, findsOneWidget);
    });

    for (final width in [411.0, 360.0]) {
      for (final scale in [1.0, 1.15]) {
        testWidgets(
          'price fields sit 16 dp below the bar at ${width.toInt()} dp, '
          'text x$scale',
          (tester) async {
            await _pumpListing(tester, width: width, scale: scale);
            await _openFilter(tester);
            await tester.tap(find.text(CatalogStrings.price));
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            final bar = tester.getRect(
              find
                  .ancestor(
                    of: find.byTooltip(CatalogStrings.close),
                    matching: find.byType(Material),
                  )
                  .first,
            );
            final field = tester.getRect(find.byType(TextField).first);
            expect(field.top - bar.bottom, greaterThanOrEqualTo(16));
            expect(field.top - bar.bottom, lessThan(24));
          },
        );
      }
    }
  });

  group('categories rail', () {
    Future<void> pumpRail(
      WidgetTester tester,
      double width,
      double scale,
    ) async {
      _view(tester, width, scale);
      final router = GoRouter(
        initialLocation: '/categories/browse?root=pets',
        routes: [
          GoRoute(
            path: '/categories/browse',
            builder: (_, state) => CategoriesScreen(
              initialSlug: state.uri.queryParameters['root'],
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: await _overrides(_Rig()),
          child: MaterialApp.router(
            theme: dooryTheme(),
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar')],
            localizationsDelegates: GlobalMaterialLocalizations.delegates,
            routerConfig: router,
            builder: (context, child) => Directionality(
              textDirection: TextDirection.rtl,
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final (width, scale) in [(411.0, 1.15), (360.0, 1.0), (360.0, 1.3)]) {
      testWidgets(
        '«$_petsName» shows whole at ${width.toInt()} dp, text x$scale',
        (tester) async {
          await pumpRail(tester, width, scale);
          expect(tester.takeException(), isNull);
          expect(CategoryRail.width, 124);
          final railRect = tester.getRect(find.byType(CategoryRail));
          expect(railRect.width, CategoryRail.width);
          // On the start (right) edge, widened toward the left.
          expect(railRect.right, moreOrLessEquals(width, epsilon: 0.5));

          final label = find.descendant(
            of: find.byType(CategoryRail),
            matching: find.text(_petsName),
          );
          expect(label, findsOneWidget);
          final paragraph = tester.renderObject<RenderParagraph>(label);
          expect(paragraph.didExceedMaxLines, isFalse, reason: 'label cut');
          final item = find.ancestor(
            of: label,
            matching: find.byType(CategoryRailItem),
          );
          expect(tester.getRect(item).right, lessThanOrEqualTo(width + 0.5));
          expect(
            tester.getRect(item).left,
            greaterThanOrEqualTo(railRect.left),
          );
          expect(tester.getRect(item).height, greaterThanOrEqualTo(52));

          // The grid keeps the rest of the width and nothing overflows.
          final grid = tester.getRect(find.byType(CategoryTileGrid));
          expect(grid.left, greaterThanOrEqualTo(0));
          expect(grid.right, lessThanOrEqualTo(railRect.left + 0.5));
          expect(
            grid.width,
            greaterThanOrEqualTo(width - CategoryRail.width - 0.5),
          );
        },
      );
    }
  });
}
