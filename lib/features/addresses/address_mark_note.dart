import 'package:material_ui/material_ui.dart';

import '../../core/l10n/checkout_strings.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_typography.dart';

/// Red note under «علامة مميزة»: the server has no field for it (MD-25).
///
/// BACKEND: MISSING. See AddressMarksController.
class AddressMarkNote extends StatelessWidget {
  const AddressMarkNote({super.key});

  @override
  Widget build(BuildContext context) {
    return Text(
      CheckoutStrings.sampleNotOnServer,
      key: const ValueKey('address-mark-note'),
      style: DooryTypography.cardMeta(
        context,
        color: DooryColors.backendMissing,
      ).copyWith(fontSize: 11),
    );
  }
}
