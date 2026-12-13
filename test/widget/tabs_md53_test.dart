// MD-53: the store tabs show «الصفحة الرئيسية» in full, and the notifications
// tab «تنبيهات المنتجات» is full size with a margin from the left edge.
import 'package:doory_mobile/app/router.dart';
import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/network/auth_token.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/models/commerce_models.dart';
import 'package:doory_mobile/data/repositories/commerce/commerce_contracts.dart';
import 'package:doory_mobile/data/repositories/commerce/commerce_providers.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/notifications/notification_kind.dart';
import 'package:doory_mobile/features/notifications/notifications_screen.dart';
import 'package:doory_mobile/features/notifications/sample_coupons.dart';
import 'package:doory_mobile/features/store/store_screen.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../support/fake_auth.dart';
import '../support/fake_transport.dart';

Future<void> _cairo() async {
  final loader = FontLoader('Cairo');
  for (final a in ['Regular', 'SemiBold', 'Bold']) {
    loader.addFont(rootBundle.load('assets/fonts/Cairo-$a.ttf'));
  }
  await loader.load();
}

class _FakeNotifications implements NotificationRepository {
  @override
  bool get isSample => false;
  @override
  Future<List<AppNotification>> list() async => const [];
  @override
  Future<List<AppNotification>> markRead(int id) async => const [];
  @override
  Future<List<AppNotification>> markAllRead() async => const [];
  @override
  Future<NotificationPreferences> preferences() async =>
      const NotificationPreferences();
  @override
  Future<NotificationPreferences> updatePreferences(
    NotificationPreferences next,
  ) async => next;
}

