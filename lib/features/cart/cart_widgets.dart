import 'package:material_ui/material_ui.dart';

import '../../core/l10n/checkout_strings.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_typography.dart';

/// 24 dp rounded checkbox (Trendyol cart): ticked, unticked, or partial
/// ([value] null).
class CartCheckbox extends StatelessWidget {
  const CartCheckbox({
    required this.value,
    required this.onChanged,
    this.error = false,
    this.semanticLabel,
    super.key,
  });

  final bool? value;
  final VoidCallback? onChanged;
  final bool error;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final on = value != false;
    return Semantics(
      checked: value == true,
      mixed: value == null,
      button: true,
      label: semanticLabel,
      child: InkResponse(
        onTap: onChanged,
        radius: 20,
        child: Padding(
          padding: const EdgeInsetsDirectional.all(4),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: on ? DooryColors.primary : DooryColors.surface,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: error
                    ? DooryColors.danger
                    : on
                    ? DooryColors.primary
                    : DooryColors.borderControl,
                width: 1.5,
              ),
            ),
            child: !on
                ? null
                : Icon(
                    value == null ? Icons.remove : Icons.check,
                    size: 16,
                    color: DooryColors.textOnStrong,
                  ),
          ),
        ),
      ),
    );
  }
}

/// Red «غير مدعوم» tag for parts the server does not support yet.
class UnsupportedTag extends StatelessWidget {
  const UnsupportedTag({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        border: Border.all(color: DooryColors.backendMissing),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        CartStrings.unsupported,
        style: DooryTypography.shortcut(context).copyWith(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: DooryColors.backendMissing,
        ),
      ),
    );
  }
}
