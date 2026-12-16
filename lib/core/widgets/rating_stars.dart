import 'package:material_ui/material_ui.dart';

/// How much of star [index] (0-based, 0..4) to fill for an average [rating]:
/// the real fraction, never rounded (MD-65). 4.7 fills four stars and 0.7 of
/// the fifth; 3.5 fills three and a half. Null or NaN fills none.
double starFill(num? rating, int index) {
  if (rating == null || rating.isNaN) return 0;
  return (rating - index).clamp(0, 1).toDouble();
}

/// Five stars filled to the exact [rating] (MD-65), shared by every product
/// rating average: PDP and reviews-sheet summaries, product cards, favorites,
/// alerts and history rows, and the store rating summary.
///
/// Each star is an empty [emptyIcon] (or [icon]) with the filled [icon]
/// clipped to [starFill] on top. The clip starts from the start edge, so in
/// Arabic (RTL) the fill grows from the right. Whole review ratings (ints)
/// draw whole stars through the same widget.
class RatingStars extends StatelessWidget {
  const RatingStars({
    required this.rating,
    required this.filledColor,
    required this.emptyColor,
    this.size = 18,
    this.icon = Icons.star_rounded,
    this.emptyIcon,
    super.key,
  });

  final num? rating;
  final Color filledColor;
  final Color emptyColor;
  final double size;
  final IconData icon;
  final IconData? emptyIcon;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 5; i++)
          SizedBox.square(
            dimension: size,
            child: Stack(
              children: [
                Icon(emptyIcon ?? icon, size: size, color: emptyColor),
                ClipRect(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    widthFactor: starFill(rating, i),
                    child: Icon(icon, size: size, color: filledColor),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
