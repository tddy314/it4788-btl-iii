import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

/// Ảnh đã cache có thể xem lại offline; ảnh chưa tải có fallback rõ ràng.
class AppNetworkImage extends StatelessWidget {
  const AppNetworkImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.semanticLabel,
    this.memCacheWidth,
    this.fallback,
  });
  final String? url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final String? semanticLabel;
  final int? memCacheWidth;
  final Widget? fallback;
  @override
  Widget build(BuildContext context) {
    final placeholder = SizedBox(
      width: width,
      height: height,
      child: Center(
        child: fallback ?? const Icon(Icons.image_not_supported_outlined),
      ),
    );
    if (url == null || url!.trim().isEmpty) return placeholder;
    return Semantics(
      label: semanticLabel,
      image: true,
      child: CachedNetworkImage(
        imageUrl: url!,
        width: width,
        height: height,
        fit: fit,
        memCacheWidth: memCacheWidth,
        fadeInDuration: Duration.zero,
        fadeOutDuration: Duration.zero,
        placeholder: (_, _) => SizedBox(
          width: width,
          height: height,
          child: ColoredBox(
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            child: Icon(
              Icons.image_outlined,
              color: Theme.of(context).colorScheme.outline,
            ),
          ),
        ),
        errorWidget: (_, _, _) => placeholder,
      ),
    );
  }
}

class AppAvatar extends StatelessWidget {
  const AppAvatar({super.key, this.imageUrl, this.name = '', this.size = 44});
  final String? imageUrl;
  final String name;
  final double size;
  @override
  Widget build(BuildContext context) => Semantics(
    label: name,
    image: true,
    child: ClipOval(
      child:
          const {
            'hệ thống',
            'system',
            'sqb',
          }.contains(name.trim().toLowerCase())
          ? Container(
              width: size,
              height: size,
              alignment: Alignment.center,
              color: const Color(0xffbceaff),
              child: Text(
                'SQB',
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontSize: size * .32,
                  color: const Color(0xff102335),
                  fontWeight: FontWeight.bold,
                ),
              ),
            )
          : imageUrl == null || imageUrl!.isEmpty
          ? SizedBox(
              width: size,
              height: size,
              child: ColoredBox(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                child: Center(
                  child: name.trim().isEmpty
                      ? const Icon(Icons.person_outline)
                      : Text(
                          _initials(name),
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(
                            fontSize: size * .33,
                            fontWeight: FontWeight.w700,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                        ),
                ),
              ),
            )
          : AppNetworkImage(
              url: imageUrl,
              width: size,
              height: size,
              memCacheWidth: (size * MediaQuery.devicePixelRatioOf(context))
                  .round()
                  .clamp(1, 512),
            ),
    ),
  );

  static String _initials(String value) {
    final parts = value.trim().split(RegExp(r'\s+'));
    return [
      parts.first,
      if (parts.length > 1) parts.last,
    ].map((part) => part.characters.first.toUpperCase()).join();
  }
}
