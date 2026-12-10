import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/errors/app_failure.dart';
import '../../core/widgets/app_states.dart';
import 'lecturer_repository.dart';

/// Creates only a class for the signed-in lecturer in the active semester.
/// A saved unresolved request is checked before another POST is permitted.
class CreateClassScreen extends StatefulWidget {
  const CreateClassScreen({super.key, required this.repository});
  final LecturerRepository repository;

  @override
  State<CreateClassScreen> createState() => _CreateClassScreenState();
}

class _CreateClassScreenState extends State<CreateClassScreen> {
  static const _draftName = 'lecturer/create-class';
  final _code = TextEditingController();
  List<Record> _subjects = [];
  int? _subject;
  String _subjectLabel = '';
  List<int> _baseline = [];
  bool _loading = true, _busy = false, _uncertain = false;
  String? _error;
  Future<void> _writes = Future.value();
  bool get _active => mounted && widget.repository.lease.active;

  @override
  void initState() {
    super.initState();
    widget.repository.lease.owner.addListener(_leaseChanged);
    unawaited(_restore());
  }

  void _leaseChanged() {
    if (mounted && !widget.repository.lease.active) setState(() {});
  }

  Future<void> _restore() async {
    try {
      final draft = await widget.repository.dependencies.drafts.read(
        userId: widget.repository.lease.userId,
        name: _draftName,
      );
      if (!_active) return;
      if (draft != null) {
        _code.text = lecturerText(draft['class_code']);
        _subject = draft['subject_id'] == null
            ? null
            : lecturerId(draft['subject_id']);
        _subjectLabel = lecturerText(draft['subject_label']);
        _uncertain = draft['uncertain'] == true;
        _baseline = (draft['baseline'] as List? ?? []).map(lecturerId).toList();
      }
    } catch (_) {
      if (_active) _error = 'Không đọc được bản nháp.';
    }
    if (_active) await _loadSubjects();
  }

  Future<void> _loadSubjects() async {
    setState(() => _loading = true);
    try {
      final subjects = lecturerItems(await widget.repository.read('subjects'));
      final ids = <int>{};
      for (final subject in subjects) {
        if (!ids.add(lecturerId(subject['subject_id'])) ||
            lecturerText(subject['name']).trim().isEmpty) {
          throw AppFailure.invalidData;
        }
      }
      if (!_active) return;
      setState(() {
        _subjects = subjects;
        _error = null;
      });
    } catch (e) {
      if (_active) setState(() => _error = lecturerError(e));
    } finally {
      if (_active) setState(() => _loading = false);
    }
  }

  Future<void> _save() {
    final data = <String, dynamic>{
      'class_code': _code.text,
      'subject_id': _subject,
      'subject_label': _subjectLabel,
      'uncertain': _uncertain,
      'baseline': _baseline,
    };
    final repo = widget.repository;
    final next = _writes.then((_) async {
      repo.lease.check();
      await repo.dependencies.drafts.save(
        userId: repo.lease.userId,
        name: _draftName,
        data: data,
      );
    });
    _writes = next.catchError((Object _) {});
    return next;
  }

  void _draft() {
    unawaited(
      _save().catchError((Object _) {
        if (_active) setState(() => _error = 'Không lưu được bản nháp.');
      }),
    );
  }

  String _label(Record subject) => [
    lecturerText(subject['code']),
    lecturerText(subject['name']),
  ].where((s) => s.isNotEmpty).join(' · ');

