import 'package:it4788_btl/core/widgets/sqb_select.dart';
import 'package:flutter/material.dart';

import '../../core/widgets/app_network_image.dart';
import '../../core/widgets/app_states.dart';
import 'lecturer_repository.dart';
import 'lecturer_resource.dart';
import 'question_editor.dart';
import 'ai_refinement_screen.dart';

const reviewStatus = {
  'PENDING': 'Chờ quyết định',
  'APPROVED': 'Đã chọn',
  'REJECTED': 'Đã loại',
  'REVIEWING': 'Đang duyệt',
  'RESOLVED': 'Đã chốt',
};
const difficulties = {
  'UNCLASSIFIED': 'Chưa phân loại',
  'EASY': 'Dễ',
  'MEDIUM': 'Trung bình',
  'HARD': 'Khó',
};

class ReviewScreen extends StatefulWidget {
  const ReviewScreen({
    super.key,
    required this.repository,
    required this.sessionId,
    required this.title,
  });
  final LecturerRepository repository;
  final int sessionId;
  final String title;
  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  final _resource = LecturerResourceController();
  final _decisions = <int, ({Object? snapshot, String status})>{};
  Object? _snapshot;
  bool _completed = false;
  bool _busy = false;
  String _status(Record question) {
    final decision = _decisions[lecturerId(question['question_id'])];
    return decision != null && identical(decision.snapshot, _snapshot)
        ? decision.status
        : lecturerText(question['status']);
  }

