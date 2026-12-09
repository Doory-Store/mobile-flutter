import 'dart:async';
import 'dart:convert';

import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/network/api_transport.dart';
import 'package:doory_mobile/core/network/auth_token.dart';
import 'package:doory_mobile/data/account/account_scope.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/models/catalog_models.dart';
import 'package:doory_mobile/data/models/commerce_models.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/auth/session_controller.dart';
import 'package:doory_mobile/features/search/browsing_history.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_account_server.dart';

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

HistoryEntry _entry(int id, {DateTime? at, String? category}) => HistoryEntry(
  card: ProductCardModel(id: id, slug: 'p-$id', name: 'منتج $id'),
  categoryName: category,
  viewedAt: at ?? DateTime(2026, 11, 1),
);

String _list(List<HistoryEntry> items) =>
    jsonEncode([for (final e in items) e.toJson()]);

Future<(ProviderContainer, FakeAccountServer, SharedPreferences)> _setup({
  Map<String, Object> prefs = const {},
  FakeAccountServer? server,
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
    ],
  );
  addTearDown(container.dispose);
  container.listen(browsingHistoryProvider, (_, _) {});
  container.listen(accountNoticeProvider, (_, _) {});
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

List<int> _ids(ProviderContainer c) => [
  for (final entry in c.read(browsingHistoryProvider)) entry.id,
];

BrowsingHistory _history(ProviderContainer c) =>
    c.read(browsingHistoryProvider.notifier);

