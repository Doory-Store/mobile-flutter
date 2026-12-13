import 'package:doory_mobile/core/config/app_config.dart';

import 'dart:async';

import 'package:doory_mobile/core/l10n/pdp_strings.dart';
import 'package:doory_mobile/core/l10n/shop_strings.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/network/api_transport.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/models/commerce_models.dart';
import 'package:doory_mobile/data/models/product_engagement_models.dart';
import 'package:doory_mobile/data/repositories/product_engagement_repository.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/auth/session_controller.dart';
import 'package:doory_mobile/features/product/product_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_auth.dart';
import '../support/fake_transport.dart';

// MD-44: «الإبلاغ عن هذا المنتج» always finishes. A hung request times out,
// every failure clears the spinner and shows a message, a 401 sends the buyer
// to login, and the send survives the report row being disposed under the
// sheet (the bug: a stale `ref` threw and the spinner never stopped).

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

Map<String, dynamic> _card(int id) => {
  'id': id,
  'slug': '$id-item',
  'name': 'منتج رقم $id',
  'price_syp': 900,
  'store_name': 'بقالية أبو سليم',
  'store_slug': 'abu-saleem',
};

Map<String, dynamic> _page(List<Object> rows) => {
  'data': rows,
  'meta': {'page': 1, 'per_page': 50, 'total': rows.length, 'last_page': 1},
};

Map<String, dynamic> _product() => {
  'id': 7,
  'slug': '7-zayt',
  'name': 'زيت زيتون 750 مل',
  'description': 'زيت زيتون للسلطات والطبخ المنزلي الخفيف.',
  'store': {'id': 3, 'name': 'بقالية أبو سليم', 'slug': 'abu-saleem'},
  'category': {'id': 12, 'name': 'زيوت وسمون', 'slug': 'grocery-oil'},
  'photos': ['https://example.test/storage/products/a/card.webp'],
  'options': [
    {'id': 1, 'label': 'قطعة', 'available': true},
  ],
  'price_syp': 42000,
  'can_purchase': true,
  'available': true,
  'average_rating': 3.9,
  'reviews_count': 2,
  'buyer_attributes': [
    {'label': 'الحجم', 'value': '750 مل'},
  ],
};

FakeTransport _transport() {
  return FakeTransport((path, query) async {
    switch (path) {
      case '/products/7':
        return _product();
      case '/products/7/reviews':
        return _page([
          {
            'id': 1,
            'rating': 2,
            'comment': 'الطعم أثقل من المتوقع',
            'seller_reply': 'نأسف أن الطعم لم يناسبك.',
            'seller_replied_at': '2026-11-16T12:09:40+03:00',
            'created_at': '2026-11-24T15:53:52+03:00',
          },
          {
            'id': 2,
            'rating': 5,
            'comment': 'ممتاز',
            'seller_reply': null,
            'created_at': '2026-11-24T15:53:52+03:00',
          },
        ]);
      case '/products/7/questions':
        return _page(const []);
      case '/products/7/recommendations':
        return {
          'similar': [_card(21), _card(22), _card(7)],
          'related': [_card(31)],
          'also_viewed': const [],
        };
      case '/stores/abu-saleem':
        return {
          'id': 3,
          'name': 'بقالية أبو سليم',
          'slug': 'abu-saleem',
          'products': _page([_card(41), _card(42)]),
        };
    }
    throw const ApiException(ApiFailureKind.notFound, 'no');
  });
}

class _SignedIn extends SessionController {
  @override
  SessionState build() => SessionState(
    user: BuyerUser(id: 1, phone: '', name: 'تجربة'),
    sample: false,
    status: AuthStatus.signedIn,
  );
}

typedef _Answer = Future<dynamic> Function(Object? data);

/// [answer] serves only the report; other account writes the signed-in page
/// may send get an empty body.
FakeAuthWrites _writes(_Answer answer) => FakeAuthWrites(
  (method, path, data) => path == '/abuse-reports'
      ? answer(data)
      : Future<dynamic>.value(<String, dynamic>{}),
);

Future<dynamic> _ok(Object? data) async => {
  'id': 9,
  'status': 'pending',
  'subject_type': 'product',
  'subject_id': 7,
};

ApiException _api(ApiFailureKind kind, int? code, [String message = '']) =>
    ApiException(kind, message, statusCode: code);

