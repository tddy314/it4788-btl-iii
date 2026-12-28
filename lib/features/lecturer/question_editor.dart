import 'package:it4788_btl/core/widgets/sqb_select.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/errors/app_failure.dart';

import 'lecturer_repository.dart';
import 'review_screen.dart';

class QuestionEditor extends StatefulWidget {
  const QuestionEditor({
    super.key,
    required this.repository,
    required this.sessionId,
    required this.question,
    this.subjectId,
  });
  final LecturerRepository repository;
  final int sessionId;
  final Record question;
  final int? subjectId;
  @override
  State<QuestionEditor> createState() => _QuestionEditorState();
}

class _QuestionEditorState extends State<QuestionEditor> {
  final _form = GlobalKey<FormState>();
  late final _content = TextEditingController(
    text: lecturerText(widget.question['content']),
  );
  late final _explanation = TextEditingController(
    text: lecturerText(widget.question['explanation']),
  );
  late final _options = lecturerItems(widget.question['options'])
      .map((o) => TextEditingController(text: lecturerText(o['text'])))
      .toList();
  late int _correct = lecturerItems(widget.question['options']).indexWhere(
    (o) =>
        o['is_correct'] == true ||
        o['key'] == widget.question['correct_answer'],
  );
  late String _difficulty =
      difficulties.containsKey(widget.question['difficulty'])
      ? widget.question['difficulty'] as String
      : 'UNCLASSIFIED';
  bool _ready = false, _busy = false, _draftDurable = true;
  Future<List<Record>>? _topics;
  int? _topicChange;
  String? _error;
  Future<void> _writes = Future.value();
  String get _name => 'lecturer/edit/${widget.question['question_id']}';
  @override
  void initState() {
    super.initState();
    unawaited(_restore());
  }

  Future<List<Record>> _loadTopics() async => lecturerItems(
    await widget.repository.read('subjects/${widget.subjectId}/topics'),
  ).where((topic) => topic['active'] == true).toList();

  Future<void> _restore() async {
    try {
      final draft = await widget.repository.dependencies.drafts.read(
        userId: widget.repository.lease.userId,
        name: _name,
      );
      if (!mounted || !widget.repository.lease.active) return;
      if (draft != null &&
          draft['session_id'] == widget.sessionId &&
          draft['options'] is List &&
          (draft['options'] as List).length == _options.length) {
        _content.text = lecturerText(draft['content']);
        _explanation.text = lecturerText(draft['explanation']);
        final options = lecturerItems(draft['options']);
        for (var i = 0; i < options.length; i++) {
          _options[i].text = lecturerText(options[i]['text']);
        }
        _correct = options.indexWhere((o) => o['is_correct'] == true);
        _difficulty = difficulties.containsKey(draft['difficulty'])
            ? draft['difficulty'] as String
            : _difficulty;
        if ((widget.subjectId ?? 0) > 0) {
          final topicId = draft['topic_id'];
          _topicChange = draft['clear_topic'] == true
              ? 0
              : (topicId is int && topicId > 0 ? topicId : null);
        }
      }
    } catch (_) {
      _error = 'Không mở được bản nháp.';
    }
    if (!mounted || !widget.repository.lease.active) return;
    setState(() => _ready = true);
  }

  Record _data() {
    final old = lecturerItems(widget.question['options']);
    return {
      'content': _content.text.trim(),
      'explanation': _explanation.text.trim(),
      'difficulty': _difficulty,
      if (_topicChange != null && _topicChange! > 0) 'topic_id': _topicChange,
      if (_topicChange == 0) 'clear_topic': true,
      'options': [
        for (var i = 0; i < _options.length; i++)
          {
            ...old[i],
            'text': _options[i].text.trim(),
            'is_correct': i == _correct,
          },
      ],
    };
  }

  Future<void> _saveDraft() {
    if (!_ready || !widget.repository.lease.active) return Future.value();
    final data = {..._data(), 'session_id': widget.sessionId};
    _writes = _writes
        .then(
          (_) => widget.repository.dependencies.drafts.save(
            userId: widget.repository.lease.userId,
            name: _name,
            data: data,
          ),
        )
        .then<void>((_) {
          _draftDurable = true;
        })
        .catchError((Object _) {
          _draftDurable = false;
          if (mounted) {
            setState(() => _error = 'Không lưu được bản nháp trên máy.');
          }
        });
    return _writes;
  }

