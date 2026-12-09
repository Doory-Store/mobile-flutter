import 'package:material_ui/material_ui.dart';

import '../l10n/home_strings.dart';
import '../theme/doory_colors.dart';
import '../theme/doory_typography.dart';

/// Red «تجريبي» marker: the data next to it is a sample because the server
/// does not provide it yet (`BACKEND: MISSING`) or returns it empty.
class SampleBadge extends StatelessWidget {
  const SampleBadge({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: HomeStrings.sampleSemantics,
      excludeSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: DooryColors.backendMissing,
          borderRadius: BorderRadius.circular(4),
        ),
        child: SizedBox(
          height: 18,
          child: Padding(
            padding: const EdgeInsetsDirectional.symmetric(horizontal: 6),
            child: Center(
              widthFactor: 1,
              child: MediaQuery.withNoTextScaling(
                child: const Text(
                  HomeStrings.sample,
                  style: TextStyle(
                    fontFamily: DooryTypography.family,
                    fontSize: 11,
                    height: 14 / 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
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