  Future<void> _act(
    Future<void> Function() action, {
    void Function(Object? snapshot)? onSaved,
  }) async {
    if (_busy) return;
    final snapshot = _snapshot;
    setState(() => _busy = true);
    String? error;
    try {
      await action();
      if (mounted && widget.repository.lease.active) onSaved?.call(snapshot);
    } catch (e) {
      error = lecturerError(e);
    }
    if (!mounted || !widget.repository.lease.active) return;
    await _resource.refresh?.call();
    if (!mounted || !widget.repository.lease.active) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(error ?? 'Thành công')));
  }

  Future<void> _reject(Record question) async {
    if (_busy) return;
    final id = lecturerId(question['question_id']);
    final result = await showDialog<Record>(
      context: context,
      builder: (_) => const _RejectionDialog(),
    );
    if (result != null && mounted) {
      await _act(
        () => widget.repository.decide(
          widget.sessionId,
          id,
          approve: false,
          reason: result['reason'] as String,
          rejectionCode: result['code'] as String,
        ),
        onSaved: (snapshot) =>
            _decisions[id] = (snapshot: snapshot, status: 'REJECTED'),
      );
    }
  }

  Future<void> _complete() async {
    if (_busy || _completed) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Chốt kết quả duyệt?'),
        content: const Text(
          'Các câu chưa quyết định sẽ bị từ chối. Sau khi chốt không thể sửa kết quả; '
          'câu được chọn mới được dùng để tạo đề.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Quay lại'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Chốt phiên'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await _act(
        () => widget.repository.complete(widget.sessionId),
        onSaved: (_) => _completed = true,
      );
    }
  }

  Future<void> _open(Widget screen) async {
    if (_busy) return;
    await Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => screen),
    );
    if (mounted && widget.repository.lease.active) {
      await _resource.refresh?.call();
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.title.isEmpty ? 'Duyệt đề xuất' : widget.title),
    ),
    body: SafeArea(
      child: LecturerResource(
        repository: widget.repository,
        controller: _resource,
        path: 'lecturer/sessions/${widget.sessionId}',
        builder: (context, value, refresh) {
          _snapshot = value;
          final detail = lecturerObject(value);
          final items = lecturerItems(detail['items']);
          final colors = Theme.of(context).colorScheme;
          final pending = items.where((q) => _status(q) == 'PENDING').length;
          final locked = _completed || detail['session_status'] == 'RESOLVED';
          final warnings = detail['duplicate_warnings'] is List
              ? lecturerItems(detail['duplicate_warnings'])
              : <Record>[];
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                locked
                    ? 'Phiên đã chốt · Chỉ xem'
                    : '${items.length} câu hỏi · $pending chờ duyệt',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (lecturerText(detail['quality_warning']).isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(lecturerText(detail['quality_warning'])),
                ),
              for (var i = 0; i < items.length; i++)
                Card.outlined(
                  margin: const EdgeInsets.only(top: 16),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Câu ${i + 1} · ${reviewStatus[_status(items[i])] ?? 'Chưa xác định'}',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                color: _status(items[i]) == 'REJECTED'
                                    ? colors.error
                                    : colors.primary,
                              ),
                        ),
                        LecturerQuestionBody(question: items[i], review: true),
                        if (lecturerText(items[i]['rejection_reason'])
                            .isNotEmpty)
                          Text('Lý do loại: ${items[i]['rejection_reason']}'),
                        for (final warning in warnings.where(
                          (w) =>
                              '${w['question_id']}' ==
                              '${items[i]['question_id']}',
                        ))
                          Container(
                            margin: const EdgeInsets.only(top: 8),
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: colors.tertiaryContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              'Cảnh báo trùng: ${lecturerText(warning['matched_snippet'])}',
                              style: TextStyle(
                                color: colors.onTertiaryContainer,
                              ),
                            ),
                          ),
                        if (warnings.any(
                          (w) =>
                              '${w['question_id']}' ==
                              '${items[i]['question_id']}',
                        ))
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: _busy
                                  ? null
                                  : () => Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => _DuplicateMatchesScreen(
                                          repository: widget.repository,
                                          sessionId: widget.sessionId,
                                          question: items[i],
                                        ),
                                      ),
                                    ),
                              icon: const Icon(Icons.compare_arrows),
                              label: const Text('Đối chiếu câu trùng'),
                            ),
                          ),
                        if (const {
                              'PENDING': 'Đang chờ dò trùng',
                              'RETRY': 'Đã lên lịch dò trùng lại',
                              'NEEDS_REVIEW': 'Cần xem lại kết quả dò trùng',
                            }[items[i]['duplicate_check_status']]
                            case final String label)
                          Text(label),
                        if (!locked &&
                            _status(items[i]) == 'PENDING' &&
                            items[i]['can_retry_duplicate_check'] == true)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: TextButton.icon(
                              onPressed: _busy
                                  ? null
                                  : () => _act(
                                      () =>
                                          widget.repository.retryDuplicateCheck(
                                            widget.sessionId,
                                            lecturerId(items[i]['question_id']),
                                          ),
                                    ),
                              icon: const Icon(Icons.refresh),
                              label: const Text('Dò trùng lại'),
                            ),
                          ),
                        if (!locked) const Divider(height: 24),
                        if (!locked)
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              FilledButton.tonal(
                                onPressed:
                                    _busy || _status(items[i]) == 'APPROVED'
                                    ? null
                                    : () => _act(
                                        () => widget.repository.decide(
                                          widget.sessionId,
                                          lecturerId(items[i]['question_id']),
                                          approve: true,
                                        ),
                                        onSaved: (snapshot) =>
                                            _decisions[lecturerId(
                                              items[i]['question_id'],
                                            )] = (
                                              snapshot: snapshot,
                                              status: 'APPROVED',
                                            ),
                                      ),
                                child: Text(
                                  _status(items[i]) == 'APPROVED'
                                      ? 'Đã giữ'
                                      : 'Giữ câu hỏi',
                                ),
                              ),
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: colors.error,
                                ),
                                onPressed:
                                    _busy || _status(items[i]) == 'REJECTED'
                                    ? null
                                    : () => _reject(items[i]),
                                child: Text(
                                  _status(items[i]) == 'REJECTED'
                                      ? 'Đã loại'
                                      : 'Loại',
                                ),
                              ),
                            ],
                          ),
                        if (!locked)
                          Wrap(
                            children: [
                              TextButton.icon(
                                onPressed: _busy
                                    ? null
                                    : () => _open(
                                        QuestionEditor(
                                          repository: widget.repository,
                                          sessionId: widget.sessionId,
                                          question: items[i],
                                          subjectId: int.tryParse(
                                            '${detail['subject_id']}',
                                          ),
                                        ),
                                      ),
                                icon: const Icon(Icons.edit_outlined),
                                label: const Text('Chỉnh sửa'),
                              ),
                              TextButton.icon(
                                onPressed: _busy
                                    ? null
                                    : () => _open(
                                        AiRefinementScreen(
                                          repository: widget.repository,
                                          sessionId: widget.sessionId,
                                          question: items[i],
                                        ),
                                      ),
                                icon: const Icon(Icons.auto_awesome_outlined),
                                label: const Text('AI hỗ trợ sửa'),
                              ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              if (items.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('Phiên chưa có câu hỏi.'),
                ),
              if (!locked && items.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: FilledButton.icon(
                    onPressed: _busy ? null : _complete,
                    icon: const Icon(Icons.done_all),
                    label: Text(_busy ? 'Đang xử lý…' : 'Chốt kết quả duyệt'),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}

/// Explicit allowlist: never render student source/identity fields from a raw DTO.
class _DuplicateMatchesScreen extends StatefulWidget {
  const _DuplicateMatchesScreen({
    required this.repository,
    required this.sessionId,
    required this.question,
  });

  final LecturerRepository repository;
  final int sessionId;
  final Record question;

  @override
  State<_DuplicateMatchesScreen> createState() =>
      _DuplicateMatchesScreenState();
}

class _DuplicateMatchesScreenState extends State<_DuplicateMatchesScreen> {
  Future<List<Record>>? _matches;

  Future<List<Record>> _fetch() => widget.repository.duplicateMatches(
    widget.sessionId,
    lecturerId(widget.question['question_id']),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Đối chiếu câu trùng')),
    body: SafeArea(
      child: FutureBuilder<List<Record>>(
        future: _matches ??= _fetch(),
        builder: (context, snapshot) {
          if (!widget.repository.lease.active) return const SizedBox.shrink();
          if (snapshot.connectionState != ConnectionState.done) {
            return const AppLoadingState();
          }
          final matches = snapshot.data;
          if (matches == null) {
            return AppErrorState(
              message: lecturerError(snapshot.error!),
              onRetry: () => setState(() {
                _matches = null;
              }),
            );
          }
          if (matches.isEmpty) {
            return const AppEmptyState(title: 'Chưa có câu đối sánh');
          }
          final title = Theme.of(context).textTheme.titleMedium;
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('Câu đang duyệt', style: title),
              LecturerQuestionBody(question: widget.question),
              for (final (index, question) in matches.indexed) ...[
                const Divider(height: 32),
                Text('Câu đối sánh ${index + 1}', style: title),
                LecturerQuestionBody(question: question),
              ],
            ],
          );
        },
      ),
    ),
  );
}

class LecturerQuestionBody extends StatelessWidget {
  const LecturerQuestionBody({
    super.key,
    required this.question,
    this.review = false,
  });
  final bool review;
  final Record question;
  @override
  Widget build(BuildContext context) {
    final options = lecturerItems(question['options'] ?? []);
    final green = Theme.of(context).brightness == Brightness.dark
        ? Colors.greenAccent.shade100
        : Colors.green.shade800;
    bool correct(Record option) =>
        option['is_correct'] == true ||
        (question['correct_answer'] != null &&
            option['key'] == question['correct_answer']);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        SelectableText(
          lecturerText(question['content']),
          style: review
              ? Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w600, height: 1.45)
              : null,
        ),
        if (review) const SizedBox(height: 6),
        if (question['image_urls'] is List)
          for (final url
              in (question['image_urls'] as List).whereType<String>())
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: AppNetworkImage(
                url: url,
                height: 180,
                width: double.infinity,
                fit: BoxFit.contain,
              ),
            ),
        for (final option in options)
          Container(
            margin: EdgeInsets.symmetric(vertical: review ? 3 : 6),
            padding: review ? const EdgeInsets.all(9) : null,
            decoration: !review
                ? null
                : BoxDecoration(
                    color: correct(option)
                        ? green.withValues(alpha: .1)
                        : Theme.of(context).colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                  ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  correct(option)
                      ? Icons.check_circle_outline
                      : Icons.radio_button_unchecked,
                  color: correct(option) ? green : null,
                  semanticLabel: correct(option) ? 'Đáp án đúng' : null,
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${lecturerText(option['key'])}. ${lecturerText(option['text'])}',
                        style: correct(option)
                            ? TextStyle(
                                color: green,
                                fontWeight: FontWeight.w600,
                              )
                            : null,
                      ),
                      if (lecturerText(option['media_url']).isNotEmpty)
                        AppNetworkImage(
                          url: option['media_url'] as String,
                          height: 120,
                          width: 180,
                          fit: BoxFit.contain,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        if (lecturerText(question['explanation']).isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: SelectableText('Giải thích: ${question['explanation']}'),
          ),
        if (question['difficulty'] != null)
          Text(difficulties[question['difficulty']] ?? 'Chưa phân loại'),
        if (lecturerText(question['topic_name'] ?? question['topic'])
            .isNotEmpty)
          Text('Chủ đề: ${question['topic_name'] ?? question['topic']}'),
        if (lecturerText(question['quality_warning']).isNotEmpty)
          Text('Lưu ý: ${question['quality_warning']}'),
        const SizedBox(height: 12),
      ],
    );
  }
}

