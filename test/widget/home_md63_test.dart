import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/data/models/catalog_models.dart';
import 'package:doory_mobile/features/home/home_categories.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// MD-63: the Home category strip chips are a little taller (74×64 → 74×76)
// and the name sits lower (2 dp from the bottom, on a 30 dp fade) so more of
// the photo shows.

Future<void> _pump(WidgetTester tester, String name, {double scale = 1}) async {
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    MaterialApp(
      theme: dooryTheme(),
      locale: const Locale('ar'),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: Center(
            child: HomeCategoryChip(
              node: CategoryNode(id: 3, name: name, slug: 'grocery'),
              index: 0,
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    final loader = FontLoader('Cairo');
    for (final a in ['Regular', 'SemiBold', 'Bold']) {
      loader.addFont(rootBundle.load('assets/fonts/Cairo-$a.ttf'));
    }
    await loader.load();
  });

  testWidgets('chip is 74 wide and 76 tall (was 64)', (tester) async {
    await _pump(tester, 'بقالة');
    final chip = tester.getRect(find.byType(HomeCategoryChip));
    expect(chip.width, 74);
    expect(chip.height, 76);
    expect(HomeCategoryChip.height / 64, inInclusiveRange(1.1, 1.2));
  });

  testWidgets('the name sits 2 dp above the bottom on a 30 dp fade', (
    tester,
  ) async {
    await _pump(tester, 'بقالة');
    final chip = tester.getRect(find.byType(HomeCategoryChip));
    final label = tester.getRect(find.text('بقالة'));
    // Inside the 1 dp border: 1 + 2 dp from the chip's outer bottom.
    expect(label.bottom, closeTo(chip.bottom - 3, 0.5));
    final fade = tester.getRect(
      find.descendant(
        of: find.byType(HomeCategoryChip),
        matching: find.byType(PositionedDirectional),
      ),
    );
    expect(fade.height, 30);
    expect(fade.bottom, closeTo(chip.bottom - 1, 0.5));
    // 44 dp of photo stays clear above the fade inside the border (was 28).
    expect(fade.top - (chip.top + 1), closeTo(44, 0.5));
  });

  testWidgets('a two-line name at 1.3× text still fits inside the chip', (
    tester,
  ) async {
    const name = 'مستلزمات المنزل والمطبخ اليومية';
    await _pump(tester, name, scale: 1.3);
    final chip = tester.getRect(find.byType(HomeCategoryChip));
    final label = tester.getRect(find.text(name));
    expect(label.top, greaterThanOrEqualTo(chip.top));
    expect(label.bottom, lessThanOrEqualTo(chip.bottom));
    expect(tester.takeException(), isNull);
  });
}
