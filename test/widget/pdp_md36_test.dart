import 'dart:async';

import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/l10n/pdp_strings.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/network/api_transport.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/models/commerce_models.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/auth/session_controller.dart';
import 'package:doory_mobile/features/product/product_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_auth.dart';
import '../support/fake_transport.dart';

// MD-36: «اسأل البائع» — a signed-in buyer posts a question (pending
// moderation); a guest is sent to login and nothing is written.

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

FakeTransport _transport({List<Object>? similar}) {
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
          'similar': similar ?? [_card(21), _card(22), _card(7)],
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

class _Guest extends SessionController {
  @override
  SessionState build() => const SessionState(sample: false);
}

FakeAuthWrites _writes({String status = 'pending', ApiException? fail}) =>
    FakeAuthWrites((method, path, data) async {
      if (fail != null) throw fail;
      return {'id': 5, 'status': status, 'question': 'سؤال'};
    });

Future<void> _pump(
  WidgetTester tester, {
  required FakeTransport transport,
  required FakeAuthWrites writes,
  required bool signedIn,
}) async {
  SharedPreferences.setMockInitialValues(const {});
  final prefs = await SharedPreferences.getInstance();
  tester.view.physicalSize = const Size(390, 6000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        apiTransportProvider.overrideWith((ref) => transport),
        authTransportProvider.overrideWithValue(writes),
        appConfigProvider.overrideWithValue(_config),
        sessionProvider.overrideWith(signedIn ? _SignedIn.new : _Guest.new),
      ],
      child: MaterialApp(
        theme: dooryTheme(),
        locale: const Locale('ar'),
        home: const Directionality(
          textDirection: TextDirection.rtl,
          child: ProductScreen(ref: '7-zayt'),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

const _field = ValueKey('pdp-ask-field');
const _submit = ValueKey('pdp-ask-submit');

Future<void> _openSheet(WidgetTester tester) async {
  await tester.tap(find.text(PdpStrings.askQuestion));
  await tester.pumpAndSettle();
  expect(find.byType(BottomSheet), findsOneWidget);
}

List<AuthCall> _posts(FakeAuthWrites writes) => [
  for (final call in writes.accountCalls)
    if (call.path.endsWith('/questions')) call,
];

void main() {
  group('product page MD-36 ask the seller', () {
    testWidgets('a guest is gated: no sheet, nothing written', (tester) async {
      final writes = _writes();
      await _pump(
        tester,
        transport: _transport(),
        writes: writes,
        signedIn: false,
      );
      await tester.tap(find.text(PdpStrings.askQuestion));
      await tester.pumpAndSettle();
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byKey(_field), findsNothing);
      expect(_posts(writes), isEmpty);
    });

    testWidgets('empty text cannot be sent', (tester) async {
      final writes = _writes();
      await _pump(
        tester,
        transport: _transport(),
        writes: writes,
        signedIn: true,
      );
      await _openSheet(tester);
      expect(
        tester.widget<FilledButton>(find.byKey(_submit)).onPressed,
        isNull,
      );
      await tester.enterText(find.byKey(_field), '   ');
      await tester.pump();
      expect(
        tester.widget<FilledButton>(find.byKey(_submit)).onPressed,
        isNull,
      );
      expect(_posts(writes), isEmpty);
    });

    testWidgets('over the 500 limit is blocked with a message', (tester) async {
      final writes = _writes();
      await _pump(
        tester,
        transport: _transport(),
        writes: writes,
        signedIn: true,
      );
      await _openSheet(tester);
      await tester.enterText(find.byKey(_field), 'س' * 500);
      await tester.pump();
      expect(find.text(PdpStrings.questionTooLong), findsNothing);
      expect(
        tester.widget<FilledButton>(find.byKey(_submit)).onPressed,
        isNotNull,
      );
      await tester.enterText(find.byKey(_field), 'س' * 501);
      await tester.pump();
      expect(find.text(PdpStrings.questionTooLong), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byKey(_submit)).onPressed,
        isNull,
      );
      expect(_posts(writes), isEmpty);
    });

    testWidgets('submit posts method, path and body; pending is explained, '
        'the list refreshes', (tester) async {
      final transport = _transport();
      final writes = _writes();
      await _pump(tester, transport: transport, writes: writes, signedIn: true);
      int loads() =>
          transport.calls.where((p) => p == '/products/7/questions').length;
      final before = loads();

      await _openSheet(tester);
      await tester.enterText(find.byKey(_field), '  هل هو أصلي؟  ');
      await tester.pump();
      await tester.tap(find.byKey(_submit));
      await tester.pumpAndSettle();

      final posts = _posts(writes);
      expect(posts, hasLength(1));
      expect(posts.single.method, 'POST');
      expect(posts.single.path, '/products/7/questions');
      expect(posts.single.data, {'question': 'هل هو أصلي؟'});
      expect(isAuthWritePath('POST', posts.single.path), isTrue);
      expect(find.byKey(const ValueKey('pdp-ask-sent')), findsOneWidget);
      expect(find.byKey(const ValueKey('pdp-ask-pending')), findsOneWidget);
      expect(find.text(PdpStrings.questionPending), findsOneWidget);
      expect(loads(), greaterThan(before));
    });

    testWidgets('an already published question says so', (tester) async {
      await _pump(
        tester,
        transport: _transport(),
        writes: _writes(status: 'published'),
        signedIn: true,
      );
      await _openSheet(tester);
      await tester.enterText(find.byKey(_field), 'سؤال');
      await tester.pump();
      await tester.tap(find.byKey(_submit));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('pdp-ask-published')), findsOneWidget);
      expect(find.byKey(const ValueKey('pdp-ask-pending')), findsNothing);
    });

    testWidgets('a 422 shows the backend message and keeps the text', (
      tester,
    ) async {
      final writes = _writes(
        fail: const ApiException(
          ApiFailureKind.validation,
          'The given data was invalid.',
          statusCode: 422,
          fieldErrors: {'question': 'السؤال يحتوي على بيانات اتصال'},
        ),
      );
      await _pump(
        tester,
        transport: _transport(),
        writes: writes,
        signedIn: true,
      );
      await _openSheet(tester);
      await tester.enterText(find.byKey(_field), 'اتصل بي');
      await tester.pump();
      await tester.tap(find.byKey(_submit));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('pdp-ask-error')), findsOneWidget);
      expect(find.text('السؤال يحتوي على بيانات اتصال'), findsOneWidget);
      expect(find.byKey(const ValueKey('pdp-ask-sent')), findsNothing);
      expect(find.text('اتصل بي'), findsOneWidget);
    });

    testWidgets('sending shows a loading state', (tester) async {
      final gate = Completer<dynamic>();
      final writes = FakeAuthWrites((m, p, d) => gate.future);
      await _pump(
        tester,
        transport: _transport(),
        writes: writes,
        signedIn: true,
      );
      await _openSheet(tester);
      await tester.enterText(find.byKey(_field), 'سؤال');
      await tester.pump();
      await tester.tap(find.byKey(_submit));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byKey(_submit)).onPressed,
        isNull,
      );
      gate.complete({'id': 5, 'status': 'pending'});
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('pdp-ask-pending')), findsOneWidget);
    });
  });
}