void main() {
  test('the view pair is not allow-listed (GET /products/{id} records)', () {
    expect(isAuthWritePath('POST', '/products/12/view'), isFalse);
    expect(isAuthWritePath('DELETE', '/products/12/view'), isFalse);
    expect(isAuthWritePath('PATCH', '/products/12/view'), isFalse);
    expect(isAuthWritePath('POST', '/products/abc/view'), isFalse);
    expect(isAuthWritePath('POST', '/products/12/view?x=1'), isFalse);
    expect(isAuthWritePath('POST', '/products/12/views'), isFalse);
    expect(isAuthWritePath('POST', '/products/12'), isFalse);
  });

  group('views', () {
    test('no view POST is sent, signed in or not', () async {
      final (container, server, _) = await _setup();
      await _history(container).record(_entry(4));
      await _settle();
      expect(server.log, isEmpty);

      await _signIn(container, server, 35);
      await _history(container).record(_entry(7));
      await _settle();
      expect(server.log.where((l) => l.contains('/view')), isEmpty);
      expect(server.log.where((l) => l.startsWith('POST')), isEmpty);
      // Shown first locally right away.
      expect(_ids(container), [7, 4]);
    });

    test('recording off adds nothing and sends nothing', () async {
      final (container, server, _) = await _setup();
      await _signIn(container, server, 35);
      await container.read(browsingHistoryEnabledProvider.notifier).set(false);
      await _history(container).record(_entry(8));
      await _settle();
      expect(_ids(container), isEmpty);
      expect(server.log.where((l) => l.startsWith('POST')), isEmpty);
    });
  });

  group('merge', () {
    test('server items first, deduplicated, newest first, max 8', () async {
      final server = FakeAccountServer()..views[35] = [3, 2, 1];
      final (container, _, _) = await _setup(
        server: server,
        prefs: {
          BrowsingHistory.accountKey(35): _list([
            _entry(5, at: DateTime(2026, 11, 3)),
            _entry(2, at: DateTime(2026, 11, 2), category: 'زيوت'),
          ]),
        },
      );
      await _signIn(container, server, 35);
      expect(_ids(container), [3, 2, 1, 5]);
      // The device copy of a server item keeps its extra fields.
      final two = container
          .read(browsingHistoryProvider)
          .firstWhere((e) => e.id == 2);
      expect(two.categoryName, 'زيوت');

      server.views[35] = [for (var i = 20; i >= 10; i--) i];
      await _history(container).refreshServer();
      expect(_ids(container), [20, 19, 18, 17, 16, 15, 14, 13, 5, 2]);
    });

    test('a page open shows the product first right away', () async {
      final server = FakeAccountServer()..views[35] = [3, 2];
      final (container, _, _) = await _setup(server: server);
      await _signIn(container, server, 35);
      await _history(container).record(_entry(2));
      expect(_ids(container), [2, 3]);
      // The server recorded it on GET /products/2.
      server.views[35]!.insert(0, 2);
      await _settle();
      await _history(container).refreshServer();
      expect(_ids(container), [2, 3]);
    });

    test('a failed server read keeps the device list', () async {
      final server = FakeAccountServer()
        ..views[35] = [3]
        ..failWith = (method, path, data) => path == '/home'
            ? const ApiException(ApiFailureKind.network, 'offline')
            : null;
      final (container, _, _) = await _setup(
        server: server,
        prefs: {
          BrowsingHistory.accountKey(35): _list([_entry(5)]),
        },
      );
      await _signIn(container, server, 35);
      expect(_ids(container), [5]);
      expect(container.read(accountNoticeProvider), isNull);
    });

    test('guests stay local only', () async {
      final server = FakeAccountServer()..views[35] = [3, 2];
      final (container, _, _) = await _setup(
        server: server,
        prefs: {
          BrowsingHistory.storageKey: _list([_entry(5)]),
        },
      );
      await _history(container).refreshServer();
      await _settle();
      expect(_ids(container), [5]);
      expect(server.log, isEmpty);
    });
  });

  group('account scope', () {
    test('guest list moves in at sign-in; nothing leaks after logout or to '
        'another account', () async {
      final server = FakeAccountServer()
        ..views[35] = [3]
        ..views[36] = [30];
      final (container, _, store) = await _setup(
        server: server,
        prefs: {
          BrowsingHistory.storageKey: _list([
            _entry(9, at: DateTime(2026, 11, 5)),
          ]),
          BrowsingHistory.accountKey(35): _list([
            _entry(5, at: DateTime(2026, 11, 4)),
          ]),
        },
      );
      await _signIn(container, server, 35);
      expect(_ids(container), [3, 9, 5]);
      expect(store.getString(BrowsingHistory.storageKey), isNull);
      await _history(container).record(_entry(6));
      // The server recorded it on GET /products/6.
      server.views[35]!.insert(0, 6);
      await _settle();

      await _signOut(container);
      expect(_ids(container), isEmpty);
      await _history(container).record(_entry(40));
      expect(_ids(container), [40]);

      await _signIn(container, server, 36);
      // The guest's view moves into B; nothing of A shows.
      expect(_ids(container), [30, 40]);
      expect(_ids(container).toSet().intersection({3, 5, 6, 9}), isEmpty);

      await _signOut(container);
      expect(_ids(container), isEmpty);
      await _signIn(container, server, 35);
      expect(_ids(container), [6, 3, 9, 5]);
    });

    test('a late server answer of A is dropped after logout', () async {
      final server = FakeAccountServer()..views[35] = [3];
      final (container, _, _) = await _setup(server: server);
      server.holds['GET /home'] = Completer<void>();
      await _signIn(container, server, 35);
      await _signOut(container);
      server.holds.remove('GET /home')!.complete();
      await _settle();
      expect(_ids(container), isEmpty);
    });
  });

  group('delete and clear', () {
    test('delete hides a server item for this account only', () async {
      final server = FakeAccountServer()
        ..views[35] = [3, 2]
        ..views[36] = [3];
      final (container, _, _) = await _setup(
        server: server,
        prefs: {
          BrowsingHistory.accountKey(35): _list([_entry(5)]),
        },
      );
      await _signIn(container, server, 35);
      expect(_ids(container), [3, 2, 5]);

      final three = container.read(browsingHistoryProvider).first;
      await _history(container).remove(3);
      await _history(container).remove(5);
      expect(_ids(container), [2]);
      await _history(container).refreshServer();
      expect(_ids(container), [2]);
      // No server delete call exists (BACKEND: MISSING).
      expect(server.log.where((l) => l.startsWith('DELETE')), isEmpty);

      await _history(container).restore(three, 0);
      expect(_ids(container), [3, 2]);
      await _history(container).remove(3);

      await _signOut(container);
      await _signIn(container, server, 36);
      expect(_ids(container), [3]);

      await _signOut(container);
      await _signIn(container, server, 35);
      expect(_ids(container), [2]);
      // Viewing it again brings it back.
      await _history(container).record(_entry(3));
      expect(_ids(container), [3, 2]);
    });

    test('clear empties the device list and hides the server items', () async {
      final server = FakeAccountServer()..views[35] = [3, 2];
      final (container, _, _) = await _setup(
        server: server,
        prefs: {
          BrowsingHistory.accountKey(35): _list([_entry(5)]),
        },
      );
      await _signIn(container, server, 35);
      await _history(container).clear();
      expect(_ids(container), isEmpty);
      await _history(container).refreshServer();
      expect(_ids(container), isEmpty);
      expect(server.views[35], [3, 2]);

      server.views[35] = [8, 3, 2];
      await _history(container).refreshServer();
      expect(_ids(container), [8]);
    });

    test('guest delete and clear stay local', () async {
      final (container, server, store) = await _setup(
        prefs: {
          BrowsingHistory.storageKey: _list([_entry(1), _entry(2)]),
        },
      );
      await _history(container).remove(1);
      expect(_ids(container), [2]);
      await _history(container).clear();
      expect(_ids(container), isEmpty);
      expect(store.getString(BrowsingHistory.storageKey), '[]');
      expect(server.log, isEmpty);
    });
  });
}