  Future<void> _pickSubject() async {
    final selected = await showModalBottomSheet<Record>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SizedBox(
        height: MediaQuery.sizeOf(context).height * .75,
        child: Column(
          children: [
            ListTile(
              title: const Text('Chọn môn học'),
              trailing: IconButton(
                tooltip: 'Đóng',
                icon: const Icon(Icons.close),
                onPressed: () => Navigator.pop(context),
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: _subjects.length,
                itemBuilder: (context, index) {
                  final subject = _subjects[index];
                  return ListTile(
                    title: Text(_label(subject)),
                    trailing: Icon(
                      subject['subject_id'] == _subject
                          ? Icons.radio_button_checked
                          : Icons.radio_button_off,
                    ),
                    onTap: () => Navigator.pop(context, subject),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
    if (!_active || selected == null) return;
    setState(() {
      _subject = lecturerId(selected['subject_id']);
      _subjectLabel = _label(selected);
    });
    _draft();
  }

  Future<void> _finish() async {
    // Cleanup failure cannot turn an acknowledged creation into a failed POST.
    try {
      await _writes;
      await widget.repository.dependencies.drafts.remove(
        userId: widget.repository.lease.userId,
        name: _draftName,
      );
    } catch (_) {}
    if (mounted && widget.repository.lease.active) Navigator.pop(context, true);
  }

  Future<void> _submit() async {
    if (_busy || _loading) return;
    final code = _code.text.trim();
    // Validate before performing any network request.
    if (code.isEmpty || code.runes.length > 50 || _subject == null) {
      setState(
        () => _error = code.isEmpty || code.runes.length > 50
            ? 'Nhập mã lớp từ 1 đến 50 ký tự.'
            : 'Chọn môn học.',
      );
      return;
    }
    if (!_uncertain && !_subjects.any((s) => s['subject_id'] == _subject)) {
      setState(() => _error = 'Chọn lại môn học.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final repo = widget.repository;
    try {
      // Include history so a semester change cannot hide a lost POST response.
      final classes = lecturerItems(
        await repo.read(
          'lecturer/course-classes/my-classes',
          query: {'include_history': true},
        ),
      );
      if (!_active) return;
      final matching = classes.where(
        (c) => c['class_code'] == code && c['subject_id'] == _subject,
      );
      if (_uncertain) {
        final created = matching.any(
          (c) =>
              !_baseline.contains(lecturerId(c['course_class_id'])) &&
              lecturerId(c['lecturer_id']).toString() == repo.lease.userId,
        );
        if (created) {
          await _finish();
          return;
        }
        // Checking never resends. A later explicit tap is required to retry.
        _uncertain = false;
        await _save();
        if (_active) {
          setState(() => _error = 'Chưa tìm thấy lớp. Bạn có thể thử lại.');
        }
        return;
      }
      if (classes.any(
        (c) => c['class_code'] == code && c['active_semester'] == true,
      )) {
        setState(() => _error = 'Mã lớp đã tồn tại.');
        return;
      }
      _baseline = classes.map((c) => lecturerId(c['course_class_id'])).toList();
      _uncertain = true;
      await _save();
      final created = lecturerObject(
        await repo.write(
          'lecturer/course-classes',
          data: {'class_code': code, 'subject_id': _subject},
        ),
      );
      lecturerId(created['course_class_id']);
      if (created['class_code'] != code ||
          created['subject_id'] != _subject ||
          lecturerId(created['lecturer_id']).toString() != repo.lease.userId) {
        throw AppFailure.invalidData;
      }
      await _finish();
    } catch (e) {
      if (!_active) return;
      if (e is AppFailure &&
          [400, 401, 403, 404, 409, 413, 422].contains(e.statusCode)) {
        _uncertain = false;
      }
      try {
        await _save();
      } catch (_) {}
      if (_active) {
        setState(
          () => _error = _uncertain
              ? 'Chưa rõ kết quả. Bấm kiểm tra trước khi thử lại.'
              : lecturerError(e),
        );
      }
    } finally {
      if (_active) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    widget.repository.lease.owner.removeListener(_leaseChanged);
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(
      appBar: AppBar(title: const Text('Tạo lớp')),
      body: SafeArea(
        child: !_active
            ? const SizedBox.shrink()
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Text(
                    'Lớp mới thuộc học kỳ hiện tại và do bạn phụ trách.',
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _code,
                    enabled: !_busy && !_loading && !_uncertain,
                    decoration: const InputDecoration(labelText: 'Mã lớp'),
                    onChanged: (_) => _draft(),
                  ),
                  const SizedBox(height: 16),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: InputDecorator(
                      decoration: const InputDecoration(labelText: 'Môn học'),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              _subjectLabel.isEmpty
                                  ? 'Chọn môn học'
                                  : _subjectLabel,
                            ),
                          ),
                          const Icon(Icons.expand_more),
                        ],
                      ),
                    ),
                    onTap: _busy || _loading || _uncertain || _subjects.isEmpty
                        ? null
                        : _pickSubject,
                  ),
                  if (_loading) const AppLoadingState(message: 'Đang tải…'),
                  if (!_loading && _subjects.isEmpty) ...[
                    const Text('Chưa có môn học để chọn.'),
                    TextButton(
                      onPressed: _busy ? null : _loadSubjects,
                      child: const Text('Tải lại'),
                    ),
                  ],
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _busy || _loading ? null : _submit,
                    child: Text(
                      _busy
                          ? 'Đang xử lý…'
                          : _uncertain
                          ? 'Kiểm tra'
                          : 'Tạo lớp',
                    ),
                  ),
                ],
              ),
      ),
    ),
  );
}
