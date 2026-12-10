import 'package:material_ui/material_ui.dart';

import '../l10n/pdp_strings.dart';
import '../theme/doory_colors.dart';

/// Verified-seller tick next to a store name (Trendyol style), shared by the
/// PDP seller row and the store page header. Red while it is a sample: the
/// API has no store verified flag yet.
// BACKEND: MISSING store verified flag on GET /products/{id} → store and
// GET /stores/{slug} (only brand_verified exists).
class VerifiedSellerBadge extends StatelessWidget {
  const VerifiedSellerBadge({
    required this.sample,
    this.neutral = false,
    this.iconKey = const ValueKey('pdp-seller-verified'),
    super.key,
  });

  final bool sample;

  /// A sample tick in grey instead of red (the product page, MD-33).
  final bool neutral;

  /// Key on the icon itself (tests find the tick by it).
  final Key iconKey;

  @override
  Widget build(BuildContext context) {
    final color = !sample
        ? DooryColors.primary
        : neutral
        ? DooryColors.textMuted
        : DooryColors.backendMissing;
    return Semantics(
      label: PdpStrings.verifiedSeller,
      child: Tooltip(
        message: PdpStrings.verifiedSeller,
        child: Icon(Icons.verified, key: iconKey, size: 16, color: color),
      ),
    );
  }
}
