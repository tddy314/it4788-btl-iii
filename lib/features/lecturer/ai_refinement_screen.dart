import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/errors/app_failure.dart';

import 'lecturer_repository.dart';
import 'review_screen.dart';

class AiRefinementScreen extends StatefulWidget {
  const AiRefinementScreen({
    super.key,
    required this.repository,
    required this.sessionId,
    required this.question,
  });
  final LecturerRepository repository;
  final int sessionId;
  final Record question;
  @override
  State<AiRefinementScreen> createState() => _AiRefinementScreenState();
}

class _AiRefinementScreenState extends State<AiRefinementScreen> {
  final _prompt = TextEditingController();
  Record? _result;
  bool _busy = false, _ready = false, _uncertain = false, _ack = false;
  String? _error;
  String get _name => 'lecturer/ai/${widget.question['question_id']}';
  Future<void> _writes = Future.value();
  @override
  void initState() {
    super.initState();
    unawaited(_restore());
  }

  Future<void> _restore() async {
    try {
      final draft = await widget.repository.dependencies.drafts.read(
        userId: widget.repository.lease.userId,
        name: _name,
      );
      if (!mounted || !widget.repository.lease.active) return;
      if (draft != null) {
        _prompt.text = lecturerText(draft['prompt']);
        if (draft['result'] != null) {
          _result = _validate(draft['result']);
        }
        _uncertain = draft['uncertain'] == true;
      }
    } catch (_) {
      _error = 'Không đọc được bản nháp AI.';
    }
    if (mounted) setState(() => _ready = true);
  }

  Future<void> _save() {
    final data = {
      'prompt': _prompt.text,
      'result': _result,
      'uncertain': _uncertain,
    };
    final next = _writes.then(
      (_) => widget.repository.dependencies.drafts.save(
        userId: widget.repository.lease.userId,
        name: _name,
        data: data,
      ),
    );
    _writes = next.catchError((Object _) {});
    return next;
  }

  Future<void> _run({bool? approve}) async {
    if (_busy || !_ready || _uncertain) return;
    final prompt = _prompt.text.trim();
    if (approve == null && (prompt.isEmpty || prompt.runes.length > 1000)) {
      setState(() => _error = 'Nhập yêu cầu từ 1 đến 1000 ký tự.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final current = await widget.repository.review(widget.sessionId);
      if (current['session_status'] == 'RESOLVED') {
        throw StateError('finalized');
      }
      _uncertain = true;
      await _save(); // Persist before dispatch; never auto replay a lost result.
      final id = lecturerId(widget.question['question_id']);
      final result = await widget.repository.write(
        'questions/$id/${approve == null ? 'ai-refine' : 'ai-apply'}',
        data: approve == null
            ? {
                'prompt': prompt,
                if (_result != null)
                  'previous_edit_log_id': lecturerId(_result!['edit_log_id']),
              }
            : {
                'edit_log_id': lecturerId(_result!['edit_log_id']),
                'approve': approve,
                'audit_acknowledged': _ack,
              },
      );
      if (!mounted || !widget.repository.lease.active) return;
      if (approve == null) {
        _result = _validate(result);
        _uncertain = false;
        _ack = false;
        await _save();
      } else {
        final applied = lecturerObject(result);
        if (applied['question_id'] != id ||
            applied['status'] != (approve ? 'APPLIED' : 'DISCARDED')) {
          throw AppFailure.invalidData;
        }
        await widget.repository.dependencies.drafts.remove(
          userId: widget.repository.lease.userId,
          name: _name,
        );
        if (mounted) Navigator.pop(context);
      }
    } catch (error) {
      if (mounted && widget.repository.lease.active) {
        setState(
          () => _error = error is StateError
              ? 'Phiên đã chốt, không thể sửa bằng AI.'
              : lecturerError(error),
        );
        // Explicit 4xx rejection is known not to have applied the operation.
        if (error is AppFailure &&
            [400, 403, 404, 409, 412, 422].contains(error.statusCode)) {
          _uncertain = false;
          try {
            await _save();
          } catch (_) {}
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _prompt.dispose();
    super.dispose();
  }

  Record _validate(Object? value) {
    final result = lecturerObject(value);
    lecturerId(result['edit_log_id']);
    final question = lecturerObject(result['suggested_question']);
    lecturerItems(question['options'] ?? []);
    if (result['hallucination_audit'] != null) {
      final audit = lecturerObject(result['hallucination_audit']);
      if (audit['violations'] != null) {
        lecturerItems(audit['violations']);
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(
      appBar: AppBar(title: const Text('AI hỗ trợ biên tập')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Giảng viên rà soát nội dung đề xuất trước khi áp dụng. AI không tự ghi đè câu hỏi.',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _prompt,
              enabled: _ready && !_busy && !_uncertain,
              minLines: 3,
              maxLines: 6,
              maxLength: 1000,
              decoration: const InputDecoration(labelText: 'Yêu cầu chỉnh sửa'),
              onChanged: (_) {
                unawaited(
                  _save().catchError((Object _) {
                    if (mounted) {
                      setState(() => _error = 'Không lưu được bản nháp AI.');
                    }
                  }),
                );
              },
            ),
            if (_error != null) Text(_error!),
            if (_uncertain)
              const Text(
                'Chưa xác nhận được kết quả yêu cầu trước. '
                'Không gửi lại tự động; quay lại phiên để kiểm tra nội dung hiện tại.',
              ),
            FilledButton(
              onPressed: _ready && !_busy && !_uncertain ? () => _run() : null,
              child: Text(
                _busy
                    ? 'Đang xử lý…'
                    : _result == null
                    ? 'Yêu cầu AI chỉnh sửa'
                    : 'Tinh chỉnh tiếp',
              ),
            ),
            if (_result != null) ...[
              const Divider(height: 32),
              const Text('Bản đề xuất của AI'),
              LecturerQuestionBody(
                question: lecturerObject(_result!['suggested_question']),
              ),
              const Text(
                'Cần tự kiểm tra tính đúng đắn của đáp án và giải thích.',
              ),
              if (_result?['hallucination_audit'] is Map) ...[
                Text(
                  (_result!['hallucination_audit'] as Map)['is_hallucinated'] ==
                          true
                      ? 'Cảnh báo: hệ thống phát hiện nội dung có thể sai.'
                      : 'Kết quả kiểm định không thay thế việc giảng viên rà soát.',
                ),
                for (final violation in lecturerItems(
                  (_result!['hallucination_audit'] as Map)['violations'] ?? [],
                ))
                  Text(
                    lecturerText(
                      violation['detail'] ??
                          violation['description'] ??
                          violation['reason'] ??
                          violation['message'],
                    ),
                  ),
              ] else
                const Text('Chưa có kết quả kiểm định độ tin cậy.'),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Tôi đã tự rà soát bản đề xuất và cảnh báo kiểm định',
                ),
                value: _ack,
                onChanged: _busy ? null : (v) => setState(() => _ack = v!),
              ),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton(
                    onPressed: !_busy && !_uncertain && _ack
                        ? () => _run(approve: true)
                        : null,
                    child: const Text('Áp dụng'),
                  ),
                  TextButton(
                    onPressed: !_busy && !_uncertain
                        ? () => _run(approve: false)
                        : null,
                    child: const Text('Loại bản đề xuất'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