  Future<void> _submit() async {
    if (_busy || !_ready || !_form.currentState!.validate()) return;
    if (_correct < 0) {
      setState(() => _error = 'Chọn một đáp án đúng.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _saveDraft();
      if (!_draftDurable) {
        throw const AppFailure(
          FailureKind.storage,
          'Chưa lưu được nháp trên máy. Hãy kiểm tra dung lượng trước khi gửi.',
        );
      }
      await widget.repository.edit(
        widget.sessionId,
        lecturerId(widget.question['question_id']),
        _data(),
      );
      if (!mounted || !widget.repository.lease.active) return;
      try {
        await widget.repository.dependencies.drafts.remove(
          userId: widget.repository.lease.userId,
          name: _name,
        );
      } catch (_) {}
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted && widget.repository.lease.active) {
        setState(() => _error = lecturerError(error));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    _content.dispose();
    _explanation.dispose();
    for (final controller in _options) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(
      appBar: AppBar(title: const Text('Biên tập câu hỏi')),
      body: SafeArea(
        child: !_ready
            ? const Center(child: Text('Đang tải…'))
            : Form(
                key: _form,
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 16),
                        child: Text(_error!),
                      ),
                    TextFormField(
                      controller: _content,
                      enabled: !_busy,
                      minLines: 3,
                      maxLines: 10,
                      decoration: const InputDecoration(
                        labelText: 'Nội dung câu hỏi',
                      ),
                      validator: (v) =>
                          v!.trim().isEmpty ? 'Nhập nội dung câu hỏi.' : null,
                      onChanged: (_) => unawaited(_saveDraft()),
                    ),
                    const SizedBox(height: 16),
                    const Text('Chọn đáp án đúng'),
                    for (var i = 0; i < _options.length; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: [
                            IconButton(
                              tooltip: 'Chọn đáp án ${i + 1} là đúng',
                              onPressed: _busy
                                  ? null
                                  : () {
                                      setState(() => _correct = i);
                                      unawaited(_saveDraft());
                                    },
                              icon: Icon(
                                _correct == i
                                    ? Icons.radio_button_checked
                                    : Icons.radio_button_unchecked,
                              ),
                            ),
                            Expanded(
                              child: TextFormField(
                                controller: _options[i],
                                enabled: !_busy,
                                maxLines: 4,
                                minLines: 1,
                                decoration: InputDecoration(
                                  labelText:
                                      'Đáp án ${lecturerItems(widget.question['options'])[i]['key']}',
                                ),
                                validator: (v) =>
                                    v!.trim().isEmpty ? 'Nhập đáp án.' : null,
                                onChanged: (_) => unawaited(_saveDraft()),
                              ),
                            ),
                          ],
                        ),
                      ),
                    TextFormField(
                      controller: _explanation,
                      enabled: !_busy,
                      minLines: 2,
                      maxLines: 8,
                      decoration: const InputDecoration(
                        labelText: 'Giải thích',
                      ),
                      onChanged: (_) => unawaited(_saveDraft()),
                    ),
                    const SizedBox(height: 16),
                    SqbSelect<String>(
                      initialValue: _difficulty,
                      decoration: const InputDecoration(labelText: 'Độ khó'),
                      items: difficulties.entries
                          .map(
                            (e) => DropdownMenuItem(
                              value: e.key,
                              child: Text(e.value),
                            ),
                          )
                          .toList(),
                      onChanged: _busy
                          ? null
                          : (v) {
                              setState(() => _difficulty = v!);
                              unawaited(_saveDraft());
                            },
                    ),
                    if ((widget.subjectId ?? 0) > 0) _topicPicker(),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: Text(_busy ? 'Đang lưu…' : 'Lưu chỉnh sửa'),
                    ),
                  ],
                ),
              ),
      ),
    ),
  );

  Widget _topicPicker() => FutureBuilder<List<Record>>(
    future: _topics ??= _loadTopics(),
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Padding(
          padding: EdgeInsets.only(top: 16),
          child: Text('Đang tải chủ đề…'),
        );
      }
      if (!snapshot.hasData) {
        return TextButton(
          onPressed: _busy
              ? null
              : () => setState(() {
                  _topics = null;
                }),
          child: const Text('Tải lại chủ đề'),
        );
      }
      final topics = {
        for (final topic in snapshot.data!)
          if (topic['id'] is int && (topic['id'] as int) > 0)
            topic['id'] as int: lecturerText(topic['name']),
      };
      final existing = lecturerText(widget.question['topic_name']);
      final selected = _topicChange;
      return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: SqbSelect<int>(
          initialValue: selected ?? -1,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Chủ đề'),
          items: [
            DropdownMenuItem(
              value: -1,
              child: Text(
                existing.isEmpty ? 'Giữ nguyên' : 'Giữ nguyên · $existing',
              ),
            ),
            const DropdownMenuItem(value: 0, child: Text('Gỡ chủ đề')),
            if (selected != null &&
                selected > 0 &&
                !topics.containsKey(selected))
              DropdownMenuItem(
                value: selected,
                enabled: false,
                child: const Text('Chủ đề không còn sử dụng'),
              ),
            for (final entry in topics.entries)
              DropdownMenuItem(value: entry.key, child: Text(entry.value)),
          ],
          validator: (value) =>
              value != null && value > 0 && !topics.containsKey(value)
              ? 'Chọn lại chủ đề.'
              : null,
          onChanged: _busy
              ? null
              : (value) {
                  setState(() => _topicChange = value == -1 ? null : value);
                  unawaited(_saveDraft());
                },
        ),
      );
    },
  );
}
