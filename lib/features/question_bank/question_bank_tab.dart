import '../../app/app_shell.dart';
import '../../core/widgets/app_glass_surface.dart';
import '../games/games_screen.dart';

import 'package:flutter/material.dart';

import 'my_submissions_view.dart';
import 'practice_catalog_view.dart';

/// Nội dung tab "Ngân hàng": đề xuất của tôi và kho luyện tập.
class QuestionBankTab extends StatelessWidget {
  const QuestionBankTab({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 2,
    child: Column(
      children: [
        Material(
          color: Theme.of(context).colorScheme.surface,
          child: Row(
            children: [
              const Expanded(
                child: TabBar(
                  dividerColor: Colors.transparent,
                  indicatorSize: TabBarIndicatorSize.tab,
                  indicatorPadding: EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  indicator: BoxDecoration(
                    color: Color(0x2682cfff),
                    border: Border.fromBorderSide(
                      BorderSide(color: Color(0x6082cfff)),
                    ),
                    borderRadius: BorderRadius.all(Radius.circular(24)),
                  ),
                  labelPadding: EdgeInsets.symmetric(horizontal: 6),
                  tabs: [
                    Tab(text: 'Đề xuất của tôi'),
                    Tab(text: 'Luyện tập'),
                  ],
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
            children: const [MySubmissionsView(), PracticeCatalogView()],
          ),
        ),
      ],
    ),
  );
}
