import 'game_art.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/errors/app_failure.dart';
import '../../core/widgets/app_network_image.dart';
import '../question_bank/question_bank_routes.dart';
import '../question_bank/question_models.dart';
import 'game_repository.dart';

class PredictionScreen extends StatefulWidget {
  const PredictionScreen(this.repo, this.game, {super.key, this.sessionId});
  final GameRepository repo;
  final Challenge game;
  final int? sessionId;
  @override
  State<PredictionScreen> createState() => _PredictionState();
}

class _PredictionState extends State<PredictionScreen> {
  GameRepository get repo => widget.repo;
  Challenge get game => widget.game;
  final first = TextEditingController(), second = TextEditingController();
  final selected = <int>{};
  final choices = <int, String>{};
  final locked = <int, String>{};
  List<GameData> questions = [];
  int? target;
  int? next;
  int aiCount = 0, humanCount = 0;
  bool loading = false, sending = false, uncertain = false, done = false;
  String? error, keyName, aiNotice;
  DateTime? end;
  String? day;
  Future<void> writes = Future.value();
  bool get alive => mounted && repo.active;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    first.dispose();
    second.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    if (loading || sending || !alive) return;
    setState(() {
      loading = true;
      aiNotice = null;
      error = null;
    });
    try {
      repo.guard();
      if (!more) {
        choices.clear();
        locked.clear();
        next = null;
      }
      switch (game) {
        case Challenge.participants:
          day = vietnamDay(DateTime.now());
          for (final row in await repo.classes()) {
            final id = qbRequiredInt(row['course_class_id']);
            choices[id] = '${row['class_code']} · ${row['subject_name']}';
            if (row['already_predicted'] != false) {
              locked[id] = row['already_predicted'] == true
                  ? 'Đã dự đoán: ${row['predicted_count'] ?? '—'}'
                  : 'Chưa rõ trạng thái';
            }
          }
        case Challenge.size:
          for (final s in await repo.bank.subjects()) {
            choices[s.id] = s.label;
          }
        case Challenge.approvals:
          if (widget.sessionId != null) {
            await _choose(widget.sessionId!);
            return;
          }
          final page = await repo.bank.mySubmissions(
            status: SessionStatus.pending,
            after: next,
          );
          for (final s in page.items) {
            if (s.status == SessionStatus.pending) {
              choices[s.sessionId] = '${s.title} · ${s.subjectLabel}';
            }
          }
          next = page.hasNext && next != page.after ? page.after : null;
        case Challenge.ai:
          final data = await repo.read('prediction/active-session');
          aiNotice = aiSessionNotice(data);
          if (aiNotice != null) return;
          end = DateTime.parse(data['end_time']);
          questions = qbList(data['questions']).map(qbObject).toList();
          if (questions.length < 7 ||
              questions
                      .map((q) => qbRequiredInt(q['question_id']))
                      .toSet()
                      .length !=
                  questions.length) {
            throw AppFailure.invalidData;
          }
          await _choose(qbRequiredInt(data['session_id']));
          return;
      }
    } catch (e) {
      if (game == Challenge.ai && e is AppFailure && e.statusCode == 404) {
        aiNotice = 'Chưa có phiên Truy tìm AI đang mở.';
      } else {
        error = gameError(e);
      }
    } finally {
      if (alive) setState(() => loading = false);
    }
  }

  Future<void> _choose(int id) async {
    if (!alive || sending || target != null) return;
    setState(() {
      loading = true;
      aiNotice = null;
      error = null;
    });
    try {
      repo.guard();
      if (game == Challenge.approvals) {
        final detail = await repo.bank.submissionDetail(id);
        if (detail.sessionId != id ||
            detail.status != SessionStatus.pending ||
            detail.questions.isEmpty ||
            detail.questions.any((q) => q.source == null)) {
          throw const AppFailure(
            FailureKind.rejected,
            'Phiên không còn đủ điều kiện dự đoán.',
          );
        }
        aiCount = detail.questions
            .where((q) => q.source == QuestionSource.llm)
            .length;
        humanCount = detail.questions.length - aiCount;
        choices[id] = detail.title;
      }
      if (!alive) return;
      final name = 'game/${game.name}/$id/${day ?? ""}';
      final draft = await repo.draft(name);
      if (!alive) return;
      final played = await repo.submitted(game, id);
      if (!alive) return;
      if (played) {
        done = true;
        try {
          await repo.clear(name);
        } catch (_) {}
      } else {
        first.text = draft?['first']?.toString() ?? '';
        second.text = draft?['second']?.toString() ?? '';
        selected.addAll(
          questions
              .map((q) => qbRequiredInt(q['question_id']))
              .where(qbList(draft?['ids']).contains),
        );
        uncertain = draft?['sending'] == true;
      }
      keyName = name;
      target = id;
    } catch (e) {
      error = gameError(e);
    } finally {
      if (alive) setState(() => loading = false);
    }
  }

  GameData snapshot(bool pending) => {
    'first': first.text,
    'second': second.text,
    'ids': selected.toList(),
    'sending': pending,
  };
  void _edit() {
    final data = snapshot(false);
    final name = keyName!;
    writes = writes.then((_) => repo.save(name, data)).catchError((Object _) {
      if (alive) setState(() => error = 'Chưa lưu được nháp trên máy.');
    });
    setState(() => error = null);
  }

  Future<void> _send() async {
    if (!alive || sending || done || uncertain) return;
    final id = target!;
    final n = int.tryParse(first.text), m = int.tryParse(second.text);
    final body = <String, dynamic>{GameRepository.targetKey(game): id};
    String summary;
    switch (game) {
      case Challenge.participants:
        if (n == null || n < 1 || n > 1000000) {
          setState(() => error = 'Nhập từ 1 đến 1.000.000 sinh viên.');
          return;
        }
        body['predicted_count'] = n;
        summary = '$n sinh viên nộp ngày mai';
      case Challenge.size:
        if (n == null || n < 0 || n > 2147483647) {
          setState(() => error = 'Nhập số câu hợp lệ từ 0.');
          return;
        }
        body['predicted_bank_size'] = n;
        summary = '$n câu vào cuối kỳ';
      case Challenge.approvals:
        if (n == null ||
            m == null ||
            n < 0 ||
            m < 0 ||
            n > aiCount ||
            m > humanCount) {
          setState(() => error = 'Nhập đủ hai số trong giới hạn từng nhóm.');
          return;
        }
        body['predicted_llm_count'] = n;
        body['predicted_human_count'] = m;
        summary = 'AI: $n câu · Tự làm: $m câu';
      case Challenge.ai:
        body['selected_llm_question_ids'] = selected.toList();
        final indices = [
          for (final (i, q) in questions.indexed)
            if (selected.contains(q['question_id'])) i + 1,
        ];
        summary = indices.isEmpty
            ? 'Không câu nào do AI tạo'
            : 'Câu do AI tạo: ${indices.join(", ")}';
    }
    setState(() {
      sending = true;
      error = null;
    });
    bool attempted = false;
    try {
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Gửi dự đoán?'),
          content: Text('$summary. Bạn chỉ có một lượt cho lần này.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Hủy'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Xác nhận'),
            ),
          ],
        ),
      );
      if (yes != true || !alive) return;
      await writes;
      if (!alive) return;
      repo.guard();
      if (await repo.submitted(game, id)) {
        done = true;
        return;
      }
      if (!alive) return;
      if (game == Challenge.approvals) {
        final latest = await repo.bank.submissionDetail(id);
        if (!alive) return;
        if (latest.sessionId != id ||
            !latest.editable ||
            latest.questions
                    .where((q) => q.source == QuestionSource.llm)
                    .length !=
                aiCount ||
            latest.questions
                    .where((q) => q.source == QuestionSource.human)
                    .length !=
                humanCount) {
          error = 'Phiên đã thay đổi. Hãy mở lại để kiểm tra.';
          return;
        }
      }
      await repo.save(keyName!, snapshot(true));
      if (!alive) return;
      if ((day != null && day != vietnamDay(DateTime.now())) ||
          (end != null && !DateTime.now().isBefore(end!))) {
        await repo.save(keyName!, snapshot(false));
        error = 'Đã qua lượt chơi. Hãy mở lại trò chơi.';
        return;
      }
      repo.guard();
      attempted = true;
      await repo.predict(game, body);
      done = true;
      try {
        await repo.clear(keyName!);
      } catch (_) {}
    } catch (e) {
      uncertain =
          attempted &&
          !(e is AppFailure && [400, 403, 404, 422].contains(e.statusCode));
      if (!uncertain && alive) {
        try {
          await repo.save(keyName!, snapshot(false));
        } catch (_) {}
      }
      error = uncertain ? null : gameError(e);
    } finally {
      if (alive) setState(() => sending = false);
    }
  }

  Future<void> _verify() async {
    setState(() => loading = true);
    try {
      done = await repo.submitted(game, target!);
      if (done) {
        await repo.clear(keyName!);
      } else {
        await repo.save(keyName!, snapshot(false));
        error =
            'Chưa thấy lượt chơi trong lịch sử. Kiểm tra trước khi gửi lại.';
      }
      uncertain = false;
    } catch (e) {
      error = gameError(e);
    } finally {
      if (alive) setState(() => loading = false);
    }
  }

  Widget field(TextEditingController c, String label) => Padding(
    padding: const EdgeInsets.only(bottom: 14),
    child: TextField(
      controller: c,
      enabled: !sending && !uncertain,
      keyboardType: TextInputType.number,
      inputFormatters: [
        FilteringTextInputFormatter.digitsOnly,
        LengthLimitingTextInputFormatter(10),
      ],
      onChanged: (_) => _edit(),
      decoration: InputDecoration(labelText: label),
    ),
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !sending,
    child: Scaffold(
      appBar: AppBar(title: const Text('Dự đoán')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 108),
          children: [
            ChallengePanel(
              title: game.label,
              caption: done
                  ? 'Đã gửi'
                  : target == null
                  ? 'Thử thách'
                  : 'Lượt của bạn',
              art: switch (game) {
                Challenge.ai => GameArt.print,
                Challenge.approvals => GameArt.trophy,
                _ => GameArt.sheets,
              },
            ),
            const SizedBox(height: 16),
            Text(switch (game) {
              Challenge.participants => 'Chọn lớp rồi dự đoán số sinh viên nộp câu hỏi ngày mai. Chốt trước 22:00.',
              Challenge.approvals => 'Dự đoán số câu được duyệt theo nguồn trong phiên đề xuất của bạn.',
              Challenge.ai =>
                'Chọn những câu bạn cho là do AI tạo. Xem lại trước khi gửi.',
              Challenge.size => 'Dự đoán số câu được duyệt trong ngân hàng cuối kỳ. Mỗi môn một lượt.',
            }),
            const SizedBox(height: 16),
            if (loading)
              const Text('Đang tải…')
            else if (aiNotice != null) ...[
              Text(aiNotice!),
              TextButton.icon(
                onPressed: _load,
                icon: const Icon(Icons.refresh),
                label: const Text('Kiểm tra phiên mới'),
              ),
            ] else if (done)
              ListTile(
                leading: const Icon(Icons.check_circle_outline),
                title: const Text('Đã ghi nhận dự đoán'),
                subtitle: Text(choices[target] ?? 'Xem kết quả trong Lịch sử'),
              )
            else if (target == null) ...[
              for (final e in choices.entries)
                ListTile(
                  title: Text(e.value),
                  subtitle: locked[e.key] == null ? null : Text(locked[e.key]!),
                  enabled: !locked.containsKey(e.key),
                  onTap: () => _choose(e.key),
                  trailing: const Icon(Icons.chevron_right),
                ),
              if (next != null)
                TextButton(
                  onPressed: () => _load(more: true),
                  child: const Text('Xem thêm'),
                ),
              if (choices.isEmpty && error == null)
                const Text('Chưa có lựa chọn phù hợp.'),
              if (error != null)
                TextButton(onPressed: _load, child: const Text('Thử lại')),
            ] else ...[
              if (choices[target] != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(
                    choices[target]!,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              if (game == Challenge.ai) ...[
                Text('Kết thúc ${qbFormatDate(end)}'),
                for (final (index, q) in questions.indexed) ...[
                  const Divider(),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${index + 1}. ${q['content'] ?? ""}'),
                    value: selected.contains(q['question_id']),
                    onChanged: sending || uncertain
                        ? null
                        : (v) {
                            final id = qbRequiredInt(q['question_id']);
                            if (v == true) {
                              selected.add(id);
                            } else {
                              selected.remove(id);
                            }
                            _edit();
                          },
                  ),
                  for (final url in qbList(q['image_urls']).whereType<String>())
                    AppNetworkImage(url: url, fit: BoxFit.contain, height: 150),
                  for (final o in qbList(q['options']).whereType<Map>()) ...[
                    Text('${o['key'] ?? ""}  ${o['text'] ?? ""}'),
                    if (o['media_url'] is String)
                      AppNetworkImage(
                        url: o['media_url'],
                        height: 104,
                        fit: BoxFit.contain,
                      ),
                  ],
                  if (q['explanation'] != null)
                    Text('Giải thích: ${q['explanation']}'),
                ],
                const Divider(),
                Text('Đã chọn ${selected.length}/${questions.length} câu'),
              ] else if (game == Challenge.approvals) ...[
                TextButton.icon(
                  onPressed: sending
                      ? null
                      : () {
                          FocusScope.of(context).unfocus();
                          Navigator.of(context).pushNamed(
                            QuestionBankRoutes.submission,
                            arguments: target,
                          );
                        },
                  icon: const Icon(Icons.visibility_outlined),
                  label: const Text('Xem lại phiên đề xuất'),
                ),
                field(first, 'AI tạo (0–$aiCount)'),
                field(second, 'Tự làm (0–$humanCount)'),
              ] else
                field(
                  first,
                  game == Challenge.size ? 'Số câu hỏi' : 'Số sinh viên',
                ),
              if (uncertain) ...[
                const Text('Chưa rõ kết quả gửi. Hãy kiểm tra lịch sử trước.'),
                OutlinedButton(
                  onPressed: _verify,
                  child: const Text('Kiểm tra lượt chơi'),
                ),
              ] else
                FilledButton(
                  onPressed: sending ? null : _send,
                  child: Text(sending ? 'Đang gửi…' : 'Gửi dự đoán'),
                ),
            ],
            if (error != null) Text(error!),
          ],
        ),
      ),
    ),
  );
}