void _setView(WidgetTester tester, double width, double scale) {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Widget _wrap(GoRouter router, List<Override> overrides) => ProviderScope(
  overrides: overrides,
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
);

Future<void> _pumpNotifications(
  WidgetTester tester,
  double width,
  double scale,
) async {
  _setView(tester, width, scale);
  final router = GoRouter(
    initialLocation: '/notifications',
    routes: [
      GoRoute(
        path: '/notifications',
        builder: (_, _) => const NotificationsScreen(),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    _wrap(router, [
      notificationRepositoryProvider.overrideWithValue(_FakeNotifications()),
      sampleCouponsProvider.overrideWithValue(const []),
    ]),
  );
  await tester.pumpAndSettle();
}

const _config = AppConfig(
  baseUrl: 'https://example.test/api/v1',
  timeout: Duration(seconds: 4),
  flavor: AppFlavor.dev,
);

Future<void> _pumpStore(WidgetTester tester, double width, double scale) async {
  _setView(tester, width, scale);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final transport = FakeTransport((path, query) async {
    switch (path) {
      case '/categories':
        return <Object>[];
      case '/stores/abu-saleem':
        return {
          'id': 3,
          'name': 'بقالية أبو سليم',
          'slug': 'abu-saleem',
          'products': {'data': <Object>[], 'meta': <String, Object>{}},
        };
      case '/products':
      case '/favorites':
      case '/product-watches':
      case '/followed-stores':
        return {'data': <Object>[], 'meta': <String, Object>{}};
    }
    throw const ApiException(ApiFailureKind.notFound, 'no');
  });
  final router = GoRouter(
    initialLocation: '/s/abu-saleem',
    routes: [
      GoRoute(
        path: '/',
        builder: (context, state) => const Scaffold(),
        routes: browseRoutes(),
      ),
      ...flowRoutes(),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    _wrap(router, [
      sharedPreferencesProvider.overrideWithValue(prefs),
      appConfigProvider.overrideWithValue(_config),
      tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
      apiTransportProvider.overrideWith((ref) => transport),
      authTransportProvider.overrideWithValue(
        FakeAuthWrites((method, path, data) async => null),
      ),
    ]),
  );
  await tester.pumpAndSettle();
  expect(find.byType(StoreScreen), findsOneWidget);
}

/// Horizontal scale applied to [f] by ancestors (FittedBox), from its paint
/// transform.
double _paintScaleX(WidgetTester tester, Finder f) {
  final box = tester.renderObject<RenderBox>(f);
  final m = box.getTransformTo(null).storage;
  return m[0].abs();
}

/// Ancestors of [f] that clip, with [f]'s painted rect in their coordinates
/// and whether that rect is inside the clip bounds horizontally.
List<String> _horizontalClips(WidgetTester tester, Finder f) {
  final box = tester.renderObject<RenderBox>(f);
  final rect = Offset.zero & box.size;
  final clips = <String>[];
  RenderObject? child = box;
  RenderObject? node = box.parent;
  while (node != null) {
    if (node is RenderBox &&
        node.describeApproximatePaintClip(child!) != null) {
      final clip = node.describeApproximatePaintClip(child)!;
      final inNode = MatrixUtils.transformRect(box.getTransformTo(node), rect);
      final inside =
          inNode.left >= clip.left - 0.01 && inNode.right <= clip.right + 0.01;
      clips.add('${node.runtimeType} inside=$inside');
    }
    child = node;
    node = node.parent;
  }
  return clips;
}

/// Checks that the label [f] is laid out at its full intrinsic width, is not
/// scaled down, is not faded/ellipsized, and is not clipped horizontally.
void _expectFullyShown(WidgetTester tester, Finder f, String reason) {
  final paragraph = tester.renderObject<RenderParagraph>(f);
  final intrinsic = paragraph.getMaxIntrinsicWidth(double.infinity);
  final rect = tester.getRect(f);
  expect(
    paragraph.size.width,
    closeTo(intrinsic, 0.5),
    reason: '$reason: laid out ${paragraph.size.width} < intrinsic $intrinsic',
  );
  expect(
    rect.width,
    closeTo(intrinsic, 0.5),
    reason: '$reason: painted ${rect.width} < intrinsic $intrinsic',
  );
  expect(_paintScaleX(tester, f), closeTo(1, 0.001), reason: '$reason: scaled');
  expect(paragraph.didExceedMaxLines, isFalse, reason: '$reason: overflow');
  expect(
    paragraph.overflow,
    isNot(TextOverflow.ellipsis),
    reason: '$reason: ellipsis',
  );
  for (final clip in _horizontalClips(tester, f)) {
    expect(clip, contains('inside=true'), reason: '$reason: clipped by $clip');
  }
}

String _fmt(WidgetTester tester, Finder f) {
  final paragraph = tester.renderObject<RenderParagraph>(f);
  final rect = tester.getRect(f);
  return 'painted=${rect.width.toStringAsFixed(1)} '
      'intrinsic=${paragraph.getMaxIntrinsicWidth(double.infinity).toStringAsFixed(1)} '
      'left=${rect.left.toStringAsFixed(1)} right=${rect.right.toStringAsFixed(1)}';
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _cairo();
  });

  group('MD-53 store tabs', () {
    for (final width in [411.0, 411.4, 360.0]) {
      for (final scale in [1.0, 1.15, 1.3]) {
        testWidgets('labels fully shown at $width dp, scale $scale', (
          tester,
        ) async {
          await _pumpStore(tester, width, scale);
          final error = tester.takeException();
          if (error != null) {
            // Out of scope: the store home banner column overflows vertically
            // at 360 dp with scale 1.3 (store_home_tab.dart).
            expect(
              '$error',
              contains('overflowed by'),
              reason: 'unexpected exception: $error',
            );
            expect('$error', contains('bottom'));
            expect(width, 360.0);
            expect(scale, 1.3);
          }
          final bar = find.byKey(const ValueKey('store-tabs'));
          final rects = <String, Rect>{};
          for (final label in ['الصفحة الرئيسية', 'المنتجات', 'التعليقات']) {
            final f = find.descendant(of: bar, matching: find.text(label));
            _expectFullyShown(tester, f, '$label @ $width/$scale');
            rects[label] = tester.getRect(f);
            // ignore: avoid_print
            print('MD53 STORE w=$width s=$scale $label: ${_fmt(tester, f)}');
          }
          final home = rects['الصفحة الرئيسية']!;
          final products = rects['المنتجات']!;
          final reviews = rects['التعليقات']!;
          // Inside the screen, and no overlap with «المنتجات».
          expect(home.right, lessThanOrEqualTo(width + 0.01));
          expect(home.left, greaterThanOrEqualTo(products.right));
          expect(products.left, greaterThanOrEqualTo(reviews.right));
          expect(reviews.left, greaterThanOrEqualTo(0));
          // The three tabs stay evenly spread: equal thirds (tap areas).
          final third = width / 3;
          final labels = ['الصفحة الرئيسية', 'المنتجات', 'التعليقات'];
          for (var i = 0; i < labels.length; i++) {
            final ink = tester.getRect(
              find
                  .ancestor(
                    of: find.descendant(
                      of: bar,
                      matching: find.text(labels[i]),
                    ),
                    matching: find.byType(InkWell),
                  )
                  .first,
            );
            expect(ink.width, closeTo(third, 0.5), reason: labels[i]);
            expect(
              ink.right,
              closeTo(width - i * third, 0.5),
              reason: 'third ${labels[i]}',
            );
          }
          final barRect = tester.getRect(bar);
          expect(barRect.width, closeTo(width, 0.01));
          expect(
            products.center.dx,
            closeTo(width - 1.5 * third, 0.5),
            reason: 'middle tab centred in its third',
          );
          expect(
            reviews.center.dx,
            closeTo(third / 2, 0.5),
            reason: 'left tab centred in its third',
          );
          if (home.width <= third) {
            expect(
              home.center.dx,
              closeTo(width - third / 2, 0.5),
              reason: 'home tab centred in its third when it fits',
            );
          }
        });
      }
    }
  });

  group('MD-53 notifications tabs', () {
    for (final width in [411.0, 411.4, 360.0]) {
      for (final scale in [1.0, 1.15]) {
        for (final selected in [false, true]) {
          testWidgets(
            'labels full size, «تنبيهات المنتجات» margin at $width dp, '
            'scale $scale, ${selected ? 'selected' : 'unselected'}',
            (tester) async {
              await _pumpNotifications(tester, width, scale);
              if (selected) {
                await tester.tap(
                  find.byKey(const ValueKey('notification-tab-productAlerts')),
                );
                await tester.pumpAndSettle();
              }
              expect(tester.takeException(), isNull);
              final rects = <NotificationTab, Rect>{};
              for (final tab in NotificationTab.values) {
                final f = find.descendant(
                  of: find.byKey(ValueKey('notification-tab-${tab.name}')),
                  matching: find.text(tab.label),
                );
                _expectFullyShown(
                  tester,
                  f,
                  '${tab.label} @ $width/$scale sel=$selected',
                );
                rects[tab] = tester.getRect(f);
                // ignore: avoid_print
                print(
                  'MD53 NOTIF w=$width s=$scale sel=$selected ${tab.label}: '
                  '${_fmt(tester, f)}',
                );
              }
              final alerts = rects[NotificationTab.productAlerts]!;
              expect(
                alerts.left,
                greaterThanOrEqualTo(12 - 0.01),
                reason: 'margin from the left screen edge',
              );
              // Other labels fully on screen, «الكل» a few dp from the right.
              for (final tab in NotificationTab.values) {
                expect(rects[tab]!.left, greaterThanOrEqualTo(0));
                expect(rects[tab]!.right, lessThanOrEqualTo(width));
              }
              expect(
                width - rects[NotificationTab.all]!.right,
                greaterThanOrEqualTo(4),
              );
              // RTL order, no overlaps.
              final order = NotificationTab.values;
              for (var i = 1; i < order.length; i++) {
                expect(
                  rects[order[i]]!.right,
                  lessThanOrEqualTo(rects[order[i - 1]]!.left),
                  reason: '${order[i].label} overlaps ${order[i - 1].label}',
                );
              }
              // The four tabs still share the width evenly (equal quarters).
              final quarter = width / 4;
              final inkRects = [
                for (final tab in order)
                  tester.getRect(
                    find
                        .ancestor(
                          of: find.byKey(
                            ValueKey('notification-tab-${tab.name}'),
                          ),
                          matching: find.byType(InkWell),
                        )
                        .first,
                  ),
              ];
              for (var i = 0; i < inkRects.length; i++) {
                expect(inkRects[i].width, closeTo(quarter, 0.5));
                expect(
                  inkRects[i].right,
                  closeTo(width - i * quarter, 0.5),
                  reason: 'quarter ${order[i].label}',
                );
              }
            },
          );
        }
      }
    }
  });
}
