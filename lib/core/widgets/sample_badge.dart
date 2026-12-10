import 'package:material_ui/material_ui.dart';

import '../l10n/home_strings.dart';
import '../theme/doory_colors.dart';
import '../theme/doory_typography.dart';

/// How loud a [SampleBadge] is.
enum SampleBadgeTone {
  /// Red pill with white text (the default everywhere).
  alert,

  /// Grey text on a light grey, outlined pill (the product page, MD-33).
  neutral,
}

/// «تجريبي» marker: the data next to it is a sample because the server
/// does not provide it yet (`BACKEND: MISSING`) or returns it empty.
///
/// Red by default; [SampleBadge.neutral] is the quiet grey variant.
class SampleBadge extends StatelessWidget {
  const SampleBadge({super.key, this.tone = SampleBadgeTone.alert});

  /// Grey outlined pill, for pages where red would be too loud.
  const SampleBadge.neutral({super.key}) : tone = SampleBadgeTone.neutral;

  final SampleBadgeTone tone;

  @override
  Widget build(BuildContext context) {
    final neutral = tone == SampleBadgeTone.neutral;
    return Semantics(
      label: HomeStrings.sampleSemantics,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: neutral
              ? DooryColors.surfaceSubtle
              : DooryColors.backendMissing,
          borderRadius: BorderRadius.circular(4),
          border: neutral ? Border.all(color: DooryColors.border) : null,
        ),
        child: SizedBox(
          height: 18,
          child: Padding(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 6),
            child: Center(
              widthFactor: 1,
              child: MediaQuery.withNoTextScaling(
                child: Text(
                  HomeStrings.sample,
                  style: TextStyle(
                    fontFamily: DooryTypography.family,
                    fontSize: 11,
                    height: 14 / 11,
                    fontWeight: neutral ? FontWeight.w600 : FontWeight.w700,
                    color: neutral ? DooryColors.textSecondary : Colors.white,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
