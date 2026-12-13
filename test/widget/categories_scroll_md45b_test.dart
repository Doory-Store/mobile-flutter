import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/categories/categories_screen.dart';
import 'package:doory_mobile/features/categories/category_tile_grid.dart';
import 'package:doory_mobile/features/listing/listing_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_transport.dart';

// MD-45 part 2: long category pages must scroll down to the bottom and back to
// the top without freezing, and load-more must fire once per page.

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

const _perPage = 24;

Map<String, dynamic> _cat(int id, String name, int? parent) => {
  'id': id,
  'name': name,
  'slug': 'c$id',
  'parent_id': parent,
};

/// Root 3 «بقالة» with [children] subcategories, each with 3 grandchildren
/// (the live shape: depth 3).
List<Map<String, dynamic>> _deepTree(int children) => [
  _cat(3, 'بقالة', null),
  for (var i = 0; i < children; i++) ...[
    _cat(100 + i * 10, 'فرع $i', 3),
    for (var g = 1; g <= 3; g++)
      _cat(100 + i * 10 + g, 'فرعي $i-$g', 100 + i * 10),
  ],
];

/// Root 3 with [children] plain subcategories (no grandchildren).
List<Map<String, dynamic>> _flatTree(int children) => [
  _cat(3, 'بقالة', null),
  for (var i = 0; i < children; i++) _cat(100 + i, 'فرع $i', 3),
];

Map<String, dynamic> _product(int id) => {
  'id': id,
  'slug': '$id',
  'name': 'منتج $id',
  'price_syp': 15000,
  'available': true,
  'can_purchase': true,
  'store_name': 'متجر',
};

Future<SharedPreferences> _prefs() {
  SharedPreferences.setMockInitialValues({});
  return SharedPreferences.getInstance();
}

Widget _host(SharedPreferences prefs, FakeTransport transport, Widget home) {
  return ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      apiTransportProvider.overrideWith((ref) => transport),
      appConfigProvider.overrideWithValue(_config),
    ],
    child: MaterialApp(
      theme: dooryTheme(),
      locale: const Locale('ar'),
      home: Directionality(textDirection: TextDirection.rtl, child: home),
    ),
  );
}

/// [pages] pages of [_perPage] products; page numbers requested are recorded
/// in [requested]. When [failFrom] is set, pages from there on fail.
FakeTransport _listingTransport({
  required int pages,
  required List<int> requested,
  int? failFrom,
}) => FakeTransport((path, query) async {
  if (path == '/categories') return _flatTree(2);
  if (path == '/products') {
    final page = int.parse('${query?['page'] ?? 1}');
    requested.add(page);
    if (failFrom != null && page >= failFrom) {
      throw const ApiException(ApiFailureKind.network, 'offline');
    }
    return {
      'data': [for (var i = 0; i < _perPage; i++) _product(page * 1000 + i)],
      'meta': {
        'page': page,
        'per_page': _perPage,
        'total': pages * _perPage,
        'last_page': pages,
      },
    };
  }
  throw const ApiException(ApiFailureKind.notFound, 'no');
});

ScrollPosition _position(WidgetTester tester, Finder scrollable) =>
    tester.state<ScrollableState>(scrollable).position;

/// Drags up (towards the end) until the offset stops growing.
Future<void> _dragToBottom(WidgetTester tester, Finder scrollable) async {
  var previous = -1.0;
  for (var i = 0; i < 80; i++) {
    await tester.drag(scrollable, const Offset(0, -500));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pump(const Duration(milliseconds: 50));
    final now = _position(tester, scrollable).pixels;
    if (now == previous && i > 3) break;
    previous = now;
  }
  await tester.pumpAndSettle();
}

Future<void> _dragToTop(WidgetTester tester, Finder scrollable) async {
  for (var i = 0; i < 120; i++) {
    await tester.drag(scrollable, const Offset(0, 500));
    await tester.pump(const Duration(milliseconds: 50));
    if (_position(tester, scrollable).pixels <= 0) break;
  }
  await tester.pumpAndSettle();
}

