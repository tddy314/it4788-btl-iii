import 'package:flutter/material.dart';

const ratingGold = Color(0xffefad26);

class RatingStars extends StatelessWidget {
  const RatingStars(this.score, {super.key, this.size = 20});
  final double score, size;
  @override
  Widget build(BuildContext context) => Semantics(
    label: '${score.toStringAsFixed(1)} trên 4 sao',
    excludeSemantics: true,
    child: Wrap(
      children: [
        for (int i = 0; i < 4; i++)
          SizedBox.square(
            dimension: size,
            child: Stack(
              children: [
                Icon(
                  Icons.star_rounded,
                  size: size,
                  color: Theme.of(context).colorScheme.onSurface
                      .withValues(alpha: 0.18),
                ),
                ClipRect(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    widthFactor: (score - i).clamp(0.0, 1.0),
                    child: Icon(
                      Icons.star_rounded,
                      size: size,
                      color: ratingGold,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}
