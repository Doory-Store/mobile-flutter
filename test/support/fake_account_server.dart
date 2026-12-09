import 'dart:async';

import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/network/api_transport.dart';

import 'fake_auth.dart';
import 'fake_transport.dart';

Map<String, dynamic> card(int id) => {
  'id': id,
  'slug': 'p-$id',
  'name': 'منتج $id',
  'price_syp': 1000 * id,
};

/// An in-memory account backend for one or more buyers, keyed by the token
/// the test signs in with. Mirrors the documented server rules: POST
/// /favorites and /stores/{slug}/follow are idempotent, POST
/// /product-watches keeps an existing watch unchanged, carts are found by
/// public_id and attach merges into the buyer's open cart.
class FakeAccountServer {
  FakeAccountServer();

  /// The buyer whose data the next calls touch (the token in a real app).
  int user = 35;

  final Map<int, List<int>> favorites = {};
  final Map<int, Map<int, (bool, bool)>> watches = {};
  final Map<int, List<String>> follows = {};
  final Map<int, List<Map<String, dynamic>>> notifications = {};
  final Map<int, List<String>> recent = {};

  /// Product views per buyer, newest first (`buyer_product_views`).
  final Map<int, List<int>> views = {};

  /// Carts: public_id → lines (option id → quantity), owner (null = guest).
  final Map<String, Map<int, int>> carts = {};
  final Map<String, int?> cartOwner = {};
  int _cartSeq = 0;

  /// Per-call failure: return an error to throw for `METHOD path`.
  Object? Function(String method, String path, Object? data)? failWith;

  /// Calls that wait until the test completes them (`GET /favorites`).
  final Map<String, Completer<void>> holds = {};

  final List<String> log = [];

  static String _uuid(int n) =>
      '00000000-0000-4000-8000-${n.toString().padLeft(12, '0')}';

  Future<void> _maybeHold(String key) async {
    final hold = holds[key];
    if (hold != null) await hold.future;
  }

  Map<String, dynamic> _page(List<Map<String, dynamic>> rows) => {
    'data': rows,
    'meta': {'page': 1, 'per_page': 50, 'total': rows.length, 'last_page': 1},
  };

  Map<String, dynamic> _cartJson(String id) {
    final lines = carts[id]!;
    return {
      'public_id': id,
      'coupon_codes': <String>[],
      'discount_total_syp': 0,
      'delivery_fee_per_store_syp': 5000,
      'store_groups': [
        {
          'store_id': 1,
          'store_name': 'متجر',
          'lines': [
            for (final e in lines.entries)
              {
                'id': e.key,
                'product_option_id': e.key,
                'product_id': e.key ~/ 10,
                'product_name': 'منتج ${e.key ~/ 10}',
                'quantity': e.value,
                'store_id': 1,
                'store_name': 'متجر',
                'price_syp': 1000,
              },
          ],
        },
      ],
    };
  }

  late final FakeTransport reads = FakeTransport((path, query) async {
    final owner = user;
    log.add('GET $path');
    await _maybeHold('GET $path');
    final fail = failWith?.call('GET', path, query);
    if (fail != null) throw fail;
    switch (path) {
      case '/favorites':
        return _page([for (final id in favorites[owner] ?? <int>[]) card(id)]);
      case '/product-watches':
        return _page([
          for (final e in (watches[owner] ?? {}).entries)
            {
              ...card(e.key),
              'watch_price_drop': e.value.$1,
              'watch_back_in_stock': e.value.$2,
            },
        ]);
      case '/followed-stores':
        return _page([
          for (final slug in follows[owner] ?? <String>[])
            {'id': slug.hashCode, 'slug': slug, 'name': slug},
        ]);
      case '/followed-stores/products':
        return _page([card(900)]);
      case '/notifications':
        return _page(notifications[owner] ?? []);
      case '/home':
        final seen = <int>{};
        return {
          'featured': <Object>[],
          'latest': <Object>[],
          'recommendations': {
            'recently_viewed': [
              for (final id in views[owner] ?? <int>[])
                if (seen.add(id) && seen.length <= 8) card(id),
            ],
          },
        };
      case '/search/suggest':
        return {
          'products': query?['q'] == null
              ? []
              : [
                  {'id': 1, 'name_ar': 'زيت ${query!['q']}'},
                ],
          'categories': [],
          'stores': [],
          'recent': recent[owner] ?? <String>[],
        };
    }
    if (path.startsWith('/carts/')) {
      final id = path.substring('/carts/'.length);
      if (!carts.containsKey(id)) {
        throw const ApiException(ApiFailureKind.notFound, 'السلة غير موجودة');
      }
      if (cartOwner[id] != null && cartOwner[id] != owner) {
        throw const ApiException(ApiFailureKind.forbidden, 'no');
      }
      return _cartJson(id);
    }
    throw const ApiException(ApiFailureKind.notFound, 'no');
  });

