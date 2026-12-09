import 'dart:async';
import 'dart:convert';

import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/network/auth_token.dart';
import 'package:doory_mobile/data/account/account_cart_repository.dart';
import 'package:doory_mobile/data/account/account_lists.dart';
import 'package:doory_mobile/data/account/account_scope.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/models/catalog_models.dart';
import 'package:doory_mobile/data/models/commerce_models.dart';
import 'package:doory_mobile/data/repositories/commerce/commerce_contracts.dart';
import 'package:doory_mobile/data/repositories/commerce/commerce_providers.dart';
import 'package:doory_mobile/data/repositories/commerce/live_repositories.dart';
import 'package:doory_mobile/data/repositories/commerce/mock_repositories.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/account/account_providers.dart';
import 'package:doory_mobile/features/account/local_preferences.dart';
import 'package:doory_mobile/features/auth/session_controller.dart';
import 'package:doory_mobile/features/cart/cart_controller.dart';
import 'package:doory_mobile/features/search/recent_searches.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_account_server.dart';

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

ProductCardModel _card(int id) =>
    ProductCardModel(id: id, slug: 'p-$id', name: 'منتج $id', priceSyp: 500);

String _guestFavorites(List<int> ids) => jsonEncode([
  for (final id in ids)
    FavoriteEntry(
      card: _card(id),
      favoritedPriceSyp: 500,
      favoritedAt: DateTime(2026, 11, 1),
    ).toJson(),
]);

Future<(ProviderContainer, FakeAccountServer, SharedPreferences)> _setup({
  Map<String, Object> prefs = const {},
  FakeAccountServer? server,
  Map<int, int> options = const {},
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final store = await SharedPreferences.getInstance();
  final fake = server ?? FakeAccountServer();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(store),
      appConfigProvider.overrideWithValue(_config),
      tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
      apiTransportProvider.overrideWithValue(fake.reads),
      authTransportProvider.overrideWithValue(fake.writes),
      // GET /products/{id} → option id, without a catalog fake.
      cartOptionResolverProvider.overrideWithValue(
        (id, label) async => options[id],
      ),
    ],
  );
  addTearDown(container.dispose);
  // Keep the account controllers alive like the app's screens do.
  container.listen(favoriteEntriesProvider, (_, _) {});
  container.listen(accountListsProvider, (_, _) {});
  container.listen(localIdSetProvider(priceWatchesKey), (_, _) {});
  container.listen(localIdSetProvider(stockWatchesKey), (_, _) {});
  container.listen(localIdSetProvider(followedStoresKey), (_, _) {});
  await _settle();
  return (container, fake, store);
}

Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

Future<void> _signIn(
  ProviderContainer container,
  FakeAccountServer server,
  int id,
) async {
  server.user = id;
  await container
      .read(sessionProvider.notifier)
      .signIn(
        BuyerSession(
          token: '$id|secret',
          user: BuyerUser(id: id, phone: '', name: 'مستخدم $id'),
        ),
      );
  await _settle();
}

Future<void> _signOut(ProviderContainer container) async {
  await container.read(sessionProvider.notifier).signOut();
  await _settle();
}

List<int> _favoriteIds(ProviderContainer c) => [
  for (final entry in c.read(favoriteEntriesProvider)) entry.id,
];

