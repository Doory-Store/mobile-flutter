import 'package:material_ui/material_ui.dart';

import '../../core/l10n/checkout_strings.dart';
import '../../core/l10n/doory_strings.dart';
import '../../core/theme/doory_colors.dart';
import '../../core/theme/doory_typography.dart';

enum CartDeleteChoice { delete, deleteAndFavorite }

/// «حذف المنتج من السلة؟» with «حذف ونقل إلى المفضلات» / «حذف» / «إلغاء».
Future<CartDeleteChoice?> showCartDeleteDialog(BuildContext context) {
  return showDialog<CartDeleteChoice>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      title: Text(
        CartStrings.deleteTitle,
        style: DooryTypography.section(dialogContext),
      ),
      content: Text(
        CartStrings.deleteBody,
        style: DooryTypography.body(dialogContext)
            .copyWith(color: DooryColors.textSecondary),
      ),
      actionsOverflowDirection: VerticalDirection.down,
      actions: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 44,
              child: FilledButton(
                key: const ValueKey('cart-delete-favorite'),
                onPressed: () =>
                    Navigator.of(dialogContext)
                        .pop(CartDeleteChoice.deleteAndFavorite),
                child: const Text(CartStrings.deleteAndFavorite),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 44,
              child: OutlinedButton(
                key: const ValueKey('cart-delete-only'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: DooryColors.textPrimary,
                  side: const BorderSide(color: DooryColors.border),
                ),
                onPressed: () =>
                    Navigator.of(dialogContext).pop(CartDeleteChoice.delete),
                child: const Text(CartStrings.delete),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text(DooryStrings.cancel),
            ),
          ],
        ),
      ],
    ),
  );
}
