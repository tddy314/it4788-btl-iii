import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../../app/app_scope.dart';
import '../../core/errors/app_failure.dart';
import '../../core/widgets/app_network_image.dart';
import '../../core/widgets/app_states.dart';

class BadgesScreen extends StatefulWidget {
  const BadgesScreen.collection({super.key, this.userId, this.preview = false})
    : badgeId = null,
      catalog = false;

  const BadgesScreen.catalog({super.key})
    : preview = false,
      userId = null,
      badgeId = null,
      catalog = true;

  const BadgesScreen.detail({super.key, required int this.badgeId})
    : preview = false,
      userId = null,
      catalog = false;

  final String? userId;
  final int? badgeId;
  final bool catalog, preview;

  @override
  State<BadgesScreen> createState() => _BadgesScreenState();
}

class _BadgesScreenState extends State<BadgesScreen> {
  final _cancel = CancelToken();
  Future<List<_Badge>>? _badges;

  Future<List<_Badge>> _fetch() {
    final api = AppScope.of(context).api;
    final badgeId = widget.badgeId;
    final userId = widget.userId;
    if (badgeId != null) {
      return api.get(
        'badges/$badgeId',
        cancelToken: _cancel,
        decode: (data) {
          final badge = _Badge.fromJson(data);
          if (badge.id != badgeId) throw AppFailure.invalidData;
          return [badge];
        },
      );
    }
    return api.get(
      widget.catalog
          ? 'badges'
          : userId == null
          ? 'badges/me'
          : 'badges/users/${Uri.encodeComponent(userId)}',
      cancelToken: _cancel,
      decode: (data) {
        if (data is! List) throw AppFailure.invalidData;
        return data.map(_Badge.fromJson).toList();
      },
    );
  }

  @override
  void dispose() {
    _cancel.cancel();
    super.dispose();
  }

  void _open(BadgesScreen screen) {
    Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
  }

  @override
  Widget build(BuildContext context) => widget.preview
      ? FutureBuilder<List<_Badge>>(
          future: _badges ??= _fetch(),
          builder: (context, snapshot) {
            final badges = snapshot.data;
            if (badges == null || badges.isEmpty) {
              return const SizedBox.shrink();
            }
            final accent = Theme.of(context).colorScheme.secondary;
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (final badge in badges.take(3))
                    Tooltip(
                      message: badge.name,
                      child: IconButton(
                        onPressed: () =>
                            _open(BadgesScreen.detail(badgeId: badge.id)),
                        icon: Container(
                          width: 54,
                          height: 54,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: accent.withValues(alpha: .5),
                            ),
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                accent.withValues(alpha: .35),
                                accent.withValues(alpha: .03),
                                accent.withValues(alpha: .22),
                              ],
                            ),
                          ),
                          child: badge.iconUrl == null
                              ? Icon(
                                  Icons.workspace_premium_rounded,
                                  size: 32,
                                  color: accent,
                                )
                              : AppNetworkImage(
                                  url: badge.iconUrl,
                                  fallback: Icon(
                                    Icons.workspace_premium_rounded,
                                    color: accent,
                                    size: 32,
                                  ),
                                  width: 36,
                                  height: 36,
                                  fit: BoxFit.contain,
                                ),
                        ),
                      ),
                    ),
                ],
              ),
            );
          },
        )
      : Scaffold(
          appBar: AppBar(
            title: Text(widget.catalog ? 'Danh mục huy hiệu' : 'Huy hiệu'),
            actions: [
              if (!widget.catalog && widget.badgeId == null)
                IconButton(
                  tooltip: 'Danh mục huy hiệu',
                  onPressed: () => _open(const BadgesScreen.catalog()),
                  icon: const Icon(Icons.list_alt_outlined),
                ),
            ],
          ),
          body: SafeArea(
            child: FutureBuilder<List<_Badge>>(
              future: _badges ??= _fetch(),
              builder: (context, snapshot) {
                if (snapshot.connectionState != ConnectionState.done) {
                  return const AppLoadingState();
                }
                final badges = snapshot.data;
                if (badges == null) {
                  final error = snapshot.error;
                  return AppErrorState(
                    message: error is AppFailure
                        ? error.message
                        : 'Chưa tải được huy hiệu.',
                    onRetry: () => setState(() {
                      _badges = null;
                    }),
                  );
                }
                if (badges.isEmpty) {
                  return const AppEmptyState(title: 'Chưa có huy hiệu');
                }
                return ListView.separated(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  itemCount: badges.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final badge = badges[index];
                    final detail = widget.badgeId != null;
                    final localizations = MaterialLocalizations.of(context);
                    return ListTile(
                      leading: badge.iconUrl == null
                          ? const Icon(
                              Icons.workspace_premium_rounded,
                              color: Color(0xFFE5AB39),
                            )
                          : AppNetworkImage(
                              url: badge.iconUrl,
                              fallback: const Icon(
                                Icons.workspace_premium_rounded,
                                color: Color(0xFFE5AB39),
                                size: 32,
                              ),
                              width: 36,
                              height: 36,
                              fit: BoxFit.contain,
                            ),
                      title: Text(badge.name),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (badge.tier case final String tier)
                            Text('Hạng $tier'),
                          if (badge.description.isNotEmpty)
                            Text(badge.description),
                          if (badge.earnedAt case final DateTime date)
                            Text(
                              'Đạt ngày ${localizations.formatCompactDate(date.toLocal())}',
                            ),
                          if (!badge.active) const Text('Đã ngừng trao'),
                          if (detail)
                            if (badge.totalEarned case final int count)
                              Text('$count người đã đạt'),
                          if (detail && badge.criteria != null)
                            Text(badge.criteria!),
                        ],
                      ),
                      trailing: detail ? null : const Icon(Icons.chevron_right),
                      onTap: detail
                          ? null
                          : () => _open(BadgesScreen.detail(badgeId: badge.id)),
                    );
                  },
                );
              },
            ),
          ),
        );
}

