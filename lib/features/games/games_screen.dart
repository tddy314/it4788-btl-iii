import 'package:it4788_btl/core/widgets/sqb_refresh.dart';

import '../../core/widgets/app_glass_surface.dart';
import 'game_art.dart';

import 'package:flutter/material.dart';

import '../../app/app_scope.dart';
import '../question_bank/question_models.dart';
import '../question_bank/question_bank_routes.dart';
import 'game_repository.dart';
import 'prediction_screen.dart';
import 'game_records.dart';

void openGames(BuildContext context) {
  final repo = GameRepository(AppScope.of(context));
  Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => GamesScreen(repo)));
}

class GamesScreen extends StatefulWidget {
  const GamesScreen(this.repo, {super.key});
  final GameRepository repo;
  @override
  State<GamesScreen> createState() => _GamesState();
}

class _GamesState extends State<GamesScreen> {
  GameRepository get repo => widget.repo;
  bool allowed = false, busy = false, checking = false;
  String? error;
  GameData? status;
  String? reward;
  bool get alive => mounted && repo.active;
  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    if (busy || !alive) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      if (!allowed) {
        await repo.student();
        if (!alive) return;
        allowed = true;
      }
      _availability();
      status = await repo.checkStatus();
      if (status?['has_checked_in_today'] != true) reward = null;
    } catch (e) {
      error = gameError(e);
      status = null;
    } finally {
      if (alive) setState(() => busy = false);
    }
  }

  Future<void> _checkIn() async {
    if (busy || status?['has_checked_in_today'] != false) return;
    setState(() {
      busy = true;
      checking = true;
      error = null;
    });
    try {
      final latest = await repo.checkStatus();
      if (!alive) return;
      if (latest['has_checked_in_today'] == true) {
        status = latest;
        return;
      }
      final r = await repo.checkIn();
      status = {
        ...latest,
        'current_streak': r['current_streak'],
        'has_checked_in_today': true,
        'today': r['check_in_date'] ?? latest['today'],
        'last_check_in_date': r['check_in_date'] ?? latest['today'],
      };
      reward = [
        if (r['coin_earned'] != null) '+${r['coin_earned']} xu',
        if (r['current_coin_balance'] != null)
          'Số dư ${r['current_coin_balance']} xu',
      ].join(' · ');
    } catch (e) {
      status = null;
      error = gameError(e);
      if (alive) {
        try {
          status = await repo.checkStatus();
          if (status?['has_checked_in_today'] == true) error = null;
        } catch (_) {}
      }
    } finally {
      if (alive) {
        setState(() {
          busy = false;
          checking = false;
        });
      }
    }
  }

  Widget retry() => Column(
    children: [
      Text(error ?? 'Đang tải…'),
      if (!busy) TextButton(onPressed: _refresh, child: const Text('Tải lại')),
    ],
  );

  bool open = false;

  Future<void> _availability() async {
    try {
      final session = await repo.read('prediction/active-session');
      final start = DateTime.tryParse('${session['start_time']}');
      final end = DateTime.tryParse('${session['end_time']}');
      final now = DateTime.now();
      if (alive) {
        setState(
          () => open =
              start != null &&
              end != null &&
              !now.isBefore(start) &&
              now.isBefore(end),
        );
      }
    } catch (_) {
      if (alive) setState(() => open = false);
    }
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
    length: 3,
    child: Scaffold(
      backgroundColor: Theme.of(context).brightness == Brightness.dark
          ? Colors.black
          : null,
      body: SafeArea(
        child: Builder(
          builder: (ctx) {
            final tabs = DefaultTabController.of(ctx);
            return ListenableBuilder(
              listenable: tabs,
              builder: (context, _) {
                final bar = _toolbar(tabs);
                if (!allowed) {
                  return Column(
                    children: [
                      bar,
                      Expanded(child: Center(child: retry())),
                    ],
                  );
                }
                if (tabs.index == 0) return _discover(bar);
                return Column(
                  children: [
                    bar,
                    Expanded(
                      child: GameRecords(
                        repo,
                        tabs.index == 1
                            ? RecordKind.history
                            : RecordKind.ranking,
                        key: ValueKey(tabs.index),
                      ),
                    ),
                  ],
                );
              },
            );
          },
        ),
      ),
    ),
  );

  Widget _toolbar(TabController tabs) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    Widget circle(IconData icon, String label, VoidCallback onTap) =>
        GlassAction(tooltip: label, icon: Icon(icon), onPressed: onTap);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 9),
          child: Row(
            children: [
              circle(
                Icons.arrow_back_rounded,
                'Quay lại',
                () => Navigator.maybePop(context),
              ),
              const Expanded(
                child: Center(
                  child: Text(
                    'Trò chơi',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontWeight: FontWeight.w800,
                      letterSpacing: -.8,
                      fontSize: 24,
                    ),
                  ),
                ),
              ),
              if (allowed)
                circle(
                  Icons.emoji_events_outlined,
                  'Mở xếp hạng',
                  () => tabs.animateTo(2),
                )
              else
                const SizedBox(width: 48),
            ],
          ),
        ),
        if (allowed)
          Align(
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: 1,
              child: TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                dividerHeight: 0,
                padding: const EdgeInsets.only(left: 7),
                labelPadding: const EdgeInsets.symmetric(horizontal: 12),
                labelStyle: const TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
                unselectedLabelStyle: const TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
                unselectedLabelColor: dark ? Colors.white70 : Colors.black54,
                tabs: const [
                  Tab(text: 'Khám phá'),
                  Tab(text: 'Lịch sử'),
                  Tab(text: 'Xếp hạng'),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _hero(Widget bar) {
    final checked = status?['has_checked_in_today'] == true;
    final streak = qbIntOrNull(status?['current_streak']);

    return Column(
      children: [
        bar,
        if (status != null)
          LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth.clamp(0.0, 520.0);
              final light = Theme.of(context).brightness == Brightness.light;
              return Center(
                child: SizedBox(
                  width: w,
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: light ? 12 : 0,
                      vertical: light ? 10 : 0,
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(light ? 24 : 0),
                      child: ColoredBox(
                        color: Colors.black,
                        child: Stack(
                          children: [
                            Positioned.fill(
                              left: w * .44,
                              child: ClipRect(
                                key: const ValueKey("streak-art"),
                                child: Align(
                                  alignment: Alignment.center,
                                  child: OverflowBox(
                                    minWidth: 0,
                                    maxWidth: double.infinity,
                                    minHeight: 0,
                                    maxHeight: double.infinity,
                                    child: ShaderMask(
                                      blendMode: BlendMode.dstIn,
                                      shaderCallback: (bounds) =>
                                          const LinearGradient(
                                            begin: Alignment.topCenter,
                                            end: Alignment.bottomCenter,
                                            colors: [
                                              Colors.white,
                                              Colors.white,
                                              Colors.transparent,
                                            ],
                                            stops: [0, .93, 1],
                                          ).createShader(bounds),
                                      child: GameArtwork(
                                        GameArt.flame,
                                        size: w * .61,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            DefaultTextStyle.merge(
                              style: const TextStyle(color: Colors.white),
                              child: ConstrainedBox(
                                constraints: BoxConstraints(minHeight: w * .63),
                                child: Padding(
                                  padding: EdgeInsets.only(
                                    left: w * .042,
                                    bottom: 14,
                                    top: 10,
                                  ),
                                  child: SizedBox(
                                    width: w * .37,
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        SizedBox(
                                          height: w * .30,
                                          child: FittedBox(
                                            fit: BoxFit.contain,
                                            alignment: Alignment.centerLeft,
                                            child: Padding(
                                              padding: const EdgeInsets.only(
                                                right: 12,
                                              ),
                                              child: Text(
                                                '$streak'.padLeft(2, '0'),
                                                style: const TextStyle(
                                                  fontFamily: 'BodoniModa',
                                                  fontStyle: FontStyle.italic,
                                                  fontSize: 138,
                                                  height: 1,
                                                  letterSpacing: -9,
                                                  fontVariations: [
                                                    FontVariation('opsz', 24),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                        Text(
                                          'ngày liên tiếp',
                                          style: TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: w * .039,
                                            fontWeight: FontWeight.w500,
                                            letterSpacing: -.3,
                                          ),
                                        ),
                                        const SizedBox(height: 12),
                                        FilledButton(
                                          onPressed: checked || busy
                                              ? null
                                              : _checkIn,
                                          style: FilledButton.styleFrom(
                                            minimumSize: const Size(0, 38),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 8,
                                            ),
                                            shape: const StadiumBorder(),
                                            backgroundColor: const Color(
                                              0xffa9e8ff,
                                            ),
                                            foregroundColor: Colors.black,
                                            disabledBackgroundColor:
                                                const Color(0xff193440),
                                            disabledForegroundColor:
                                                const Color(0xffb9edff),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Flexible(
                                                child: Text(
                                                  checked
                                                      ? 'Đã điểm danh'
                                                      : checking
                                                      ? 'Đang gửi…'
                                                      : 'Điểm danh',
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w800,
                                                    fontSize: 13,
                                                  ),
                                                ),
                                              ),
                                              if (!checked && !busy)
                                                const Icon(
                                                  Icons.north_east_rounded,
                                                  size: 17,
                                                ),
                                            ],
                                          ),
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
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }

  Widget _week(GameData data) {
    final today = DateTime.tryParse('${data['today']}T00:00:00Z');
    final last = DateTime.tryParse('${data['last_check_in_date']}T00:00:00Z');
    if (today == null) return const SizedBox.shrink();
    final count = qbIntOrNull(data['current_streak']) ?? 0;
    final theme = Theme.of(context);
    final accent = theme.colorScheme.secondary;
    return Row(
      children: List.generate(7, (i) {
        final date = today.add(Duration(days: i + 1 - today.weekday));
        final delta = last?.difference(date).inDays;
        final inStreak =
            delta != null &&
            delta >= 0 &&
            delta < count &&
            !date.isAfter(today);
        final current = date == today;
        return Expanded(
          child: Column(
            children: [
              Text(
                i == 6 ? 'CN' : 'T${i + 2}',
                style: theme.textTheme.labelMedium,
              ),
              const SizedBox(height: 6),
              Semantics(
                label: inStreak
                    ? 'Trong chuỗi điểm danh'
                    : current
                    ? 'Hôm nay'
                    : 'Ngoài chuỗi',
                child: Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      width: current ? 1.5 : 1,
                      color: current
                          ? accent
                          : inStreak
                          ? accent.withValues(alpha: .5)
                          : theme.colorScheme.onSurface.withValues(alpha: .3),
                    ),
                    gradient: inStreak
                        ? RadialGradient(
                            colors: [
                              accent.withValues(alpha: .12),
                              accent.withValues(alpha: .33),
                            ],
                          )
                        : null,
                  ),
                  child: inStreak
                      ? Icon(Icons.check_rounded, size: 18, color: accent)
                      : current
                      ? Icon(Icons.circle, size: 8, color: accent)
                      : null,
                ),
              ),
            ],
          ),
        );
      }),
    );
  }

  Widget _discover(Widget bar) {
    return SqbRefresh(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          _hero(bar),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (status != null) _week(status!),
                if (reward != null && reward!.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text(reward!, textAlign: TextAlign.center),
                  ),
                if (status == null || error != null) retry(),
                const SizedBox(height: 22),
                const Text(
                  'Thử thách',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w800,
                    fontSize: 24,
                    letterSpacing: -.7,
                  ),
                ),
                const SizedBox(height: 10),
                ChallengePanel(
                  title: 'Truy tìm AI',
                  caption: open ? 'Đang mở' : 'Thứ Bảy hằng tuần',
                  active: open,
                  art: GameArt.print,
                  onTap: () => play(Challenge.ai),
                ),
                const SizedBox(height: 6),
                tile(
                  Icons.groups_outlined,
                  'Dự đoán số bài nộp',
                  'Trước 22:00',
                  () => play(Challenge.participants),
                ),
                tile(
                  Icons.fact_check_outlined,
                  'Số câu được duyệt',
                  'Theo phiên đề xuất của bạn',
                  () => play(Challenge.approvals),
                ),
                tile(
                  Icons.layers_outlined,
                  'Quy mô ngân hàng',
                  'Dự đoán số câu cuối kỳ',
                  () => play(Challenge.size),
                ),
                tile(
                  Icons.star_outline,
                  'Mức độ yêu thích',
                  'Tự đánh giá từng câu khi tạo đề xuất',
                  () =>
                      Navigator.pushNamed(context, QuestionBankRoutes.compose),
                ),
                tile(
                  Icons.bug_report_outlined,
                  'Thợ săn lỗi',
                  'Báo lỗi khi luyện tập · Xem phiếu đã gửi',
                  () => Navigator.push(
                    context,
                    MaterialPageRoute<void>(
                      builder: (_) => Scaffold(
                        appBar: AppBar(title: const Text('Thợ săn lỗi')),
                        body: SafeArea(
                          child: GameRecords(repo, RecordKind.reports),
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

  Widget tile(IconData icon, String label, String note, VoidCallback action) =>
      ListTile(
        contentPadding: EdgeInsets.zero,
        minVerticalPadding: 10,
        leading: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: icon == Icons.groups_outlined
              ? const GameArtwork(GameArt.sheets, size: 56)
              : AppGlassSurface(
                  child: SizedBox.square(
                    dimension: 52,
                    child: Icon(
                      icon,
                      color: Theme.of(context).colorScheme.secondary,
                    ),
                  ),
                ),
        ),
        titleTextStyle: TextStyle(
          fontFamily: 'Inter',
          fontWeight: FontWeight.w700,
          fontSize: 16,
          color: Theme.of(context).colorScheme.onSurface,
        ),
        title: Text(label),
        subtitle: Text(note),
        trailing: const Icon(Icons.chevron_right),
        onTap: action,
      );
  void play(Challenge game) => Navigator.push(
    context,
    MaterialPageRoute<void>(builder: (_) => PredictionScreen(repo, game)),
  );
}
