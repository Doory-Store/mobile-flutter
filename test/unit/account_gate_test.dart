import 'dart:convert';

import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/network/auth_token.dart';
import 'package:doory_mobile/data/account/account_scope.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/models/catalog_models.dart';
import 'package:doory_mobile/data/models/commerce_models.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/account/local_preferences.dart';
import 'package:doory_mobile/features/auth/account_gate.dart';
import 'package:doory_mobile/features/auth/session_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_account_server.dart';

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

const _card = ProductCardModel(id: 7, slug: 'p-7', name: 'منتج 7');

Future<(ProviderContainer, FakeAccountServer, SharedPreferences)> _setup({
  Map<String, Object> prefs = const {},
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final store = await SharedPreferences.getInstance();
  final fake = FakeAccountServer();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(store),
      appConfigProvider.overrideWithValue(_config),
      tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
      apiTransportProvider.overrideWithValue(fake.reads),
      authTransportProvider.overrideWithValue(fake.writes),
    ],
  );
  addTearDown(container.dispose);
  container.listen(favoriteEntriesProvider, (_, _) {});
  container.listen(localIdSetProvider(followedStoresKey), (_, _) {});
  container.listen(localIdSetProvider(priceWatchesKey), (_, _) {});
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

void main() {
  group('guest writes', () {
    test('favorites and follows are refused and stay empty', () async {
      final (container, server, store) = await _setup();
      final added = await container
          .read(favoriteEntriesProvider.notifier)
          .toggle(_card);
      expect(added, isFalse);
      expect(container.read(favoriteEntriesProvider), isEmpty);
      expect(store.getString(FavoriteEntriesController.storageKey), isNull);

      final followed = await container
          .read(localIdSetProvider(followedStoresKey).notifier)
          .toggle('abu-saleem');
      expect(followed, isFalse);
      expect(container.read(localIdSetProvider(followedStoresKey)), isEmpty);
      expect(
        store.getStringList(LocalIdSet.storageKeyFor(followedStoresKey)),
        isNull,
      );
      expect(server.log, isEmpty);
    });

    test('price alerts stay on the device for guests', () async {
      final (container, _, store) = await _setup();
      final on = await container
          .read(localIdSetProvider(priceWatchesKey).notifier)
          .toggle('7');
      expect(on, isTrue);
      expect(store.getStringList(LocalIdSet.storageKeyFor(priceWatchesKey)), [
        '7',
      ]);
    });

    test(
      'an older device list is hidden from guests, merged at sign-in',
      () async {
        final (container, server, store) = await _setup(
          prefs: {
            FavoriteEntriesController.storageKey: jsonEncode([
              FavoriteEntry(card: _card).toJson(),
            ]),
            LocalIdSet.storageKeyFor(followedStoresKey): ['abu-saleem'],
          },
        );
        expect(container.read(favoriteEntriesProvider), isEmpty);
        expect(container.read(localIdSetProvider(followedStoresKey)), isEmpty);

        await _signIn(container, server, 35);
        expect(server.favorites[35], [7]);
        expect(server.follows[35], ['abu-saleem']);
        expect(
          [for (final e in container.read(favoriteEntriesProvider)) e.id],
          [7],
        );
        final rest = store.getString(FavoriteEntriesController.storageKey);
        expect(rest == null || rest == '[]', isTrue);
      },
    );
  });

  group('pending action', () {
    test('runs once after sign-in for that account', () async {
      final (container, server, _) = await _setup();
      final pending = container.read(pendingAccountActionProvider.notifier);
      pending.hold(const PendingFavorite(_card));
      await _signIn(container, server, 35);

      expect(await pending.runFor(35), isTrue);
      await _settle();
      expect(server.favorites[35], [7]);
      expect(container.read(pendingAccountActionProvider), isNull);
      // Once only.
      expect(await pending.runFor(35), isFalse);
    });

    test('an already saved product is not toggled off', () async {
      final (container, server, _) = await _setup();
      server.favorites[35] = [7];
      final pending = container.read(pendingAccountActionProvider.notifier);
      pending.hold(const PendingFavorite(_card));
      await _signIn(container, server, 35);
      await pending.runFor(35);
      await _settle();
      expect(server.favorites[35], [7]);
      expect(server.log, isNot(contains('DELETE /favorites/7')));
    });

    test('follow is done for the new account', () async {
      final (container, server, _) = await _setup();
      final pending = container.read(pendingAccountActionProvider.notifier);
      pending.hold(const PendingFollow('abu-saleem'));
      await _signIn(container, server, 36);
      expect(await pending.runFor(36), isTrue);
      await _settle();
      expect(server.follows[36], ['abu-saleem']);
      expect(server.follows[35], isNull);
    });

    test('skipped when another account is signed in', () async {
      final (container, server, _) = await _setup();
      final pending = container.read(pendingAccountActionProvider.notifier);
      pending.hold(const PendingFavorite(_card));
      await _signIn(container, server, 36);
      expect(await pending.runFor(35), isFalse);
      await _settle();
      expect(server.favorites[36], isNull);
      expect(container.read(pendingAccountActionProvider), isNull);
    });

    test('dropped or empty runs nothing', () async {
      final (container, server, _) = await _setup();
      final pending = container.read(pendingAccountActionProvider.notifier);
      pending.hold(const PendingFavorite(_card));
      pending.drop();
      await _signIn(container, server, 35);
      expect(await pending.runFor(35), isFalse);
      expect(await pending.runFor(null), isFalse);
      expect(container.read(accountUserIdProvider), 35);
      expect(server.favorites[35], isNull);
    });
  });
}
