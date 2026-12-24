import 'package:flutter/material.dart';

import '../../core/widgets/app_states.dart';
import 'lecturer_repository.dart';
import 'lecturer_resource.dart';

class TopicSubjectsScreen extends StatelessWidget {
  const TopicSubjectsScreen({super.key, required this.repository});

  final LecturerRepository repository;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Chủ đề theo môn')),
    body: SafeArea(
      child: LecturerResource(
        repository: repository,
        path: 'lecturer/course-classes/my-classes',
        builder: (context, value, refresh) {
          final subjects = <int, String>{
            for (final row in lecturerItems(value))
              if (row['active_semester'] == true)
                lecturerId(row['subject_id']): lecturerText(
                  row['subject_name'],
                ),
          };
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              if (subjects.isEmpty)
                const AppEmptyState(
                  title: 'Chưa có môn phụ trách trong học kỳ này',
                ),
              for (final subject in subjects.entries)
                ListTile(
                  title: Text(subject.value),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => _TopicsScreen(
                        repository: repository,
                        subjectId: subject.key,
                        subjectName: subject.value,
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}

class _TopicsScreen extends StatefulWidget {
  const _TopicsScreen({
    required this.repository,
    required this.subjectId,
    required this.subjectName,
  });

  final LecturerRepository repository;
  final int subjectId;
  final String subjectName;

  @override
  State<_TopicsScreen> createState() => _TopicsScreenState();
}

class _TopicsScreenState extends State<_TopicsScreen> {
  bool _busy = false;

  Future<void> _edit(Future<void> Function() refresh, {Record? topic}) async {
    if (_busy || !widget.repository.lease.active) return;
    setState(() => _busy = true);
    final form = GlobalKey<FormState>();
    var name = lecturerText(topic?['name']);
    var active = topic?['active'] != false;
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: Text(topic == null ? 'Thêm chủ đề' : 'Chỉnh sửa chủ đề'),
          content: SingleChildScrollView(
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    initialValue: name,
                    decoration: const InputDecoration(labelText: 'Tên chủ đề'),
                    maxLength: 100,
                    onChanged: (value) => name = value,
                    validator: (value) => (value ?? '').trim().isEmpty
                        ? 'Nhập tên chủ đề.'
                        : null,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: active,
                    onChanged: (value) => update(() => active = value),
                    title: const Text('Đang sử dụng'),
                  ),
                ],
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
                if (form.currentState!.validate()) Navigator.pop(context, true);
              },
              child: const Text('Lưu'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || !widget.repository.lease.active) return;
    if (saved != true) {
      setState(() => _busy = false);
      return;
    }
    String? error;
    try {
      await widget.repository.saveTopic(
        widget.subjectId,
        name: name,
        active: active,
        previous: topic,
      );
    } catch (failure) {
      error = lecturerError(failure);
    }
    if (!mounted || !widget.repository.lease.active) return;
    await refresh();
    if (!mounted || !widget.repository.lease.active) return;
    setState(() => _busy = false);
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(error ?? 'Thành công')));
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.subjectName)),
    body: SafeArea(
      child: LecturerResource(
        repository: widget.repository,
        path: 'lecturer/subjects/${widget.subjectId}/topics',
        builder: (context, value, refresh) {
          final topics = lecturerItems(value);
          return ListView(
            padding: const EdgeInsets.all(16),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: FilledButton.tonalIcon(
                  onPressed: _busy ? null : () => _edit(refresh),
                  label: const Text('Thêm chủ đề'),
                  icon: const Icon(Icons.add),
                ),
              ),
              if (topics.isEmpty) const AppEmptyState(title: 'Chưa có chủ đề'),
              for (final topic in topics)
                ListTile(
                  title: Text(lecturerText(topic['name'])),
                  subtitle: Text(
                    topic['active'] == true
                        ? 'Đang sử dụng'
                        : 'Đã ngừng sử dụng',
                  ),
                  trailing: const Icon(Icons.edit_outlined),
                  enabled: !_busy,
                  onTap: () => _edit(refresh, topic: topic),
                ),
            ],
          );
        },
      ),
    ),
  );
}