void main() {
  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('listing: scroll to the last page and back to the top', (
    tester,
  ) async {
    phone(tester);
    final requested = <int>[];
    final prefs = await _prefs();
    await tester.pumpWidget(
      _host(
        prefs,
        _listingTransport(pages: 4, requested: requested),
        const ListingScreen(slug: 'c3'),
      ),
    );
    await tester.pumpAndSettle();
    final scrollable = find.descendant(
      of: find.byType(CustomScrollView),
      matching: find.byType(Scrollable),
    );

    await _dragToBottom(tester, scrollable);
    expect(requested.where((p) => p > 1).toList(), [2, 3, 4]);
    final bottom = _position(tester, scrollable).pixels;
    expect(bottom, greaterThan(1000));

    final before = requested.length;
    await _dragToTop(tester, scrollable);
    expect(_position(tester, scrollable).pixels, lessThan(1));
    expect(requested.length, before, reason: 'scrolling up fetched pages');
    expect(tester.takeException(), isNull);

    // Back down again: still no extra fetch after the last page.
    await _dragToBottom(tester, scrollable);
    expect(requested.length, before);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'listing: failed load-more is bounded and scrolling still works',
    (tester) async {
      phone(tester);
      final requested = <int>[];
      final prefs = await _prefs();
      await tester.pumpWidget(
        _host(
          prefs,
          _listingTransport(pages: 6, requested: requested, failFrom: 2),
          const ListingScreen(slug: 'c3'),
        ),
      );
      await tester.pumpAndSettle();
      final scrollable = find.descendant(
        of: find.byType(CustomScrollView),
        matching: find.byType(Scrollable),
      );

      await _dragToBottom(tester, scrollable);
      int tries() => requested.where((p) => p == 2).length;
      // One attempt at the end, not one per scroll notification.
      expect(tries(), 1, reason: 'page 2 retried endlessly');
      expect(requested.where((p) => p > 2), isEmpty);
      await _dragToTop(tester, scrollable);
      expect(_position(tester, scrollable).pixels, lessThan(1));
      expect(tries(), 1, reason: 'page 2 retried while scrolling back up');
      // Reaching the end again after leaving it asks once more.
      await _dragToBottom(tester, scrollable);
      expect(tries(), 2);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('categories: long flat subcategory grid scrolls down and up', (
    tester,
  ) async {
    phone(tester);
    final prefs = await _prefs();
    final transport = FakeTransport((path, query) async {
      if (path == '/categories') return _flatTree(60);
      throw const ApiException(ApiFailureKind.notFound, 'no');
    });
    await tester.pumpWidget(_host(prefs, transport, const CategoriesScreen()));
    await tester.pumpAndSettle();
    final grid = find
        .descendant(
          of: find.byType(CategoryTileGrid),
          matching: find.byType(Scrollable),
        )
        .first;
    await _dragToBottom(tester, grid);
    expect(_position(tester, grid).pixels, greaterThan(500));
    await _dragToTop(tester, grid);
    expect(_position(tester, grid).pixels, lessThan(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('categories: long depth-3 subcategory page scrolls down and up', (
    tester,
  ) async {
    phone(tester);
    final prefs = await _prefs();
    final transport = FakeTransport((path, query) async {
      if (path == '/categories') return _deepTree(14);
      throw const ApiException(ApiFailureKind.notFound, 'no');
    });
    await tester.pumpWidget(_host(prefs, transport, const CategoriesScreen()));
    await tester.pumpAndSettle();
    final grid = find
        .descendant(
          of: find.byType(CategoryTileGrid),
          matching: find.byType(Scrollable),
        )
        .first;
    await _dragToBottom(tester, grid);
    expect(_position(tester, grid).pixels, greaterThan(500));
    await _dragToTop(tester, grid);
    expect(_position(tester, grid).pixels, lessThan(1));
    expect(tester.takeException(), isNull);
  });
}