void main() {
  group('scope', () {
    test('guest and sample sessions have no account scope', () async {
      final (container, server, _) = await _setup();
      expect(container.read(accountUserIdProvider), isNull);
      // MD-22: a guest with an API has the public server cart (no call
      // until it has a line).
      expect(
        container.read(cartRepositoryProvider),
        isA<AccountCartRepository>().having((r) => r.userId, 'userId', null),
      );
      expect(
        container.read(notificationRepositoryProvider),
        isA<MockNotificationRepository>(),
      );
      expect(server.log, isEmpty);

      await _signIn(container, server, 35);
      expect(container.read(accountUserIdProvider), 35);
      expect(
        container.read(cartRepositoryProvider),
        isA<AccountCartRepository>(),
      );
      expect(
        container.read(notificationRepositoryProvider),
        isA<LiveNotificationRepository>(),
      );
    });
  });

  group('favorites', () {
    test(
      'login merges guest favorites without duplicates, keeps failures',
      () async {
        final server = FakeAccountServer()..favorites[35] = [2];
        server.failWith = (method, path, data) {
          if (method == 'POST' &&
              path == '/favorites' &&
              (data as Map)['product_id'] == 3) {
            return const ApiException(ApiFailureKind.network, 'offline');
          }
          if (method == 'POST' &&
              path == '/favorites' &&
              (data as Map)['product_id'] == 4) {
            return const ApiException(ApiFailureKind.validation, 'gone');
          }
          return null;
        };
        final (container, _, prefs) = await _setup(
          server: server,
          prefs: {
            FavoriteEntriesController.storageKey: _guestFavorites([1, 2, 3, 4]),
          },
        );
        // Device lists of older builds are hidden from guests (MD-14).
        expect(_favoriteIds(container), isEmpty);

        await _signIn(container, server, 35);
        // Server list: 2 was already there, 1 merged; 3 failed, 4 refused.
        expect(server.favorites[35]!.toSet(), {1, 2});
        expect(server.favorites[35]!.length, 2);
        expect(_favoriteIds(container).toSet(), {1, 2});
        // The guest store keeps only the retryable failure.
        final guest = FavoriteEntriesController.readGuest(prefs);
        expect([for (final e in guest) e.id], [3]);
        // Heart-time metadata moved to the account's own key.
        final merged = container
            .read(favoriteEntriesProvider)
            .firstWhere((e) => e.id == 1);
        expect(merged.favoritedPriceSyp, 500);

        // A second sign-in retries only the leftover and adds no duplicate.
        server.failWith = null;
        await _signOut(container);
        expect(_favoriteIds(container), isEmpty);
        expect(
          [for (final e in FavoriteEntriesController.readGuest(prefs)) e.id],
          [3],
        );
        server.log.clear();
        await _signIn(container, server, 35);
        expect(
          server.log.where((l) => l == 'POST /favorites').length,
          1,
          reason: 'only the leftover is sent again',
        );
        expect(server.favorites[35]!.toSet(), {1, 2, 3});
        expect(FavoriteEntriesController.readGuest(prefs), isEmpty);
      },
    );

    test('logout clears the account list; guests cannot save', () async {
      final server = FakeAccountServer()..favorites[35] = [7, 8];
      final (container, _, prefs) = await _setup(server: server);
      await _signIn(container, server, 35);
      expect(_favoriteIds(container), [7, 8]);
      await _signOut(container);
      expect(container.read(accountUserIdProvider), isNull);
      expect(_favoriteIds(container), isEmpty);
      // Server data never lands in the guest store.
      expect(FavoriteEntriesController.readGuest(prefs), isEmpty);
      // Guest hearts open login (MD-14): the controller writes nothing.
      final added = await container
          .read(favoriteEntriesProvider.notifier)
          .toggle(_card(9));
      expect(added, isFalse);
      expect(_favoriteIds(container), isEmpty);
      expect(FavoriteEntriesController.readGuest(prefs), isEmpty);
      expect(server.favorites[35], [7, 8]);
    });

    test('switching accounts never shows the previous account', () async {
      final server = FakeAccountServer()
        ..favorites[35] = [10]
        ..favorites[36] = [20];
      final (container, _, _) = await _setup(server: server);
      // A's list is slow; B signs in before it arrives.
      final slow = Completer<void>();
      server.holds['GET /favorites'] = slow;
      await _signIn(container, server, 35);
      expect(_favoriteIds(container), isEmpty);
      await _signOut(container);
      server.holds.clear();
      await _signIn(container, server, 36);
      expect(_favoriteIds(container), [20]);
      slow.complete();
      await _settle();
      expect(_favoriteIds(container), [20]);
      expect(
        container.read(favoriteEntriesProvider).any((e) => e.id == 10),
        isFalse,
      );
    });

    test('hearts are optimistic and roll back on 422', () async {
      final server = FakeAccountServer()..favorites[35] = [];
      final (container, _, _) = await _setup(server: server);
      await _signIn(container, server, 35);
      final completer = Completer<void>();
      server.holds['POST /favorites'] = completer;
      server.failWith = (method, path, _) => method == 'POST'
          ? const ApiException(
              ApiFailureKind.validation,
              'المنتج غير متاح',
              statusCode: 422,
            )
          : null;
      final notifier = container.read(favoriteEntriesProvider.notifier);
      final pending = notifier.toggle(_card(5));
      await Future<void>.delayed(Duration.zero);
      expect(_favoriteIds(container), [5], reason: 'shown at once');
      completer.complete();
      await pending;
      await _settle();
      expect(_favoriteIds(container), isEmpty, reason: 'rolled back');
      expect(container.read(accountNoticeProvider)?.message, 'المنتج غير متاح');

      // 429 asks to wait; removal rolls back too.
      server.failWith = null;
      server.holds.clear();
      await notifier.toggle(_card(6));
      expect(server.favorites[35], [6]);
      server.failWith = (method, path, _) => method == 'DELETE'
          ? const ApiException(
              ApiFailureKind.rateLimited,
              'slow down',
              retryAfter: Duration(seconds: 30),
            )
          : null;
      await notifier.remove(6);
      await _settle();
      expect(_favoriteIds(container), [6]);
      expect(container.read(accountNoticeProvider)?.message, contains('30'));
    });
  });

  group('watches and follows', () {
    test('login merges guest watches as a union and follows by slug', () async {
      final server = FakeAccountServer()
        ..watches[35] = {7: (true, false)}
        ..follows[35] = ['shop-b'];
      final (container, _, prefs) = await _setup(
        server: server,
        prefs: {
          LocalIdSet.storageKeyFor(priceWatchesKey): ['9'],
          LocalIdSet.storageKeyFor(stockWatchesKey): ['7'],
          LocalIdSet.storageKeyFor(followedStoresKey): ['shop-a', '42'],
        },
      );
      expect(container.read(localIdSetProvider(stockWatchesKey)), {'7'});

      await _signIn(container, server, 35);
      expect(server.watches[35], {7: (true, true), 9: (true, false)});
      expect(container.read(localIdSetProvider(priceWatchesKey)), {'7', '9'});
      expect(container.read(localIdSetProvider(stockWatchesKey)), {'7'});
      expect(server.follows[35], ['shop-b', 'shop-a']);
      expect(container.read(localIdSetProvider(followedStoresKey)), {
        'shop-b',
        'shop-a',
      });
      // Merged ids left the guest store; the id-only store stays.
      expect(
        prefs.getStringList(LocalIdSet.storageKeyFor(priceWatchesKey)),
        isEmpty,
      );
      expect(prefs.getStringList(LocalIdSet.storageKeyFor(followedStoresKey)), [
        '42',
      ]);

      // One flag off = DELETE + POST of the other flag.
      server.log.clear();
      await container
          .read(localIdSetProvider(priceWatchesKey).notifier)
          .toggle('7');
      expect(server.log, [
        'DELETE /product-watches/7',
        'POST /product-watches',
      ]);
      expect(server.watches[35]![7], (false, true));
      expect(container.read(localIdSetProvider(priceWatchesKey)), {'9'});

      // Both off in a quick row: serialized, the watch ends deleted.
      final stock = container
          .read(localIdSetProvider(stockWatchesKey).notifier)
          .toggle('7');
      final price9 = container
          .read(localIdSetProvider(priceWatchesKey).notifier)
          .toggle('9');
      await Future.wait([stock, price9]);
      expect(server.watches[35], isEmpty);

      // Logout: account sets gone, guest store as left.
      await _signOut(container);
      expect(container.read(localIdSetProvider(priceWatchesKey)), isEmpty);
      // Guests see no followed stores (MD-14); the id-only key stays stored.
      expect(container.read(localIdSetProvider(followedStoresKey)), isEmpty);
      expect(prefs.getStringList(LocalIdSet.storageKeyFor(followedStoresKey)), [
        '42',
      ]);
    });

    test('a failed unfollow rolls back and reports', () async {
      final server = FakeAccountServer()..follows[35] = ['shop-b'];
      final (container, _, _) = await _setup(server: server);
      await _signIn(container, server, 35);
      server.failWith = (method, path, _) => method == 'DELETE'
          ? const ApiException(ApiFailureKind.server, 'boom', statusCode: 500)
          : null;
      final now = await container
          .read(localIdSetProvider(followedStoresKey).notifier)
          .toggle('shop-b');
      await _settle();
      expect(now, isTrue, reason: 'still followed after the rollback');
      expect(container.read(localIdSetProvider(followedStoresKey)), {'shop-b'});
      expect(container.read(accountNoticeProvider), isNotNull);
    });

    test(
      'followed-store products come from the account when signed in',
      () async {
        final server = FakeAccountServer()..follows[35] = ['shop-b'];
        final (container, _, _) = await _setup(server: server);
        container.listen(followedStoreProductsProvider, (_, _) {});
        expect(
          await container.read(followedStoreProductsProvider.future),
          isNull,
        );
        await _signIn(container, server, 35);
        final items = await container.read(
          followedStoreProductsProvider.future,
        );
        expect([for (final c in items!) c.id], [900]);
        expect(server.log, contains('GET /followed-stores/products'));
      },
    );
  });

  group('notifications', () {
    test('list, optimistic mark read, unread count, read all', () async {
      final server = FakeAccountServer()
        ..notifications[35] = [
          {'id': 1, 'event_key': 'order', 'title': 'أ', 'body': 'ب'},
          {'id': 2, 'event_key': 'order', 'title': 'ج', 'body': 'د'},
          {
            'id': 3,
            'event_key': 'order',
            'title': 'ه',
            'body': 'و',
            'read_at': '2026-11-28T10:00:00Z',
          },
        ];
      final (container, _, _) = await _setup(server: server);
      await _signIn(container, server, 35);
      container.listen(unreadNotificationsProvider, (_, _) {});
      final items = await container.read(notificationsProvider.future);
      expect(items.length, 3);
      expect(container.read(unreadNotificationsProvider), 2);

      await container.read(notificationsProvider.notifier).markRead(1);
      expect(server.log, contains('POST /notifications/1/read'));
      expect(container.read(unreadNotificationsProvider), 1);

      server.failWith = (method, path, _) => path == '/notifications/2/read'
          ? const ApiException(ApiFailureKind.network, 'offline')
          : null;
      await container.read(notificationsProvider.notifier).markRead(2);
      await _settle();
      expect(
        container.read(unreadNotificationsProvider),
        1,
        reason: 'rollback',
      );

      server.failWith = null;
      await container.read(notificationsProvider.notifier).markAllRead();
      expect(container.read(unreadNotificationsProvider), 0);

      await _signOut(container);
      final guest = await container.read(notificationsProvider.future);
      expect(guest.any((n) => n.title == 'أ'), isFalse);
    });
  });

  group('cart', () {
    String guestCart(List<Map<String, Object?>> lines) =>
        jsonEncode({'lines': lines, 'coupons': []});

    Map<String, Object?> line(int id, int? option) => CartLine(
      id: id,
      productId: id,
      productName: 'منتج $id',
      quantity: 2,
      storeId: 1,
      storeName: 'متجر',
      productOptionId: option,
      photoUrl: 'https://img.test/$id.png',
      priceSyp: 1000,
    ).toJson();

    test(
      'login moves guest lines; option-less lines stay in the same cart',
      () async {
        final server = FakeAccountServer();
        final (container, _, prefs) = await _setup(
          server: server,
          options: {6: 61},
          prefs: {
            MockCartRepository.storageKey: guestCart([
              line(1, 11),
              line(2, null),
            ]),
          },
        );
        container.listen(cartProvider, (_, _) {});
        await _settle();
        expect(container.read(cartProvider).snapshot.lines.length, 2);

        await _signIn(container, server, 35);
        var cart = container.read(cartProvider);
        expect(cart.sample, isFalse);
        // One cart: the server line and the option-less line kept on the
        // device for this account (negative id).
        expect([for (final l in cart.snapshot.lines) l.productId], [1, 2]);
        expect(cart.snapshot.lines.last.id, isNegative);
        expect(cart.summary.itemCount, 4);
        expect(container.read(cartCountProvider), 4);
        expect(cart.snapshot.lines.first.photoUrl, 'https://img.test/1.png');
        expect(server.log, contains('POST /carts'));
        expect(server.log.where((l) => l.endsWith('/attach')).length, 1);
        final owned = server.cartOwner.entries.where((e) => e.value == 35);
        expect(owned.length, 1);
        expect(
          prefs.getString(AccountCartRepository.idKey(35)),
          owned.single.key,
        );
        // Everything left the guest cart (decision 1: the merge moves).
        expect((await MockCartRepository(prefs).load()).lines, isEmpty);

        // Adding with an option goes to the server cart.
        expect(
          await container
              .read(cartProvider.notifier)
              .add(CartLineDraft(product: _card(3), quantity: 1, optionId: 31)),
          isNull,
        );
        // No option, but the product has a single option: resolved and sent.
        server.log.clear();
        expect(
          await container
              .read(cartProvider.notifier)
              .add(CartLineDraft(product: _card(6), quantity: 1)),
          isNull,
        );
        expect(server.log, contains('POST /carts/${owned.single.key}/lines'));
        // No option and none to resolve: succeeds, kept locally, no write.
        server.log.clear();
        expect(
          await container
              .read(cartProvider.notifier)
              .add(CartLineDraft(product: _card(4), quantity: 1)),
          isNull,
        );
        expect(server.log.where((l) => !l.startsWith('GET')), isEmpty);
        cart = container.read(cartProvider);
        expect([for (final l in cart.snapshot.lines) l.productId]..sort(), [
          1,
          2,
          3,
          4,
          6,
        ]);
        expect(cart.summary.itemCount, 7);

        // Quantity and removal of a local line stay local.
        final localLine = cart.snapshot.lines.firstWhere(
          (l) => l.productId == 4,
        );
        await container
            .read(cartProvider.notifier)
            .setQuantity(localLine.id, 3);
        expect(container.read(cartProvider).summary.itemCount, 9);
        await container.read(cartProvider.notifier).remove(localLine.id);
        expect(container.read(cartProvider).summary.itemCount, 6);

        // Logout: the guest cart is empty, nothing of the account shows.
        await _signOut(container);
        await _settle();
        final after = container.read(cartProvider);
        // MD-22: the guest cart is the (empty) public server cart.
        expect(after.sample, isFalse);
        expect(after.snapshot.lines, isEmpty);

        // Sign-in again: the same cart, local line included, nothing resent.
        server.log.clear();
        await _signIn(container, server, 35);
        expect(
          [
            for (final l in container.read(cartProvider).snapshot.lines)
              l.productId,
          ]..sort(),
          [1, 2, 3, 6],
        );
        expect(server.log.where((l) => l.endsWith('/lines')), isEmpty);
      },
    );

    test('a second account never sees the first cart', () async {
      final server = FakeAccountServer();
      final (container, _, _) = await _setup(server: server);
      container.listen(cartProvider, (_, _) {});
      await _signIn(container, server, 35);
      await container
          .read(cartProvider.notifier)
          .add(CartLineDraft(product: _card(5), quantity: 1, optionId: 51));
      expect(container.read(cartProvider).snapshot.lines.length, 1);
      await _signOut(container);
      await _signIn(container, server, 36);
      expect(container.read(cartProvider).snapshot.lines, isEmpty);
    });

    test('a lost cart id is replaced (expired or converted)', () async {
      final server = FakeAccountServer();
      final (container, _, prefs) = await _setup(
        server: server,
        prefs: {AccountCartRepository.idKey(35): FakeAccountServerIds.gone},
      );
      container.listen(cartProvider, (_, _) {});
      await _signIn(container, server, 35);
      expect(container.read(cartProvider).loading, isFalse);
      expect(
        prefs.getString(AccountCartRepository.idKey(35)),
        isNot(FakeAccountServerIds.gone),
      );
    });

    test('a guest cart is a public server cart (MD-22)', () async {
      final server = FakeAccountServer();
      final (container, _, prefs) = await _setup(
        server: server,
        options: {9: 91},
      );
      container.listen(cartProvider, (_, _) {});
      // No option and none to resolve: kept on the device, nothing sent.
      final failure = await container
          .read(cartProvider.notifier)
          .add(CartLineDraft(product: _card(8), quantity: 2));
      expect(failure, isNull);
      var cart = container.read(cartProvider);
      expect(cart.summary.itemCount, 2);
      expect(cart.sample, isFalse);
      expect(server.log, isEmpty);
      // With an option: a public cart is created and the line goes there.
      expect(
        await container
            .read(cartProvider.notifier)
            .add(CartLineDraft(product: _card(9), quantity: 1)),
        isNull,
      );
      final id = prefs.getString(AccountCartRepository.guestIdKey);
      expect(id, isNotNull);
      expect(server.log, containsAll(['POST /carts', 'POST /carts/$id/lines']));
      expect(server.cartOwner[id], isNull);
      cart = container.read(cartProvider);
      expect(cart.summary.itemCount, 3);
      expect(cart.publicId, id);
      expect(
        container.read(checkoutRepositoryProvider),
        isA<LiveCheckoutRepository>(),
      );

      // Signing in attaches the guest cart and forgets the guest id.
      await _signIn(container, server, 35);
      cart = container.read(cartProvider);
      expect(server.log.where((l) => l == 'POST /carts/$id/attach').length, 1);
      expect(prefs.getString(AccountCartRepository.guestIdKey), isNull);
      expect(cart.summary.itemCount, 3);
      expect(server.cartOwner[cart.publicId], 35);
    });
  });

  group('isolation', () {
    test('account A leaves nothing for a guest or for account B', () async {
      final server = FakeAccountServer()
        ..favorites[35] = [10]
        ..watches[35] = {11: (true, true)}
        ..follows[35] = ['a-shop']
        ..recent[35] = ['سر أ', 'بحث أ']
        ..notifications[35] = [
          {'id': 1, 'event_key': 'order', 'title': 'إشعار أ', 'body': 'x'},
        ];
      final (container, _, prefs) = await _setup(server: server);
      container.listen(cartProvider, (_, _) {});
      container.listen(recentSearchesProvider, (_, _) {});
      container.listen(notificationsProvider, (_, _) {});
      container.listen(followedStoreProductsProvider, (_, _) {});

      // A signs in and makes per-account device extras.
      await _signIn(container, server, 35);
      await container.read(favoriteEntriesProvider.notifier).toggle(_card(14));
      await container.read(recentSearchesProvider.notifier).remove('سر أ');
      await container
          .read(cartProvider.notifier)
          .add(CartLineDraft(product: _card(12), quantity: 1)); // local line
      await container
          .read(cartProvider.notifier)
          .add(CartLineDraft(product: _card(13), quantity: 1, optionId: 131));
      await container.read(notificationsProvider.future);
      await _settle();
      expect(_favoriteIds(container).toSet(), {10, 14});
      expect(container.read(cartProvider).snapshot.lines.length, 2);
      expect(container.read(recentSearchesProvider), ['بحث أ']);
      // The extras exist on the device, under A's keys only.
      expect(prefs.getString(FavoriteEntriesController.metaKey(35)), isNotNull);
      expect(prefs.getString(AccountCartRepository.localKey(35)), isNotNull);
      expect(prefs.getStringList(RecentSearches.hiddenKey(35)), ['سر أ']);

      void expectNothingOfA(String who) {
        expect(
          _favoriteIds(container).toSet().intersection({10, 14}),
          isEmpty,
          reason: '$who favorites',
        );
        expect(
          container.read(localIdSetProvider(priceWatchesKey)),
          isNot(contains('11')),
          reason: '$who watches',
        );
        expect(
          container.read(localIdSetProvider(followedStoresKey)),
          isNot(contains('a-shop')),
          reason: '$who follows',
        );
        final lines = container.read(cartProvider).snapshot.lines;
        expect(
          lines.where((l) => l.productId == 12 || l.productId == 13),
          isEmpty,
          reason: '$who cart',
        );
        expect(
          container.read(recentSearchesProvider),
          isNot(contains('بحث أ')),
          reason: '$who recent',
        );
        final notes = container.read(notificationsProvider).valueOrNull ?? [];
        expect(
          notes.any((n) => n.title == 'إشعار أ'),
          isFalse,
          reason: '$who notifications',
        );
        expect(container.read(accountNoticeProvider), isNull);
      }

      await _signOut(container);
      await container.read(notificationsProvider.future);
      await _settle();
      expectNothingOfA('guest');
      expect(container.read(cartProvider).snapshot.lines, isEmpty);
      expect(
        await container.read(followedStoreProductsProvider.future),
        isNull,
      );

      await _signIn(container, server, 36);
      await container.read(notificationsProvider.future);
      await _settle();
      expectNothingOfA('B');
      expect(_favoriteIds(container), isEmpty);
      expect(container.read(cartProvider).snapshot.lines, isEmpty);
      final bCart = prefs.getString(AccountCartRepository.idKey(36));
      expect(bCart, isNot(prefs.getString(AccountCartRepository.idKey(35))));
      // A's extras are still on the device for A's next sign-in.
      expect(prefs.getString(AccountCartRepository.localKey(35)), isNotNull);
      expect(prefs.getString(AccountCartRepository.localKey(36)), isNull);

      // And A gets them back.
      await _signOut(container);
      await _signIn(container, server, 35);
      expect(container.read(cartProvider).snapshot.lines.length, 2);
      expect(container.read(recentSearchesProvider), ['بحث أ']);
    });
  });

  group('search', () {
    test('signed-in recent searches come from /search/suggest', () async {
      final server = FakeAccountServer()..recent[35] = ['قهوة', 'خبز'];
      final (container, _, prefs) = await _setup(
        server: server,
        prefs: {
          RecentSearches.storageKey: ['محلي'],
        },
      );
      container.listen(recentSearchesProvider, (_, _) {});
      expect(container.read(recentSearchesProvider), ['محلي']);
      await _signIn(container, server, 35);
      expect(container.read(recentSearchesProvider), ['قهوة', 'خبز']);
      await container.read(recentSearchesProvider.notifier).remove('قهوة');
      expect(container.read(recentSearchesProvider), ['خبز']);
      // Hidden per account on the device; the guest list is untouched.
      expect(prefs.getStringList(RecentSearches.hiddenKey(35)), ['قهوة']);
      expect(prefs.getStringList(RecentSearches.storageKey), ['محلي']);

      container.listen(searchSuggestProvider('زيت'), (_, _) {});
      final suggest = await container.read(searchSuggestProvider('زيت').future);
      expect(suggest?.products, ['زيت زيت']);

      await _signOut(container);
      expect(container.read(recentSearchesProvider), ['محلي']);
    });
  });
}

/// A cart id the fake server does not know.
abstract final class FakeAccountServerIds {
  static const gone = '00000000-0000-4000-8000-999999999999';
}
