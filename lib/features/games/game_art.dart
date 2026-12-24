import 'package:flutter/material.dart';

enum GameArt { flame, print, sheets, trophy }

/// Each quadrant is one piece of artwork. All labels and actions are live widgets.
class GameArtwork extends StatelessWidget {
  const GameArtwork(this.art, {super.key, this.size = 64});
  final GameArt art;
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: ClipRect(
      child: OverflowBox(
        alignment: [
          Alignment.topLeft,
          Alignment.topRight,
          Alignment.bottomLeft,
          Alignment.bottomRight,
        ][art.index],
        minWidth: size * 2,
        maxWidth: size * 2,
        minHeight: size * 2,
        maxHeight: size * 2,
        child: Image.asset(
          'assets/games/art.png',
          fit: BoxFit.fill,
          excludeFromSemantics: true,
        ),
      ),
    ),
  );
}

class ChallengePanel extends StatelessWidget {
  const ChallengePanel({
    super.key,
    required this.title,
    required this.caption,
    required this.art,
    this.onTap,
    this.active = false,
  });
  final String title, caption;
  final GameArt art;
  final VoidCallback? onTap;
  final bool active;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final width = c.maxWidth;
      final radius = BorderRadius.circular(20);
      return Material(
        color: Colors.black,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: Stack(
          alignment: Alignment.centerLeft,
          children: [
            Positioned.fill(
              child: Align(
                alignment: Alignment.centerRight,
                child: OverflowBox(
                  alignment: Alignment.centerRight,
                  minHeight: width * (art == GameArt.trophy ? .29 : .71),
                  maxHeight: width * (art == GameArt.trophy ? .29 : .71),
                  minWidth: width * (art == GameArt.trophy ? .29 : .71),
                  maxWidth: width * (art == GameArt.trophy ? .29 : .71),
                  child: GameArtwork(
                    art,
                    size: width * (art == GameArt.trophy ? .29 : .71),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: radius,
                  border: Border.all(color: Colors.white38, width: .7),
                  gradient: const LinearGradient(
                    colors: [
                      Color(0xff0b0f13),
                      Color(0xff070a0e),
                      Color(0x00000000),
                    ],
                    stops: [0, .35, .64],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: onTap == null ? 70 : 104,
                  maxWidth: width * .64,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.circle,
                          size: 9,
                          color: active
                              ? const Color(0xff93eaff)
                              : Colors.white70,
                        ),
                        const SizedBox(width: 7),
                        Flexible(
                          child: Text(
                            caption,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      title,
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 23,
                        letterSpacing: -.7,
                        height: 1.2,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                        shadows: [Shadow(color: Colors.black, blurRadius: 8)],
                      ),
                    ),
                    if (onTap != null) ...[
                      const SizedBox(height: 14),
                      const CircleAvatar(
                        radius: 16,
                        backgroundColor: Colors.white,
                        child: Icon(
                          Icons.north_east,
                          size: 20,
                          color: Colors.black,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (onTap != null)
              Positioned.fill(
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: onTap!,
                    child: Semantics(button: true, label: title),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}
