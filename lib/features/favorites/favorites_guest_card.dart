import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/l10n/favorites_strings.dart';
import '../../core/theme/doory_colors.dart';
import '../search/recommended_shelf.dart';

TextStyle _t(
  double size,
  FontWeight weight, [
  Color color = DooryColors.textPrimary,
]) => TextStyle(
  fontFamily: 'Cairo',
  fontSize: size,
  fontWeight: weight,
  color: color,
);

/// Trendyol's guest gradient (sampled from capture 60; no token matches).
abstract final class FavoritesGuestColors {
  static const start = Color(0xFFFDEAEC);
  static const middle = Color(0xFFEEF0FD);
  static const end = Color(0xFFFFE5CA);
}

/// «سجّل الدخول للحصول على تجربة أفضل!»: shown when the shopper is signed
/// out and nothing is saved anywhere.
// BACKEND: MISSING merge of local favorites into the account («مفضلاتك على كل أجهزتك»)
class FavoritesGuestCard extends StatelessWidget {
  const FavoritesGuestCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('fav-guest-card'),
      margin: const EdgeInsetsDirectional.all(16),
      constraints: const BoxConstraints(minHeight: 256),
      padding: const EdgeInsetsDirectional.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        gradient: const LinearGradient(
          begin: AlignmentDirectional.centerStart,
          end: AlignmentDirectional.centerEnd,
          colors: [
            FavoritesGuestColors.start,
            FavoritesGuestColors.middle,
            FavoritesGuestColors.end,
          ],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 65,
            height: 65,
            decoration: const BoxDecoration(
              color: DooryColors.surface,
              shape: BoxShape.circle,
            ),
            child: const Stack(
              alignment: Alignment.center,
              children: [
                Icon(
                  Icons.favorite_border,
                  size: 34,
                  color: DooryColors.textSecondary,
                ),
                PositionedDirectional(
                  bottom: 4,
                  end: 6,
                  child: Icon(
                    Icons.touch_app,
                    size: 22,
                    color: DooryColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(
            FavoritesStrings.guestTitle,
            textAlign: TextAlign.center,
            style: _t(16, FontWeight.w700),
          ),
          const SizedBox(height: 16),
          const Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _Benefit(
                  icon: Icons.notifications,
                  color: DooryColors.primary,
                  label: FavoritesStrings.guestTrack,
                ),
              ),
              Expanded(
                child: _Benefit(
                  icon: Icons.trending_down,
                  color: DooryColors.danger,
                  label: FavoritesStrings.guestDrops,
                ),
              ),
              Expanded(
                child: _Benefit(
                  icon: Icons.devices,
                  color: DooryColors.textSecondary,
                  label: FavoritesStrings.guestDevices,
                  unsupported: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 40,
            child: FilledButton(
              key: const ValueKey('fav-guest-login'),
              style: FilledButton.styleFrom(
                backgroundColor: DooryColors.primary,
                minimumSize: const Size.fromHeight(40),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              onPressed: () => context.push('/login?next=/favorites'),
              child: Text(
                FavoritesStrings.login,
                style: _t(14, FontWeight.w700, DooryColors.textOnStrong),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Benefit extends StatelessWidget {
  const _Benefit({
    required this.icon,
    required this.color,
    required this.label,
    this.unsupported = false,
  });

  final IconData icon;
  final Color color;
  final String label;
  final bool unsupported;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(height: 4),
        Text(
          label,
          maxLines: 2,
          textAlign: TextAlign.center,
          overflow: TextOverflow.ellipsis,
          style: _t(12, FontWeight.w600),
        ),
        if (unsupported) const UnsupportedTag(),
      ],
    );
  }
}
