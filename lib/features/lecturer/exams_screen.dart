import 'package:it4788_btl/core/widgets/sqb_select.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/errors/app_failure.dart';

import 'package:flutter/services.dart';

import 'lecturer_repository.dart';
import 'exam_bank_stock.dart';
import 'lecturer_resource.dart';
import 'review_screen.dart';
import 'lecturer_documents.dart';
import 'bank_export_screen.dart';

class ExamsScreen extends StatelessWidget {
  const ExamsScreen({super.key, required this.repository});
  final LecturerRepository repository;
  @override
  Widget build(BuildContext context) => LecturerResource(
    repository: repository,
    path: 'lecturer/exams/my-exams',
    paged: true,
    builder: (context, value, refresh) {
      final items = lecturerItems(lecturerObject(value)['items']);
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
        children: [
          FilledButton.icon(
            icon: const Icon(Icons.add),
            label: const Text('Tạo đề thi'),
            onPressed: () async {
              await Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => GenerateExamScreen(repository: repository),
                ),
              );
              if (context.mounted && repository.lease.active) await refresh();
            },
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.download_outlined),
            label: const Text('Xuất ngân hàng câu hỏi'),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => BankExportScreen(repository: repository),
              ),
            ),
          ),
          if (items.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Text('Chưa có đề thi.'),
            ),
          for (final item in items)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              leading: const Icon(Icons.description_outlined),
              title: Text(lecturerText(item['title'])),
              subtitle: Text(
                '${lecturerText(item['subject_name'])} · ${item['question_count'] ?? 0} câu',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => ExamDetailScreen(
                    repository: repository,
                    examId: lecturerId(item['exam_id']),
                  ),
                ),
              ),
            ),
        ],
      );
    },
  );
}

class ExamDetailScreen extends StatefulWidget {
  const ExamDetailScreen({
    super.key,
    required this.repository,
    required this.examId,
  });
  final LecturerRepository repository;
  final int examId;
  @override
  State<ExamDetailScreen> createState() => _ExamDetailScreenState();
}

class _ExamDetailScreenState extends State<ExamDetailScreen> {
  bool _busy = false, _answer = false;
  String _format = 'pdf';
  Future<void> _export() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.repository.requireLecturer();
      final result = lecturerObject(
        await widget.repository.read(
          'lecturer/exams/${widget.examId}/export',
          query: {'format': _format, 'include_answer_key': _answer},
        ),
      );
      if (!mounted || !widget.repository.lease.active) return;
      await LecturerDocuments.open(result);
    } catch (error) {
      if (mounted && widget.repository.lease.active) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is PlatformException
                  ? 'Không mở được tài liệu. Hãy kiểm tra ứng dụng trình duyệt.'
                  : lecturerError(error),
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Chi tiết đề thi')),
    body: SafeArea(
      child: LecturerResource(
        repository: widget.repository,
        path: 'lecturer/exams/${widget.examId}',
        builder: (context, value, refresh) {
          final exam = lecturerObject(value);
          final questions = lecturerItems(exam['questions']);
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                lecturerText(exam['title']),
                style: Theme.of(context).textTheme.titleLarge,
              ),
              Text(
                '${lecturerText(exam['subject_name'])} · ${exam['question_count']} câu',
              ),
              const SizedBox(height: 16),
              SqbSelect<String>(
                initialValue: _format,
                decoration: const InputDecoration(labelText: 'Định dạng xuất'),
                items: const [
                  DropdownMenuItem(value: 'pdf', child: Text('PDF')),
                  DropdownMenuItem(value: 'excel', child: Text('Excel')),
                ],
                onChanged: _busy ? null : (v) => setState(() => _format = v!),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Kèm bảng đáp án'),
                value: _answer,
                onChanged: _busy ? null : (v) => setState(() => _answer = v),
              ),
              FilledButton.icon(
                onPressed: _busy ? null : _export,
                icon: const Icon(Icons.download_outlined),
                label: Text(_busy ? 'Đang xuất…' : 'Mở / tải tài liệu'),
              ),
              for (var i = 0; i < questions.length; i++) ...[
                const Divider(height: 32),
                Text('Câu ${questions[i]['order'] ?? i + 1}'),
                LecturerQuestionBody(question: questions[i]),
              ],
            ],
          );
        },
      ),
    ),
  );
}

class GenerateExamScreen extends StatefulWidget {
  const GenerateExamScreen({super.key, required this.repository});
  final LecturerRepository repository;
  @override
  State<GenerateExamScreen> createState() => _GenerateExamScreenState();
}