/// The product page under a real router, so a 401 can open `/login`.
Future<void> _pump(
  WidgetTester tester,
  FakeAuthWrites writes, {
  Size size = const Size(390, 6000),
}) async {
  SharedPreferences.setMockInitialValues(const {});
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: '/p/7-zayt',
    routes: [
      GoRoute(
        path: '/p/:ref',
        builder: (context, state) => Directionality(
          textDirection: TextDirection.rtl,
          child: ProductScreen(ref: state.pathParameters['ref']!),
        ),
      ),
      GoRoute(
        path: '/login',
        builder: (context, state) => const Scaffold(body: Text('LOGIN')),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiTransportProvider.overrideWith((ref) => _transport()),
        authTransportProvider.overrideWithValue(writes),
        appConfigProvider.overrideWithValue(_config),
        sessionProvider.overrideWith(_SignedIn.new),
      ],
      child: MaterialApp.router(
        theme: dooryTheme(),
        locale: const Locale('ar'),
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

const _submit = ValueKey('pdp-report-submit');
const _sent = ValueKey('pdp-report-sent');
const _error = ValueKey('pdp-report-error');

Finder get _spinner => find.descendant(
  of: find.byKey(_submit),
  matching: find.byType(CircularProgressIndicator),
);

/// Scrolls to «الإبلاغ عن هذا المنتج», opens the sheet and picks a reason.
Future<void> _openAndPick(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    find.text(ShopStrings.reportListing),
    300,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.tap(find.text(ShopStrings.reportListing));
  await tester.pumpAndSettle();
  expect(find.byType(BottomSheet), findsOneWidget);
  await tester.tap(
    find.byKey(ValueKey('pdp-report-reason-${PdpStrings.reportReasons.first}')),
  );
  await tester.pump();
}

/// Sends and lets the (fake) request finish.
Future<void> _send(WidgetTester tester) async {
  await tester.tap(find.byKey(_submit));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump(const Duration(milliseconds: 400));
}

void _expectUsableWith(WidgetTester tester, String message) {
  expect(_spinner, findsNothing);
  expect(find.byKey(_error), findsOneWidget);
  expect(find.text(message), findsOneWidget);
  expect(find.byKey(_sent), findsNothing);
  expect(find.byType(BottomSheet), findsOneWidget);
  expect(tester.widget<FilledButton>(find.byKey(_submit)).onPressed, isNotNull);
}

List<AuthCall> _posts(FakeAuthWrites writes) => [
  for (final call in writes.accountCalls)
    if (call.path == '/abuse-reports') call,
];

void main() {
  group('report this product (MD-44)', () {
    testWidgets('success: exact path and body, then the confirmation', (
      tester,
    ) async {
      final writes = _writes(_ok);
      await _pump(tester, writes);
      await _openAndPick(tester);
      await tester.enterText(
        find.byKey(const ValueKey('pdp-report-details')),
        ' صور مضللة ',
      );
      await _send(tester);

      final post = _posts(writes).single;
      expect(post.method, 'POST');
      expect(post.path, '/abuse-reports');
      expect(post.data, {
        'subject_type': 'product',
        'subject_id': 7,
        'reason': PdpStrings.reportReasons.first,
        'details': 'صور مضللة',
      });
      expect((post.data! as Map)['subject_id'], isA<int>());
      expect(isAuthWritePath('POST', '/abuse-reports'), isTrue);
      expect(find.byKey(_sent), findsOneWidget);
      expect(_spinner, findsNothing);
    });

    testWidgets('a request that never answers stops after the timeout', (
      tester,
    ) async {
      final writes = _writes((_) => Completer<dynamic>().future);
      await _pump(tester, writes);
      await _openAndPick(tester);
      await tester.tap(find.byKey(_submit));
      await tester.pump();
      expect(_spinner, findsOneWidget);

      await tester.pump(const Duration(seconds: 5));
      expect(_spinner, findsOneWidget);
      await tester.pump(ReportLimits.timeout);
      await tester.pump(const Duration(milliseconds: 400));
      _expectUsableWith(tester, PdpStrings.reportTimeout);
    });

    testWidgets('a 401 closes the sheet and opens login', (tester) async {
      final writes = _writes(
        (_) async =>
            throw _api(ApiFailureKind.unauthorized, 401, 'Unauthenticated.'),
      );
      await _pump(tester, writes);
      await _openAndPick(tester);
      await _send(tester);
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.text('LOGIN'), findsOneWidget);
    });

    testWidgets('a 422 shows the server field message', (tester) async {
      final writes = _writes(
        (_) async => throw const ApiException(
          ApiFailureKind.validation,
          'The given data was invalid.',
          statusCode: 422,
          fieldErrors: {'subject_id': 'الموضوع غير موجود'},
        ),
      );
      await _pump(tester, writes);
      await _openAndPick(tester);
      await _send(tester);
      _expectUsableWith(tester, 'الموضوع غير موجود');
    });

    testWidgets('a 500 shows the server error and the sheet stays usable', (
      tester,
    ) async {
      final writes = _writes(
        (_) async => throw _api(ApiFailureKind.server, 500, 'Server Error'),
      );
      await _pump(tester, writes);
      await _openAndPick(tester);
      await _send(tester);
      _expectUsableWith(tester, PdpStrings.reportServer);
    });

    testWidgets('a network failure shows the connection message; retry works', (
      tester,
    ) async {
      var calls = 0;
      final writes = _writes((data) async {
        calls++;
        if (calls == 1) throw _api(ApiFailureKind.network, null);
        return _ok(data);
      });
      await _pump(tester, writes);
      await _openAndPick(tester);
      await _send(tester);
      _expectUsableWith(tester, PdpStrings.reportNetwork);

      await _send(tester);
      expect(find.byKey(_sent), findsOneWidget);
      expect(_posts(writes), hasLength(2));
    });

    testWidgets('a non-API throw (e.g. allowlist) still clears the spinner', (
      tester,
    ) async {
      final writes = _writes(
        (_) async => throw ArgumentError.value('/abuse-reports', 'path'),
      );
      await _pump(tester, writes);
      await _openAndPick(tester);
      await _send(tester);
      _expectUsableWith(tester, PdpStrings.reportFailed);
    });

    testWidgets('sending works after the report row was disposed under the '
        'sheet (the MD-44 hang)', (tester) async {
      final writes = _writes(_ok);
      // A phone-sized page: the lazy list drops rows that scroll away.
      await _pump(tester, writes, size: const Size(390, 844));
      await _openAndPick(tester);
      // Scroll the page under the sheet back to the top: the «المزيد» block
      // (and the ref that opened the sheet) is disposed.
      final page = tester.state<ScrollableState>(find.byType(Scrollable).first);
      page.position.jumpTo(0);
      await tester.pump();
      expect(find.byType(ListTile, skipOffstage: false), findsNothing);

      await _send(tester);
      expect(find.byKey(_sent), findsOneWidget);
      expect(_spinner, findsNothing);
      expect(_posts(writes), hasLength(1));
    });
  });

  group('reportOutcomeFor (MD-44)', () {
    ReportOutcome map(ApiException error) =>
        ProductEngagementRepository.reportOutcomeFor(error);

    String message(ReportOutcome outcome) => (outcome as ReportFailed).message;

    test('every status ends in a clear outcome', () {
      expect(
        map(_api(ApiFailureKind.unauthorized, 401)),
        isA<ReportNeedsLogin>(),
      );
      expect(
        message(map(_api(ApiFailureKind.forbidden, 403))),
        PdpStrings.reportForbidden,
      );
      expect(
        message(map(_api(ApiFailureKind.notFound, 404))),
        PdpStrings.reportNotFound,
      );
      expect(
        message(map(_api(ApiFailureKind.unknown, 419))),
        PdpStrings.reportSessionExpired,
      );
      expect(
        message(map(_api(ApiFailureKind.validation, 422, 'السبب طويل'))),
        'السبب طويل',
      );
      expect(
        message(map(_api(ApiFailureKind.validation, 422))),
        PdpStrings.reportInvalid,
      );
      expect(
        message(map(_api(ApiFailureKind.rateLimited, 429))),
        PdpStrings.reportTooMany,
      );
      expect(
        message(map(_api(ApiFailureKind.server, 503))),
        PdpStrings.reportServer,
      );
      expect(
        message(map(_api(ApiFailureKind.network, null))),
        PdpStrings.reportNetwork,
      );
      expect(
        message(map(_api(ApiFailureKind.unknown, 418))),
        PdpStrings.reportFailed,
      );
    });

    test('the repository never throws and catches any error', () async {
      final repository = ProductEngagementRepository(
        _transport(),
        _config,
        _writes((_) async => throw StateError('boom')),
      );
      final outcome = await repository.reportProduct(7, reason: 'سبب');
      expect(message(outcome), PdpStrings.reportFailed);
    });
  });
}
