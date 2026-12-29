import '../../app/app_shell.dart';
import '../../core/widgets/app_glass_surface.dart';
import '../games/games_screen.dart';
import '../posts/posts_list_screen.dart';

import 'package:flutter/material.dart';

import 'my_submissions_view.dart';
import 'practice_catalog_view.dart';

/// Nội dung tab "Ngân hàng": đề xuất, luyện tập và video bài giảng.
class QuestionBankTab extends StatelessWidget {
  const QuestionBankTab({super.key, this.openCatalog = false});
  final bool openCatalog;

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 3,
    initialIndex: openCatalog ? 1 : 0,
    child: Column(
      children: [
        Material(
          color: Theme.of(context).colorScheme.surface,
          child: Row(
            children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (context, box) {
                    final scroll =
                        box.maxWidth < 255 ||
                        MediaQuery.textScalerOf(context).scale(14) > 17;
                    return TabBar(
                      isScrollable: scroll,
                      tabAlignment: scroll
                          ? TabAlignment.start
                          : TabAlignment.fill,
                      labelStyle: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                      dividerColor: Colors.transparent,
                      indicatorSize: TabBarIndicatorSize.tab,
                      indicatorPadding: const EdgeInsets.symmetric(
                        horizontal: 2,
                        vertical: 3,
                      ),
                      indicator: const BoxDecoration(
                        color: Color(0x2682cfff),
                        border: Border.fromBorderSide(
                          BorderSide(color: Color(0x6082cfff)),
                        ),
                        borderRadius: BorderRadius.all(Radius.circular(24)),
                      ),
                      labelPadding: const EdgeInsets.symmetric(horizontal: 5),
                      tabs: [
                        for (final title in [
                          'Đề xuất của tôi',
                          'Luyện tập',
                          'Video bài giảng',
                        ])
                          Tab(
                            height: 54,
                            child: Text(
                              title,
                              textAlign: TextAlign.center,
                              maxLines: scroll ? 1 : 2,
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ),
              GlassAction(
                tooltip: 'Trò chơi',
                onPressed: () => openGames(context),
                icon: const Icon(Icons.sports_esports_outlined),
              ),
              const SizedBox(width: 8),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            physics: AppShell.nestedTabPhysics(context),
            children: const [
              MySubmissionsView(),
              PracticeCatalogView(),
              PostsListScreen(videos: true, embedded: true),
            ],
          ),
        ),
      ],
    ),
  );
}