class _GenerateExamScreenState extends State<GenerateExamScreen> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController(),
      _count = TextEditingController(text: '20');
  final _ratios = [
    TextEditingController(text: '30'),
    TextEditingController(text: '50'),
    TextEditingController(text: '20'),
    TextEditingController(text: '0'),
  ];
  List<Record> _classes = [];
  final _selected = <int>{};
  int? _subject;
  bool _ready = false,
      _busy = false,
      _uncertain = false,
      _shuffle = true,
      _answers = false;
  String? _error;
  Record? _stock;
  int _stockGeneration = 0;
  Future<void> _writes = Future.value();
  static const _name = 'lecturer/generate-exam';
  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final draft = await widget.repository.dependencies.drafts.read(
        userId: widget.repository.lease.userId,
        name: _name,
      );
      if (!mounted || !widget.repository.lease.active) return;
      if (draft != null) {
        _title.text = lecturerText(draft['title']);
        _count.text = '${draft['question_count'] ?? 20}';
        _subject = draft['subject_id'] as int?;
        _selected.addAll((draft['class_ids'] as List? ?? []).whereType<int>());
        _uncertain = draft['uncertain'] == true;
        _shuffle = draft['shuffle_options'] != false;
        _answers = draft['include_answer_key'] == true;
        final distribution = draft['difficulty_distribution'];
        if (distribution is Map) {
          for (var i = 0; i < 4; i++) {
            final v =
                distribution[['easy', 'medium', 'hard', 'unclassified'][i]];
            if (v is num) _ratios[i].text = '${(v * 100).round()}';
          }
        }
      }
      final classes = lecturerItems(
        await widget.repository.read('lecturer/course-classes/my-classes'),
      );
      if (!mounted || !widget.repository.lease.active) return;
      _classes = classes.where((c) => c['active_semester'] == true).toList();
      if (!_classes.any((c) => c['subject_id'] == _subject)) {
        _subject = null;
        _selected.clear();
      }
      if (_subject != null) unawaited(_loadStock());
    } catch (e) {
      _error = lecturerError(e);
    }
    if (mounted) setState(() => _ready = true);
  }

  Future<void> _loadStock() async {
    final subject = _subject, generation = ++_stockGeneration;
    setState(() => _stock = null);
    if (subject == null) return;
    try {
      final stock = lecturerObject(
        await widget.repository.read(
          'lecturer/exams/question-bank/$subject/summary',
        ),
      );
      if (mounted &&
          widget.repository.lease.active &&
          generation == _stockGeneration) {
        setState(() => _stock = stock);
      }
    } catch (e) {
      if (mounted && generation == _stockGeneration) {
        setState(() => _error = lecturerError(e));
      }
    }
  }

  Record _data() => {
    'subject_id': _subject,
    'title': _title.text.trim(),
    'question_count': int.tryParse(_count.text),
    'class_ids': _selected.toList(),
    'shuffle_options': _shuffle,
    'include_answer_key': _answers,
    'difficulty_distribution': {
      for (var i = 0; i < 4; i++)
        ['easy', 'medium', 'hard', 'unclassified'][i]:
            (double.tryParse(_ratios[i].text) ?? 0) / 100,
    },
  };
  Future<void> _save() {
    final data = {..._data(), 'uncertain': _uncertain};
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

  void _draft() {
    unawaited(
      _save().catchError((Object _) {
        if (mounted) setState(() => _error = 'Không lưu được nháp tạo đề.');
      }),
    );
  }

  Future<void> _submit() async {
    if (_busy || _uncertain || !_form.currentState!.validate()) return;
    final ratios = _ratios.map((c) => double.tryParse(c.text) ?? -1).toList();
    if (_subject == null ||
        _selected.isEmpty ||
        ratios.any((v) => !v.isFinite || v < 0 || v > 100) ||
        (ratios.reduce((a, b) => a + b) - 100).abs() > 0.001) {
      setState(
        () => _error =
            'Chọn môn, ít nhất một lớp và tổng tỷ lệ độ khó bằng 100%.',
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      // Recheck assignments before dispatch, not against a cached roster.
      final classes = lecturerItems(
        await widget.repository.read('lecturer/course-classes/my-classes'),
      );
      if (!_selected.every(
        (id) => classes.any(
          (c) =>
              c['course_class_id'] == id &&
              c['subject_id'] == _subject &&
              c['active_semester'] == true,
        ),
      )) {
        throw const AppFailure(
          FailureKind.rejected,
          'Lớp học đã thay đổi. Vui lòng mở lại và chọn lớp.',
          statusCode: 400,
        );
      }
      final stock = lecturerObject(
        await widget.repository.read(
          'lecturer/exams/question-bank/$_subject/summary',
        ),
      );
      if (!mounted || !widget.repository.lease.active) return;
      setState(() => _stock = stock);
      final shortage = examStockShortage(stock, int.parse(_count.text), ratios);
      if (shortage != null) {
        setState(() => _error = shortage);
        return;
      }
      _uncertain = true;
      await _save();
      final result = lecturerObject(
        await widget.repository.write('lecturer/exams/generate', data: _data()),
      );
      final id = lecturerId(result['exam_id']);
      if (!mounted || !widget.repository.lease.active) return;
      await widget.repository.dependencies.drafts.remove(
        userId: widget.repository.lease.userId,
        name: _name,
      );
      if (!mounted) return;
      await Navigator.pushReplacement(
        context,
        MaterialPageRoute<void>(
          builder: (_) =>
              ExamDetailScreen(repository: widget.repository, examId: id),
        ),
      );
    } catch (error) {
      if (!mounted || !widget.repository.lease.active) return;
      if (error is AppFailure &&
          [400, 403, 404, 409, 412, 422].contains(error.statusCode)) {
        _uncertain = false;
        try {
          await _save();
        } catch (_) {}
      }
      setState(() => _error = lecturerError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _count.dispose();
    for (final c in _ratios) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final subjects = <int, String>{
      for (final c in _classes)
        lecturerId(c['subject_id']): lecturerText(c['subject_name']),
    };
    return PopScope(
      canPop: !_busy,
      child: Scaffold(
        appBar: AppBar(title: const Text('Tạo đề thi')),
        body: SafeArea(
          child: !_ready
              ? const Center(child: Text('Đang tải…'))
              : Form(
                  key: _form,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (_error != null) Text(_error!),
                      if (_uncertain)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                            'Yêu cầu trước chưa rõ kết quả. Không gửi lại để tránh trùng đề. '
                            'Quay lại danh sách đề thi và tải lại để kiểm tra.',
                          ),
                        ),
                      if (_classes.isEmpty)
                        const Text(
                          'Bạn chưa được phân công lớp trong học kỳ hiện tại.',
                        ),
                      SqbSelect<int>(
                        initialValue: _subject,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Môn học'),
                        items: subjects.entries
                            .map(
                              (e) => DropdownMenuItem(
                                value: e.key,
                                child: Text(e.value),
                              ),
                            )
                            .toList(),
                        onChanged: _busy || _uncertain
                            ? null
                            : (v) {
                                setState(() {
                                  _subject = v;
                                  _selected.clear();
                                });
                                _draft();
                                unawaited(_loadStock());
                              },
                      ),
                      if (_stock != null)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Text(examStockDescription(_stock!)),
                        ),
                      TextFormField(
                        controller: _title,
                        enabled: !_busy && !_uncertain,
                        decoration: const InputDecoration(
                          labelText: 'Tên đề thi (có thể để trống)',
                        ),
                        onChanged: (_) => _draft(),
                      ),
                      TextFormField(
                        controller: _count,
                        enabled: !_busy && !_uncertain,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Số câu hỏi',
                        ),
                        validator: (v) => (int.tryParse(v ?? '') ?? 0) <= 0
                            ? 'Nhập số nguyên dương.'
                            : null,
                        onChanged: (_) => _draft(),
                      ),
                      const SizedBox(height: 16),
                      const Text('Tỷ lệ độ khó (%) · Tổng 100%'),
                      for (var i = 0; i < 4; i++)
                        TextFormField(
                          controller: _ratios[i],
                          enabled: !_busy && !_uncertain,
                          decoration: InputDecoration(
                            labelText: [
                              'Dễ',
                              'Trung bình',
                              'Khó',
                              'Chưa phân loại',
                            ][i],
                          ),
                          keyboardType: TextInputType.number,
                          onChanged: (_) => _draft(),
                        ),
                      const SizedBox(height: 16),
                      const Text('Lớp áp dụng'),
                      for (final c in _classes.where(
                        (c) => c['subject_id'] == _subject,
                      ))
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(
                            'Lớp ${c['class_code']} · ${c['semester_name']}',
                          ),
                          value: _selected.contains(
                            lecturerId(c['course_class_id']),
                          ),
                          onChanged: _busy || _uncertain
                              ? null
                              : (v) {
                                  setState(() {
                                    if (v!) {
                                      _selected.add(
                                        lecturerId(c['course_class_id']),
                                      );
                                    } else {
                                      _selected.remove(
                                        lecturerId(c['course_class_id']),
                                      );
                                    }
                                  });
                                  _draft();
                                },
                        ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Đảo phương án trả lời'),
                        value: _shuffle,
                        onChanged: _busy || _uncertain
                            ? null
                            : (v) {
                                setState(() => _shuffle = v);
                                _draft();
                              },
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Kèm đáp án'),
                        value: _answers,
                        onChanged: _busy || _uncertain
                            ? null
                            : (v) {
                                setState(() => _answers = v);
                                _draft();
                              },
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _busy || _uncertain ? null : _submit,
                        child: Text(
                          _busy ? 'Đang tạo đề…' : 'Tạo đề từ ngân hàng',
                        ),
                      ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}
