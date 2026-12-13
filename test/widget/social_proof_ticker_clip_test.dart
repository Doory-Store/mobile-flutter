import 'package:doory_mobile/core/theme/doory_theme.dart';
import 'package:doory_mobile/core/theme/doory_typography.dart';
import 'package:doory_mobile/core/widgets/social_proof_ticker.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

// MD-45: the product page ticker clipped the bottom of its line. The box was
// a fixed 20 px while Cairo's ascent + descent at 14 px (and any text scale
// above 1.0) is taller, so the ClipRect cut the descenders.

bool _cairoLoaded = false;

Future<void> _ensureCairo() async {
  if (_cairoLoaded) return;
  final loader = FontLoader('Cairo');
  for (final asset in [
    'assets/fonts/Cairo-Regular.ttf',
    'assets/fonts/Cairo-SemiBold.ttf',
    'assets/fonts/Cairo-Bold.ttf',
  ]) {
    loader.addFont(rootBundle.load(asset));
  }
  await loader.load();
  _cairoLoaded = true;
}

/// The product page setup: label style, a 20 px minimum, two messages with
/// Arabic descenders (ي، ج، ع، ق) and a bold number.
Widget _ticker(BuildContext context) {
  final style = DooryTypography.label(context);
  return SocialProofTicker(
    style: style,
    iconColor: Colors.grey,
    height: 20,
    messages: [
      SocialProofMessage(
        icon: Icons.visibility_outlined,
        spans: [
          const TextSpan(text: 'شاهده '),
          TextSpan(
            text: '96',
            style: style.copyWith(fontWeight: FontWeight.w700),
          ),
          const TextSpan(text: ' شخصاً خلال آخر 24 ساعة'),
        ],
      ),
      const SocialProofMessage(
        icon: Icons.favorite_border,
        spans: [TextSpan(text: 'جيّد يقيّم عن قرب: 25 شخصاً أضافوه')],
      ),
    ],
  );
}

Future<void> _pump(WidgetTester tester, double scale) async {
  tester.view.physicalSize = const Size(390, 300);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        theme: dooryTheme(),
        home: MediaQuery(
          data: MediaQueryData(
            size: const Size(390, 300),
            textScaler: TextScaler.linear(scale),
          ),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: Center(
                child: SizedBox(width: 300, child: Builder(builder: _ticker)),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

/// The glyph band of [paragraph] in global coordinates: baseline minus the
/// font's natural ascent to baseline plus its natural descent, at the
/// paragraph's own text scale. (Cairo's ascent/descent cover its glyphs.)
/// The real baseline is used: with a line `height`, the line metrics'
/// `baseline` is spread proportionally and not where glyphs are drawn.
Rect _glyphBand(RenderParagraph paragraph) {
  final span = paragraph.text;
  final base = (span as TextSpan).style!;
  final natural = TextStyle(
    fontFamily: base.fontFamily,
    fontSize: base.fontSize,
    fontWeight: FontWeight.w700,
  );
  final probe = TextPainter(
    text: TextSpan(text: span.toPlainText(), style: natural),
    textDirection: TextDirection.rtl,
    textScaler: paragraph.textScaler,
    maxLines: 1,
  )..layout();
  final metrics = probe.computeLineMetrics().first;
  probe.dispose();
  // Where the paragraph puts its baseline (same span, scale and width).
  final styled = TextPainter(
    text: span,
    textDirection: TextDirection.rtl,
    textScaler: paragraph.textScaler,
    textHeightBehavior: paragraph.textHeightBehavior,
    strutStyle: paragraph.strutStyle,
    maxLines: 1,
  )..layout(maxWidth: paragraph.size.width);
  final fromTop = styled.computeDistanceToActualBaseline(
    TextBaseline.alphabetic,
  );
  styled.dispose();
  final baseline = paragraph.localToGlobal(Offset(0, fromTop));
  final left = paragraph.localToGlobal(Offset.zero).dx;
  return Rect.fromLTRB(
    left,
    baseline.dy - metrics.ascent,
    left + paragraph.size.width,
    baseline.dy + metrics.descent,
  );
}

void main() {
  setUpAll(_ensureCairo);

  for (final scale in [1.0, 1.3, 1.5]) {
    testWidgets('ticker text is not clipped at text scale $scale', (
      tester,
    ) async {
      await _pump(tester, scale);
      expect(tester.takeException(), isNull);

      final clip = tester.renderObject<RenderClipRect>(
        find.descendant(
          of: find.byType(SocialProofTicker),
          matching: find.byType(ClipRect),
        ),
      );
      final clipRect = clip.localToGlobal(Offset.zero) & clip.size;

      final paragraphs = tester
          .renderObjectList<RenderParagraph>(
            find.descendant(
              of: find.byType(SocialProofTicker),
              matching: find.byType(RichText),
            ),
          )
          .toList();
      expect(paragraphs, isNotEmpty);
      for (final paragraph in paragraphs) {
        final band = _glyphBand(paragraph);
        expect(
          band.top,
          greaterThanOrEqualTo(clipRect.top - 0.01),
          reason: 'top cut at $scale',
        );
        expect(
          band.bottom,
          lessThanOrEqualTo(clipRect.bottom + 0.01),
          reason: 'descenders cut at $scale',
        );
        // The line box itself fits too (no overflow inside the clip).
        final box = paragraph.localToGlobal(Offset.zero) & paragraph.size;
        expect(box.top, greaterThanOrEqualTo(clipRect.top - 0.01));
        expect(box.bottom, lessThanOrEqualTo(clipRect.bottom + 0.01));
      }

      // The next message slides in and fits as well.
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull);
      for (final paragraph in tester.renderObjectList<RenderParagraph>(
        find.descendant(
          of: find.byType(SocialProofTicker),
          matching: find.byType(RichText),
        ),
      )) {
        final band = _glyphBand(paragraph);
        expect(band.bottom, lessThanOrEqualTo(clipRect.bottom + 0.01));
        expect(band.top, greaterThanOrEqualTo(clipRect.top - 0.01));
      }
    });
  }

  testWidgets('the ticker keeps its minimum height when the text is small', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Center(
              child: SocialProofTicker(
                style: TextStyle(fontSize: 6, height: 1),
                iconColor: Colors.grey,
                height: 20,
                messages: [
                  SocialProofMessage(
                    icon: Icons.favorite_border,
                    spans: [TextSpan(text: 'صغير')],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    expect(tester.getSize(find.byType(SocialProofTicker)).height, 20);
  });
}