class _RejectionDialog extends StatefulWidget {
  const _RejectionDialog();
  @override
  State<_RejectionDialog> createState() => _RejectionDialogState();
}

class _RejectionDialogState extends State<_RejectionDialog> {
  final _reason = TextEditingController();
  final _form = GlobalKey<FormState>();
  String _code = 'OTHER';
  static const _codes = {
    'DUPLICATE': 'Trùng lặp',
    'INCORRECT_ANSWER': 'Sai đáp án',
    'AMBIGUOUS_OR_INCOMPLETE': 'Mơ hồ hoặc thiếu nội dung',
    'OUT_OF_SCOPE': 'Ngoài phạm vi',
    'LOW_QUALITY': 'Chất lượng chưa đạt',
    'OTHER': 'Khác',
  };
  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Lý do loại câu hỏi'),
    content: SizedBox(
      width: 400,
      child: SingleChildScrollView(
        child: Form(
          key: _form,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SqbSelect<String>(
                initialValue: _code,
                isExpanded: true,
                items: _codes.entries
                    .map(
                      (e) =>
                          DropdownMenuItem(value: e.key, child: Text(e.value)),
                    )
                    .toList(),
                onChanged: (value) => setState(() => _code = value!),
              ),
              TextFormField(
                controller: _reason,
                minLines: 2,
                maxLines: 5,
                maxLength: 1000,
                decoration: const InputDecoration(
                  labelText: 'Ghi chú cho sinh viên',
                ),
                validator: (value) =>
                    value!.trim().isEmpty ? 'Nhập lý do từ chối.' : null,
              ),
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Hủy'),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) {
            Navigator.pop(context, {
              'code': _code,
              'reason': _reason.text.trim(),
            });
          }
        },
        child: const Text('Xác nhận loại'),
      ),
    ],
  );
}
