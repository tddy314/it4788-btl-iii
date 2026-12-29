import 'package:it4788_btl/core/widgets/sqb_refresh.dart';

import 'game_art.dart';

import 'package:flutter/material.dart';

import '../question_bank/practice_catalog_view.dart';
import '../question_bank/question_models.dart';
import 'game_repository.dart';

enum RecordKind { history, ranking, reports }

class GameRecords extends StatefulWidget {
  const GameRecords(this.repo, this.kind, {super.key});
  final GameRepository repo;
  final RecordKind kind;
  @override
  State<GameRecords> createState() => _RecordState();
}

class _RecordState extends State<GameRecords> {
  final rows = <GameData>[];
  final seen = <int>{};
  bool busy = false;
  int? next;
  SubjectItem? subject;
  GameData? rank;
  String? error;
  GameRepository get repo => widget.repo;
  bool get alive => mounted && repo.active;
  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _hunt() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(title: const Text('Chọn bộ câu hỏi')),
          body: const SafeArea(child: PracticeCatalogView()),
        ),
      ),
    );
    if (alive) await _load();
  }

  Future<void> _load({bool more = false}) async {
    if (busy || !alive) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final cursor = more ? next : null;
      final reports = widget.kind == RecordKind.reports;
      final page = await repo.read(
        switch (widget.kind) {
          RecordKind.history => 'my-predictions',
          RecordKind.ranking => 'leaderboard',
          RecordKind.reports => 'error-reports/mine',
        },
        {
          if (reports) 'page': cursor ?? 0,
          if (!reports) 'after': ?cursor,
          if (widget.kind == RecordKind.ranking) ...{
            'period': subject == null ? 'SEMESTER' : 'SUBJECT',
            'subject_id': ?subject?.id,
          },
        },
      );
      if (!alive) return;
      final list = qbList(
        page[switch (widget.kind) {
          RecordKind.ranking => 'entries',
          RecordKind.history => 'contents',
          RecordKind.reports => 'items',
        }],
      ).map(qbObject).toList();
      final meta = reports ? page : qbObject(page['pagination'] ?? {});
      final hasMore = meta[reports ? 'has_more' : 'has_next'] == true;
      final after = hasMore
          ? (reports ? (cursor ?? 0) + 1 : qbRequiredInt(meta['after']))
          : null;
      if (!more) {
        rows.clear();
        seen.clear();
        rank = page['my_rank'] is Map ? qbObject(page['my_rank']) : null;
      }
      rows.addAll(list);
      next = after != null && seen.add(after) && list.isNotEmpty ? after : null;
    } catch (e) {
      error = gameError(e);
    } finally {
      if (alive) setState(() => busy = false);
    }
  }

  Future<void> _filter() async {
    if (busy) return;
    setState(() => busy = true);
    SubjectItem? choice;
    try {
      final subjects = await repo.bank.subjects();
      if (!mounted || !repo.active) return;
      final id = await showDialog<int>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Xếp hạng'),
          children: [
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, 0),
              child: const Text('Toàn học kỳ'),
            ),
            for (final s in subjects)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, s.id),
                child: Text(s.label),
              ),
          ],
        ),
      );
      if (id == null || !alive) return;
      choice = subjects.where((s) => s.id == id).firstOrNull;
    } catch (e) {
      error = gameError(e);
      return;
    } finally {
      if (alive) setState(() => busy = false);
    }
    setState(() {
      subject = choice;
      rows.clear();
      rank = null;
      next = null;
    });
    await _load();
  }

  @override
  Widget build(BuildContext context) => SqbRefresh(
    onRefresh: _load,
    child: ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.only(bottom: 104),
      itemCount: rows.length + 2,
      itemBuilder: (context, i) {
        if (i == 0) {
          return Column(
            children: [
              if (widget.kind == RecordKind.ranking)
                ListTile(
                  title: Text(subject?.label ?? 'Toàn học kỳ'),
                  trailing: const Icon(Icons.expand_more),
                  onTap: busy ? null : _filter,
                ),
              if (widget.kind == RecordKind.reports)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'Chọn một bộ câu hỏi để luyện tập. Nếu phát hiện lỗi, nhấn “Báo lỗi” dưới câu hỏi, mô tả vấn đề rồi gửi.',
                      ),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _hunt,
                        icon: const Icon(Icons.search),
                        label: const Text('Bắt đầu săn lỗi'),
                      ),
                    ],
                  ),
                ),
              if (rank != null || widget.kind != RecordKind.ranking)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                  child: switch (widget.kind) {
                    RecordKind.ranking => ChallengePanel(
                      caption: '${rank!['total_points'] ?? "—"} điểm',
                      title: rank!['rank'] == 0
                          ? 'Bạn chưa có hạng'
                          : 'Hạng của bạn: ${rank!['rank'] ?? "—"}',
                      art: GameArt.trophy,
                    ),
                    RecordKind.history => const ChallengePanel(
                      caption: 'Lịch sử',
                      title: 'Lượt dự đoán',
                      art: GameArt.sheets,
                    ),
                    RecordKind.reports => const ChallengePanel(
                      caption: 'Thợ săn lỗi',
                      title: 'Phiếu đã gửi',
                      art: GameArt.print,
                    ),
                  },
                ),
              if (widget.kind == RecordKind.reports)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Phiếu đã xử lý không đồng nghĩa với được cộng điểm.',
                  ),
                ),
            ],
          );
        }
        if (i > rows.length) {
          return Column(
            children: [
              if (busy)
                const Text('Đang tải…')
              else if (error != null) ...[
                Text(error!),
                TextButton(onPressed: _load, child: const Text('Tải lại')),
              ] else if (next != null)
                TextButton(
                  onPressed: () => _load(more: true),
                  child: const Text('Xem thêm'),
                )
              else if (rows.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Text('Chưa có dữ liệu'),
                ),
            ],
          );
        }
        final r = rows[i - 1];
        switch (widget.kind) {
          case RecordKind.ranking:
            return ListTile(
              selected: r['is_current_user'] == true,
              leading: Text('#${r['rank']}'),
              title: Text(r['full_name'] ?? 'Thành viên'),
              subtitle: Text('${r['total_points'] ?? "—"} điểm'),
            );
          case RecordKind.reports:
            return ListTile(
              title: Text(r['subject_name'] ?? 'Câu hỏi'),
              subtitle: Text(
                '${r['content'] ?? ""}\n${r['description'] ?? ""}\n${r['reviewed'] == true ? "Đã xử lý" : "Chờ xử lý"}',
              ),
            );
          case RecordKind.history:
            final date = DateTime.tryParse('${r['created_at']}');
            final actual = r['actual_data'] is Map
                ? qbObject(r['actual_data'])
                : <String, dynamic>{};
            final prediction = r['prediction_data'] is Map
                ? qbObject(r['prediction_data'])
                : <String, dynamic>{};
            return ListTile(
              leading: Icon(
                r['status'] == 'PENDING'
                    ? Icons.schedule_rounded
                    : Icons.task_alt_rounded,
                color: Theme.of(context).colorScheme.secondary,
              ),
              title: Text(gameName(r['game_type'])),
              subtitle: Text(
                [
                  if (date != null) qbFormatDate(date),
                  gameResult(r),
                  for (final e in const {
                    'predicted_count': 'Số sinh viên',
                    'predicted_bank_size': 'Số câu',
                    'predicted_llm_count': 'AI',
                    'predicted_human_count': 'Tự làm',
                    'predictedCount': 'Số sinh viên',
                    'predictedBankSize': 'Số câu',
                    'predictedLlmCount': 'AI',
                    'predictedHumanCount': 'Tự làm',
                  }.entries)
                    if (prediction[e.key] != null)
                      '${e.value}: ${prediction[e.key]}',
                  if (actual['matchedQuestions'] != null)
                    'Khớp: ${actual['matchedQuestions']} · Không khớp: ${actual['nonMatchingQuestions'] ?? "—"}',
                  for (final q
                      in (actual['questionEvaluations'] is List
                              ? actual['questionEvaluations'] as List
                              : const [])
                          .whereType<Map>())
                    'Câu ${q['displayOrder'] ?? q['questionCode']}: ${q['declaredConfidence'] ?? "—"} · Trung bình ${q['averageRating'] ?? "—"}',
                ].join('\n'),
              ),
            );
        }
      },
    ),
  );
}