class _Badge {
  const _Badge({
    required this.id,
    required this.name,
    required this.description,
    required this.active,
    this.tier,
    this.iconUrl,
    this.earnedAt,
    this.totalEarned,
    this.criteria,
  });

  final int id;
  final String name;
  final String description;
  final bool active;
  final String? tier;
  final String? iconUrl;
  final DateTime? earnedAt;
  final int? totalEarned;
  final String? criteria;

  factory _Badge.fromJson(Object? data) {
    if (data is! Map<String, dynamic>) throw AppFailure.invalidData;
    final id = data['badge_id'];
    final name = data['name'];
    if (id is! int || id <= 0 || name is! String || name.trim().isEmpty) {
      throw AppFailure.invalidData;
    }
    return _Badge(
      id: id,
      name: name,
      description: data['description'] as String? ?? '',
      active: data['active'] != false,
      tier: const {
        'BRONZE': 'Đồng',
        'SILVER': 'Bạc',
        'GOLD': 'Vàng',
        'PLATINUM': 'Bạch kim',
      }[data['badge_tier']],
      iconUrl: data['icon_url'] as String?,
      earnedAt: DateTime.tryParse(data['earned_at']?.toString() ?? ''),
      totalEarned: data['total_earned_users'] as int?,
      criteria: _criteria(data['criteria'], data['badge_trigger_event']),
    );
  }

  static String? _criteria(Object? data, Object? trigger) => switch (data) {
    {'type': 'STREAK', 'streak_days': final int days} =>
      'Điểm danh $days ngày liên tiếp',
    {
      'type': 'SUBJECT_MASTERY',
      'approved_questions_count': final int count,
      'subject_code': final String subject,
    } =>
      '$count câu hỏi được duyệt trong môn $subject',
    {
      'type': 'LEADERBOARD_RANK',
      'target_rank': final int rank,
      'period': final String period,
    }
        when period == 'SUBJECT' || period == 'SEMESTER' =>
      'Top $rank theo ${period == 'SUBJECT' ? 'môn học' : 'học kỳ'}',
    {'type': 'MANUAL_GRANT', 'description': final String description}
        when description.isNotEmpty =>
      description,
    {'type': 'MANUAL_GRANT'} => 'Trao theo quyết định của quản trị viên',
    {'type': 'COUNTER_THRESHOLD', 'threshold': final int count} =>
      switch (trigger) {
        'APPROVED_QUESTIONS' => '$count câu hỏi được duyệt',
        'PROPOSED_QUESTIONS' => '$count câu hỏi đã đề xuất',
        'REVIEWED_SESSIONS' => '$count phiên đã duyệt',
        'ACCEPTED_FRIENDS' => '$count bạn bè',
        'PUBLIC_POINTS' => '$count điểm công khai',
        _ => null,
      },
    _ => null,
  };
}
