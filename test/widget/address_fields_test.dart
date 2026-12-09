// MD-25: plain «اسم العنوان» and «علامة مميزة» on the address form; the
// saved card shows both. Sample build (Mock repositories), no network.
import 'package:doory_mobile/core/config/app_config.dart';
import 'package:doory_mobile/core/l10n/checkout_strings.dart';
import 'package:doory_mobile/core/l10n/shop_strings.dart';
import 'package:doory_mobile/core/network/auth_token.dart';
import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/core/widgets/ui_kit.dart';
import 'package:doory_mobile/data/account/address_marks.dart';
import 'package:doory_mobile/data/favorites/favorites_controller.dart';
import 'package:doory_mobile/data/repositories/providers.dart';
import 'package:doory_mobile/features/account/account_providers.dart';
import 'package:doory_mobile/features/addresses/address_form_screen.dart';
import 'package:doory_mobile/features/addresses/addresses_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<(ProviderContainer, GoRouter)> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final router = GoRouter(
    initialLocation: '/addresses',
    routes: [
      GoRoute(
        path: '/addresses',
        builder: (_, _) => const AddressesScreen(),
        routes: [
          GoRoute(path: 'new', builder: (_, _) => const AddressFormScreen()),
          GoRoute(
            path: ':id',
            builder: (_, state) =>
                AddressFormScreen(id: int.parse(state.pathParameters['id']!)),
          ),
        ],
      ),
    ],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        appConfigProvider.overrideWithValue(
          const AppConfig(
            baseUrl: '',
            timeout: Duration(seconds: 4),
            flavor: AppFlavor.dev,
          ),
        ),
        sharedPreferencesProvider.overrideWithValue(prefs),
        tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
      ],
      child: MaterialApp.router(
        theme: dooryTheme(),
        routerConfig: router,
        builder: (context, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
      ),
    ),
  );
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(
    tester.element(find.byType(AddressesScreen)),
  );
  return (container, router);
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _input(String key) => find.descendant(
  of: find.byKey(ValueKey(key)),
  matching: find.byType(EditableText),
);

void main() {
  testWidgets('new address: plain name + device-only landmark, shown on card', (
    tester,
  ) async {
    final (container, router) = await _pump(tester);
    router.push('/addresses/new');
    await tester.pumpAndSettle();

    // Plain text fields only: no label chips.
    expect(find.byType(ChoiceChip), findsNothing);
    expect(find.byKey(const ValueKey('address-label')), findsOneWidget);
    expect(find.byKey(const ValueKey('address-mark')), findsOneWidget);
    expect(find.text(CheckoutStrings.addressNameHint), findsOneWidget);
    expect(find.text(CheckoutStrings.addressMarkHint), findsOneWidget);
    expect(find.text(CheckoutStrings.sampleNotOnServer), findsOneWidget);

    await tester.enterText(_input('address-label'), 'بيت أهلي');
    await tester.enterText(
      find.descendant(
        of: find.widgetWithText(DooryTextField, ShopStrings.landmark),
        matching: find.byType(EditableText),
      ),
      'شارع الحضارة، بناء 3',
    );
    await tester.enterText(_input('address-mark'), 'بجانب مسجد خالد');
    await _tap(tester, find.text(ShopStrings.chooseNeighborhood));
    await _tap(tester, find.text('الوعر').last);
    await _tap(tester, find.text(ShopStrings.saveAddress));

    expect(find.byType(AddressesScreen), findsOneWidget);
    final saved = container.read(addressesProvider).requireValue;
    final added = saved.firstWhere((a) => a.label == 'بيت أهلي');
    expect(container.read(addressMarksProvider)[added.id], 'بجانب مسجد خالد');
    expect(find.text('بيت أهلي'), findsOneWidget);
    await tester.ensureVisible(
      find.byKey(ValueKey('address-mark-${added.id}')),
    );
    expect(
      find.text('${CheckoutStrings.addressMark}: بجانب مسجد خالد'),
      findsOneWidget,
    );

    // Edit reads both back.
    router.push('/addresses/${added.id}');
    await tester.pumpAndSettle();
    expect(
      tester.widget<EditableText>(_input('address-label')).controller.text,
      'بيت أهلي',
    );
    expect(
      tester.widget<EditableText>(_input('address-mark')).controller.text,
      'بجانب مسجد خالد',
    );
  });
}
