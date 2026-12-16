// MD-53: the store tabs show «الصفحة الرئيسية» in full. MD-67: the
// notifications tabs use the shared DooryTabStrip (replaces the MD-53 shift).
import 'dart:math' as math;

import 'package:doory_mobile/app/router.dart';
import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/network/api_exception.dart';
import 'package:doory_mobile/core/network/auth_token.dart';
import 'package:doory_mobile/core/theme/doory_colors.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/core/widgets/doory_tab_strip.dart';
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

  // MD-67: the notifications strip is the shared DooryTabStrip: 48 dp, four
  // equal quarters, labels centred in their quarter (no MD-53 shift), a
  // full-quarter 2 dp primary underline over a 1 dp border divider.
  group('MD-67 notifications tab strip', () {
    for (final width in [411.0, 411.4, 360.0]) {
      for (final scale in [1.0, 1.15]) {
        for (final selected in [false, true]) {
          testWidgets(
            'labels centred in equal quarters at $width dp, scale $scale, '
            '${selected ? 'alerts selected' : 'first tab selected'}',
            (tester) async {
              await _pumpNotifications(tester, width, scale);
              if (selected) {
                await tester.tap(
                  find.byKey(const ValueKey('notification-tab-productAlerts')),
                );
                await tester.pumpAndSettle();
              }
              expect(tester.takeException(), isNull);
              final bar = find.byKey(const ValueKey('notification-tabs'));
              expect(tester.getSize(bar).height, 48, reason: 'strip height');
              final quarter = width / 4;
              final order = NotificationTab.values;
              final selectedIndex = selected ? order.length - 1 : 0;
              final lineHeight = 18 * scale;
              for (var i = 0; i < order.length; i++) {
                final tab = order[i];
                final reason = '${tab.label} @ $width/$scale sel=$selected';
                final f = find.descendant(
                  of: find.byKey(ValueKey('notification-tab-${tab.name}')),
                  matching: find.text(tab.label),
                );
                final paragraph = tester.renderObject<RenderParagraph>(f);
                expect(paragraph.didExceedMaxLines, isFalse, reason: reason);
                expect(
                  paragraph.overflow,
                  isNot(TextOverflow.ellipsis),
                  reason: reason,
                );
                expect(_paintScaleX(tester, f), closeTo(1, 0.001));
                for (final clip in _horizontalClips(tester, f)) {
                  expect(clip, contains('inside=true'), reason: reason);
                }
                // Same style in both states; only the colour changes.
                final style = paragraph.text.style!;
                expect(style.fontSize, 14, reason: reason);
                expect(style.fontWeight, FontWeight.w600, reason: reason);
                expect(
                  style.color,
                  i == selectedIndex
                      ? DooryColors.primary
                      : DooryColors.textSecondary,
                  reason: reason,
                );
                // Inside its own quarter (RTL: «الكل» right-most), centred.
                final right = width - i * quarter;
                final left = right - quarter;
                final rect = tester.getRect(f);
                expect(rect.left, greaterThanOrEqualTo(left - 0.5));
                expect(rect.right, lessThanOrEqualTo(right + 0.5));
                expect(
                  rect.center.dx,
                  closeTo(left + quarter / 2, 0.5),
                  reason: '$reason: centred',
                );
                // «تنبيهات المنتجات» wraps to two lines; the others fit one.
                expect(
                  paragraph.size.height,
                  closeTo(
                    tab == NotificationTab.productAlerts
                        ? 2 * lineHeight
                        : lineHeight,
                    1,
                  ),
                  reason: '$reason: lines',
                );
                // ignore: avoid_print
                print(
                  'MD67 NOTIF w=$width s=$scale sel=$selected ${tab.label}: '
                  'left=${rect.left.toStringAsFixed(1)} '
                  'right=${rect.right.toStringAsFixed(1)} '
                  'h=${rect.height.toStringAsFixed(1)}',
                );
              }
              final alerts = tester.getRect(
                find.text(NotificationTab.productAlerts.label),
              );
              expect(
                alerts.left,
                greaterThanOrEqualTo(12 - 0.01),
                reason: 'margin from the left screen edge',
              );
              // Equal quarters (tap areas).
              for (var i = 0; i < order.length; i++) {
                final ink = tester.getRect(
                  find
                      .ancestor(
                        of: find.byKey(
                          ValueKey('notification-tab-${order[i].name}'),
                        ),
                        matching: find.byType(InkWell),
                      )
                      .first,
                );
                expect(ink.width, closeTo(quarter, 0.5));
                expect(ink.right, closeTo(width - i * quarter, 0.5));
              }
              // The underline: 2 dp primary over the whole selected quarter,
              // flush with the bottom; the divider: 1 dp border, full width.
              Offset? from;
              Offset? to;
              Offset? dividerFrom;
              Offset? dividerTo;
              expect(
                bar,
                paints..everything((method, args) {
                  if (method != #drawLine) return true;
                  final paint = args[2] as Paint;
                  // Paint stores colours as floats: compare as ARGB.
                  final argb = paint.color.toARGB32();
                  if (argb == DooryColors.border.toARGB32() &&
                      paint.strokeWidth == 1) {
                    dividerFrom = args[0] as Offset;
                    dividerTo = args[1] as Offset;
                  }
                  if (argb == DooryColors.primary.toARGB32() &&
                      paint.strokeWidth == 2) {
                    from = args[0] as Offset;
                    to = args[1] as Offset;
                  }
                  return true;
                }),
              );
              expect(dividerFrom, isNotNull, reason: 'divider drawn');
              expect(from, isNotNull, reason: 'indicator drawn');
              expect(
                (dividerTo!.dx - dividerFrom!.dx).abs(),
                closeTo(width, 0.5),
              );
              expect(dividerFrom!.dy, closeTo(48 - 0.5, 0.5));
              // Square caps add 1 dp at each end of the deflated line.
              final lineLeft = math.min(from!.dx, to!.dx) - 1;
              final lineRight = math.max(from!.dx, to!.dx) + 1;
              final selRight = width - selectedIndex * quarter;
              expect(lineRight - lineLeft, closeTo(quarter, 0.5));
              expect(lineRight, closeTo(selRight, 0.5));
              expect(from!.dy, closeTo(48 - 1, 0.01), reason: '2 dp, flush');
            },
          );
        }
      }
    }

    testWidgets('the strip grows with large text so two lines still fit', (
      tester,
    ) async {
      await _pumpNotifications(tester, 360, 1.3);
      expect(tester.takeException(), isNull);
      final bar = find.byKey(const ValueKey('notification-tabs'));
      // max(46, ceil(2 x 18 x 1.3) + 4) + 2 = 53.
      expect(tester.getSize(bar).height, 53);
      final alerts = tester.renderObject<RenderParagraph>(
        find.text(NotificationTab.productAlerts.label),
      );
      expect(alerts.didExceedMaxLines, isFalse);
    });

    testWidgets('DooryTabStrip config: underline tabs, one label style', (
      tester,
    ) async {
      await _pumpNotifications(tester, 411, 1);
      final bar = tester.widget<TabBar>(
        find.byKey(const ValueKey('notification-tabs')),
      );
      expect(bar.isScrollable, isFalse);
      expect(bar.tabAlignment, TabAlignment.fill);
      expect(bar.indicatorSize, TabBarIndicatorSize.tab);
      expect(bar.indicatorWeight, 2);
      final indicator = bar.indicator! as UnderlineTabIndicator;
      expect(indicator.borderSide.width, 2);
      expect(indicator.borderSide.color, DooryColors.primary);
      expect(bar.dividerColor, DooryColors.border);
      expect(bar.dividerHeight, 1);
      expect(bar.labelPadding, const EdgeInsets.symmetric(horizontal: 8));
      expect(bar.labelColor, DooryColors.primary);
      expect(bar.unselectedLabelColor, DooryColors.textSecondary);
      expect(bar.labelStyle, bar.unselectedLabelStyle);
      expect(bar.labelStyle!.fontSize, 14);
      expect(bar.labelStyle!.height, 18 / 14);
      expect(bar.labelStyle!.fontWeight, FontWeight.w600);
      expect(
        bar.overlayColor!.resolve({WidgetState.pressed}),
        DooryColors.primarySubtle,
      );
      expect(find.byType(DooryTabStrip), findsOneWidget);
      // The MD-53 label shift (OverflowBox + translate) is gone.
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('notification-tabs')),
          matching: find.byType(OverflowBox),
        ),
        findsNothing,
      );
    });
  });
}