  late final FakeAuthWrites writes = FakeAuthWrites((method, path, data) async {
    final owner = user;
    log.add('$method $path');
    if (!isAuthWritePath(method, path)) {
      throw ArgumentError('$method $path is not allow-listed');
    }
    await _maybeHold('$method $path');
    final fail = failWith?.call(method, path, data);
    if (fail != null) throw fail;
    if (path == '/auth/logout') return null;
    final body = data is Map ? data : const {};
    final segments = path.split('/');
    if (path == '/favorites' && method == 'POST') {
      final id = body['product_id'] as int;
      final list = favorites.putIfAbsent(owner, () => []);
      if (!list.contains(id)) list.insert(0, id);
      return card(id);
    }
    if (path.startsWith('/favorites/') && method == 'DELETE') {
      favorites[owner]?.remove(int.parse(segments[2]));
      return null;
    }
    if (path == '/product-watches' && method == 'POST') {
      final id = body['product_id'] as int;
      final map = watches.putIfAbsent(owner, () => {});
      map.putIfAbsent(
        id,
        () => (body['price_drop'] as bool, body['back_in_stock'] as bool),
      );
      return card(id);
    }
    if (path.startsWith('/product-watches/') && method == 'DELETE') {
      watches[owner]?.remove(int.parse(segments[2]));
      return null;
    }
    if (path.startsWith('/stores/') && path.endsWith('/follow')) {
      final slug = Uri.decodeComponent(segments[2]);
      final list = follows.putIfAbsent(owner, () => []);
      if (method == 'POST' && !list.contains(slug)) list.add(slug);
      if (method == 'DELETE') list.remove(slug);
      return null;
    }
    if (path.startsWith('/notifications/') && path.endsWith('/read')) {
      final id = int.parse(segments[2]);
      for (final item in notifications[owner] ?? <Map<String, dynamic>>[]) {
        if (item['id'] == id) item['read_at'] = '2026-11-29T10:00:00Z';
      }
      return null;
    }
    if (path == '/carts' && method == 'POST') {
      final id = _uuid(++_cartSeq);
      carts[id] = {};
      cartOwner[id] = null;
      return {'public_id': id};
    }
    if (path.startsWith('/carts/')) {
      final id = segments[2];
      if (!carts.containsKey(id)) {
        throw const ApiException(ApiFailureKind.notFound, 'السلة غير موجودة');
      }
      final lines = carts[id]!;
      if (path.endsWith('/attach')) {
        if (cartOwner[id] != null) {
          throw const ApiException(ApiFailureKind.validation, 'already');
        }
        final open = cartOwner.entries
            .where((e) => e.value == owner)
            .map((e) => e.key)
            .firstOrNull;
        final target = open ?? id;
        if (open != null) {
          lines.forEach((option, qty) {
            carts[open]!.update(option, (q) => q + qty, ifAbsent: () => qty);
          });
          carts.remove(id);
          cartOwner.remove(id);
        }
        final rotated = _uuid(++_cartSeq);
        carts[rotated] = carts.remove(target)!;
        cartOwner.remove(target);
        cartOwner[rotated] = owner;
        return {'public_id': rotated};
      }
      if (segments.length == 4 && segments[3] == 'lines' && method == 'POST') {
        final option = body['product_option_id'] as int;
        final qty = body['quantity'] as int;
        lines.update(option, (q) => q + qty, ifAbsent: () => qty);
        return _cartJson(id);
      }
      if (segments.length == 5 && segments[3] == 'lines') {
        final line = int.parse(segments[4]);
        if (method == 'PATCH') lines[line] = body['quantity'] as int;
        if (method == 'DELETE') lines.remove(line);
        return method == 'DELETE' ? null : _cartJson(id);
      }
    }
    throw StateError('unexpected $method $path');
  });
}
