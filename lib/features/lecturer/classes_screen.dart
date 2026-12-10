import 'package:flutter/material.dart';

import '../../core/errors/app_failure.dart';
import 'lecturer_repository.dart';
import 'lecturer_resource.dart';
import 'academic_workspace.dart';
import 'create_class_screen.dart';

class ClassesScreen extends StatefulWidget {
  const ClassesScreen({super.key, required this.repository});
  final LecturerRepository repository;
  @override
  State<ClassesScreen> createState() => _ClassesScreenState();
}

class _ClassesScreenState extends State<ClassesScreen> {
  final _resource = LecturerResourceController();

  Future<void> _create() async {
    final created = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => CreateClassScreen(repository: widget.repository),
      ),
    );
    if (!mounted || !widget.repository.lease.active || created != true) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Thành công')));
    await _resource.refresh?.call();
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Align(
        alignment: Alignment.centerLeft,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: TextButton.icon(
            onPressed: _create,
            icon: const Icon(Icons.add),
            label: const Text('Tạo lớp'),
          ),
        ),
      ),
      Expanded(
        child: LecturerResource(
          repository: widget.repository,
          path: 'lecturer/course-classes/my-classes',
          controller: _resource,
          builder: (context, value, refresh) {
            final classes = lecturerItems(value);
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 90),
              children: [
                if (classes.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: Text(
                      'Chưa có lớp được phân công trong học kỳ hiện tại.',
                    ),
                  ),
                for (final c in classes)
                  ListTile(
                    contentPadding: const EdgeInsets.all(16),
                    leading: const Icon(Icons.groups_outlined),
                    title: Text('${c['subject_name']} · ${c['class_code']}'),
                    subtitle: Text(
                      'Học kỳ ${c['semester_name']} · ${c['total_students'] ?? 0} sinh viên',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) => ClassDetailScreen(
                          repository: widget.repository,
                          courseClass: c,
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    ],
  );
}

class ClassDetailScreen extends StatefulWidget {
  const ClassDetailScreen({
    super.key,
    required this.repository,
    required this.courseClass,
  });
  final LecturerRepository repository;
  final Record courseClass;
  @override
  State<ClassDetailScreen> createState() => _ClassDetailScreenState();
}

class _ClassDetailScreenState extends State<ClassDetailScreen> {
  final _resource = LecturerResourceController();
  bool _busy = false;
  Future<void> _addStudents() async {
    final codes = await showDialog<List<String>>(
      context: context,
      builder: (_) => const _StudentCodesDialog(),
    );
    if (!mounted || codes == null || _busy) return;
    setState(() => _busy = true);
    try {
      final id = lecturerId(widget.courseClass['course_class_id']);
      // Reconcile against roster first, including a previous response lost offline.
      final students = lecturerItems(
        await widget.repository.read('lecturer/course-classes/$id/students'),
      );
      final existing = students.map((s) => s['student_code']).toSet();
      final missing = codes.where((code) => !existing.contains(code)).toList();
      final result = missing.isEmpty
          ? <String, dynamic>{
              'total_enrolled': 0,
              'already_enrolled_count': codes.length,
              'not_found_count': 0,
            }
          : lecturerObject(
              await widget.repository.write(
                'lecturer/course-classes/$id/students',
                data: {'student_codes': missing},
              ),
            );
      if (!mounted || !widget.repository.lease.active) return;
      final notFound = result['not_found_count'];
      if (notFound is! int || notFound < 0) throw AppFailure.invalidData;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            notFound == 0
                ? 'Thành công'
                : 'Có MSSV không tìm thấy. Kiểm tra lại danh sách.',
          ),
        ),
      );
    } catch (e) {
      if (mounted && widget.repository.lease.active) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(lecturerError(e))));
      }
    } finally {
      if (mounted && widget.repository.lease.active) {
        await _resource.refresh?.call();
        if (mounted) setState(() => _busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = lecturerId(widget.courseClass['course_class_id']);
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: Text('Lớp ${widget.courseClass['class_code']}'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Sinh viên'),
              Tab(text: 'Đề xuất'),
            ],
          ),
        ),
        body: SafeArea(
          child: TabBarView(
            children: [
              LecturerResource(
                repository: widget.repository,
                path: 'lecturer/course-classes/$id/students',
                controller: _resource,
                builder: (context, value, refresh) {
                  final students = lecturerItems(value);
                  return ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.all(16),
                    children: [
                      Text(
                        '${widget.courseClass['subject_name']} · ${students.length} sinh viên',
                      ),
                      if (widget.courseClass['active_semester'] == true)
                        TextButton.icon(
                          onPressed: _busy ? null : _addStudents,
                          icon: const Icon(Icons.person_add_alt),
                          label: const Text('Thêm sinh viên bằng MSSV'),
                        ),
                      if (students.isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(24),
                          child: Text('Lớp chưa có sinh viên.'),
                        ),
                      for (final student in students)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(lecturerText(student['full_name'])),
                          subtitle: Text(
                            '${lecturerText(student['student_code'])}\n${lecturerText(student['email'])}',
                          ),
                          isThreeLine: true,
                        ),
                    ],
                  );
                },
              ),
              ReviewQueue(repository: widget.repository, classId: id),
            ],
          ),
        ),
      ),
    );
  }
}

class _StudentCodesDialog extends StatefulWidget {
  const _StudentCodesDialog();
  @override
  State<_StudentCodesDialog> createState() => _StudentCodesDialogState();
}

class _StudentCodesDialogState extends State<_StudentCodesDialog> {
  final _text = TextEditingController();
  String? _error;
  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Thêm sinh viên'),
    content: SingleChildScrollView(
      child: TextField(
        controller: _text,
        minLines: 3,
        maxLines: 8,
        decoration: InputDecoration(
          labelText: 'Danh sách MSSV',
          helperText: 'Cách nhau bằng dấu phẩy, khoảng trắng hoặc xuống dòng.',
          errorText: _error,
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
          final codes = _text.text
              .split(RegExp(r'[\s,;]+'))
              .where((s) => s.isNotEmpty)
              .toSet()
              .toList();
          if (codes.isEmpty ||
              codes.any((c) => !RegExp(r'^\d+$').hasMatch(c))) {
            setState(() => _error = 'Nhập mã số sinh viên hợp lệ.');
            return;
          }
          Navigator.pop(context, codes);
        },
        child: const Text('Thêm vào lớp'),
      ),
    ],
  );
}
