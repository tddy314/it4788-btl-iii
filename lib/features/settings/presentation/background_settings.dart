import 'package:flutter/material.dart';

import '../../../app/theme/feed_background.dart';

class BackgroundSettings extends StatelessWidget {
  const BackgroundSettings(this.controller, {super.key});
  final FeedBackgroundController controller;

  Future<void> _save(
    BuildContext context,
    bool enabled,
    FeedBackground item,
  ) async {
    final saved = await controller.save(enabled, item);
    if (!saved && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chưa lưu được ảnh nền. Hãy thử lại.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) => Column(
      children: [
        SwitchListTile(
          secondary: const Icon(Icons.wallpaper_rounded),
          title: const Text('Ảnh nền bảng tin'),
          value: controller.enabled,
          onChanged: controller.busy
              ? null
              : (value) => _save(context, value, controller.choice),
        ),
        if (controller.enabled)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final item in FeedBackground.values)
                  Expanded(
                    child: Semantics(
                      selected: controller.choice == item,
                      button: true,
                      child: InkWell(
                        onTap: controller.busy
                            ? null
                            : () => _save(context, true, item),
                        child: Padding(
                          padding: const EdgeInsets.all(4),
                          child: Column(
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: Stack(
                                  children: [
                                    Image.asset(
                                      item.asset,
                                      width: double.infinity,
                                      height: 60,
                                      alignment: item.alignment,
                                      fit: BoxFit.cover,
                                      cacheWidth: 480,
                                      excludeFromSemantics: true,
                                    ),
                                    if (controller.choice == item)
                                      const Positioned(
                                        right: 4,
                                        top: 4,
                                        child: CircleAvatar(
                                          radius: 11,
                                          backgroundColor: Colors.white,
                                          child: Icon(
                                            Icons.check,
                                            color: Colors.black,
                                            size: 17,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(
                                item.label,
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.labelMedium,
                              ),
                            ],
                          ),
                        ),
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
