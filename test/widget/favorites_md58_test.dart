import 'dart:convert';

import 'package:doory_mobile/app/app.dart';
import 'package:doory_mobile/app/router.dart';
import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/l10n/card_strings.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/widgets/rating_stars.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/models/commerce_models.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/auth/session_controller.dart';
import 'package:doory_mobile/features/favorites/favorite_row_card.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_transport.dart';

// MD-58 (reverts MD-48 G1): a Favorites row shows its rating only when
// `average_rating` is above 0 and `reviews_count` is above 0. Otherwise no
// stars, no «0», no count and no camera, and the price moves up to 4 dp under
// the name with no gap left.

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

class _SampleSignedIn extends SessionController {
  @override
  SessionState build() => SessionState(
    user: BuyerUser(id: 1, phone: '', name: 'تجربة'),
    status: AuthStatus.signedIn,
  );
}

FakeTransport _transport() => FakeTransport((path, query) async {
  if (path == '/home') return {'featured': [], 'latest': []};
  if (path == '/categories') return [];
  if (path == '/meta/status') return {'maintenance_active': false};
  throw const ApiException(ApiFailureKind.notFound, 'no');
});

Map<String, Object?> _fav(int id, double? rating, int reviews) => {
  'id': id,
  'slug': '$id-item',
  'name': 'منتج $id',
  'store_name': 'بقالية أبو سليم',
  'store_slug': 'abu-saleem',
  'available': true,
  'price_syp': 8000,
  'can_purchase': true,
  'average_rating': rating,
  'reviews_count': reviews,
  'favorited_price_syp': 8000,
  'favorited_at': '2026-11-28T10:00:00.000',
  'category_id': 12,
  'category_name': 'زيوت وسمون',
  'share_url': 'https://example.test/ar/p/$id-item',
};

Future<void> _pump(WidgetTester tester, double width, double scale) async {
  SharedPreferences.setMockInitialValues({
    FavoriteEntriesController.storageKey: jsonEncode([
      _fav(1, null, 7),
      _fav(2, 0, 5),
      _fav(3, 4.2, 0),
      _fav(4, 4.0, 270),
    ]),
  });
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = Size(width, 2400);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiTransportProvider.overrideWith((ref) => _transport()),
        appConfigProvider.overrideWithValue(_config),
        sessionProvider.overrideWith(_SampleSignedIn.new),
      ],
      child: const DooryApp(),
    ),
  );
  await tester.pumpAndSettle();
  ProviderScope.containerOf(tester.element(find.byType(DooryApp)))
      .read(routerProvider)
      .go('/favorites');
  await tester.pumpAndSettle();
}

Finder _row(int id) => find.byKey(ValueKey('fav-row-$id'));
Finder _inRow(int id, Finder finder) =>
    find.descendant(of: _row(id), matching: finder);

void main() {
  test('hasRating needs a rating above 0 and at least one review', () {
    expect(hasRating(null, 7), isFalse);
    expect(hasRating(0, 5), isFalse);
    expect(hasRating(4.2, 0), isFalse);
    expect(hasRating(4.0, 270), isTrue);
  });

  for (final (width, scale) in [(390.0, 1.0), (360.0, 1.15)]) {
    testWidgets('unrated rows show no rating and no gap at '
        '${width.toInt()} dp x$scale', (tester) async {
      await _pump(tester, width, scale);
      expect(tester.takeException(), isNull);
      for (final id in [1, 2, 3]) {
        await tester.ensureVisible(_row(id));
        await tester.pumpAndSettle();
        expect(_inRow(id, find.text('0')), findsNothing, reason: '$id');
        expect(_inRow(id, find.text('0.0')), findsNothing, reason: '$id');
        expect(_inRow(id, find.text('4.2')), findsNothing, reason: '$id');
        for (final icon in [Icons.star, Icons.star_half, Icons.star_border]) {
          expect(_inRow(id, find.byIcon(icon)), findsNothing, reason: '$id');
        }
        expect(
          _inRow(id, find.byKey(const ValueKey('fav-row-photo-reviews'))),
          findsNothing,
          reason: '$id',
        );
        expect(
          _inRow(id, find.textContaining('(')),
          findsNothing,
          reason: '$id review count',
        );
        // Name → 4 dp → price: the rating's 16 dp row and gap are gone.
        final title = tester.getRect(
          _inRow(id, find.byKey(const ValueKey('fav-row-title'))),
        );
        final price = tester.getRect(
          _inRow(id, find.byKey(const ValueKey('fav-row-price'))),
        );
        expect(
          price.top - title.bottom,
          moreOrLessEquals(4, epsilon: 2.5),
          reason: '$id',
        );
      }

      // The rated row keeps «4.0», four stars, the count and the camera.
      await tester.ensureVisible(_row(4));
      await tester.pumpAndSettle();
      expect(_inRow(4, find.text('4.0')), findsOneWidget);
      // MD-65: exact fill, four full stars and an empty fifth.
      expect(
        tester
            .widgetList<Align>(
              find.descendant(
                of: _inRow(4, find.byType(RatingStars)),
                matching: find.byType(Align),
              ),
            )
            .map((a) => a.widthFactor),
        [1, 1, 1, 1, 0],
      );
      expect(
        _inRow(4, find.text(CardStrings.reviewCount(270))),
        findsOneWidget,
      );
      expect(
        _inRow(4, find.byKey(const ValueKey('fav-row-photo-reviews'))),
        findsOneWidget,
      );

      // Balanced cards: rated and unrated rows are the same height, and the
      // add button sits at the same place in each.
      final h4 = tester.getSize(find.byType(FavoriteRowCard).last).height;
      for (final card in tester.widgetList<FavoriteRowCard>(
        find.byType(FavoriteRowCard),
      )) {
        final finder = find.byWidget(card);
        expect(
          tester.getSize(finder).height,
          moreOrLessEquals(h4, epsilon: 0.5),
          reason: '${card.entry.id}',
        );
        final add = find.descendant(
          of: finder,
          matching: find.byKey(const ValueKey('fav-row-add')),
        );
        expect(
          tester.getRect(add).bottom - tester.getRect(finder).top,
          moreOrLessEquals(
            tester
                    .getRect(
                      _inRow(4, find.byKey(const ValueKey('fav-row-add'))),
                    )
                    .bottom -
                tester.getRect(find.byType(FavoriteRowCard).last).top,
            epsilon: 0.5,
          ),
          reason: '${card.entry.id}',
        );
      }
      expect(tester.takeException(), isNull);
    });
  }
}
