import 'package:it4788_btl/core/widgets/sqb_select.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/errors/app_failure.dart';
import 'lecturer_repository.dart';
import 'lecturer_resource.dart';
import 'lecturer_documents.dart';

class BankExportScreen extends StatefulWidget {
  const BankExportScreen({super.key, required this.repository});
  final LecturerRepository repository;
  @override
  State<BankExportScreen> createState() => _BankExportScreenState();
}

class _BankExportScreenState extends State<BankExportScreen> {
  int? _subject;
  String _format = 'pdf';
  bool _answers = true, _busy = false;
  String? _error;
  Future<void> _export() async {
    if (_busy) return;
    if (_subject == null) {
      setState(() => _error = 'Chọn môn học cần xuất câu hỏi.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.requireLecturer();
      // A saved assignment list is for offline display, never authorization.
      final classes = lecturerItems(
        await widget.repository.read('lecturer/course-classes/my-classes'),
      );
      if (!classes.any(
        (c) => c['subject_id'] == _subject && c['active_semester'] == true,
      )) {
        throw const AppFailure(
          FailureKind.forbidden,
          'Bạn không phụ trách môn này trong học kỳ hiện tại. Hãy tải lại danh sách môn.',
        );
      }
      final result = lecturerObject(
        await widget.repository.read(
          'lecturer/questions/export',
          query: {
            'subject_id': _subject,
            'format': _format,
            'include_answer': _answers,
          },
        ),
      );
      if (!mounted || !widget.repository.lease.active) return;
      await LecturerDocuments.open(result);
    } catch (error) {
      if (mounted && widget.repository.lease.active) {
        setState(
          () => _error = error is PlatformException
              ? 'Không mở được tài liệu. Hãy kiểm tra ứng dụng trình duyệt.'
              : lecturerError(error),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Xuất ngân hàng câu hỏi')),
    body: SafeArea(
      child: LecturerResource(
        repository: widget.repository,
        path: 'lecturer/course-classes/my-classes',
        builder: (context, value, refresh) {
          final classes = lecturerItems(value)
              .where((c) => c['active_semester'] == true);
          final subjects = <int, String>{
            for (final c in classes)
              lecturerId(c['subject_id']): lecturerText(c['subject_name']),
          };
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'Xuất câu hỏi theo môn thành tài liệu ôn tập PDF hoặc Excel. '
                'Bao gồm câu hỏi ở mọi trạng thái và học kỳ.',
              ),
              const SizedBox(height: 20),
              if (subjects.isEmpty)
                const Text('Chưa có môn được phân công trong học kỳ hiện tại.'),
              SqbSelect<int>(
                key: ValueKey(subjects.keys.join(',')),
                initialValue: subjects.containsKey(_subject) ? _subject : null,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Môn học'),
                items: subjects.entries
                    .map(
                      (e) =>
                          DropdownMenuItem(value: e.key, child: Text(e.value)),
                    )
                    .toList(),
                onChanged: _busy ? null : (v) => setState(() => _subject = v),
              ),
              const SizedBox(height: 16),
              SqbSelect<String>(
                initialValue: _format,
                decoration: const InputDecoration(labelText: 'Định dạng'),
                items: const [
                  DropdownMenuItem(value: 'pdf', child: Text('PDF')),
                  DropdownMenuItem(value: 'excel', child: Text('Excel')),
                ],
                onChanged: _busy ? null : (v) => setState(() => _format = v!),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Kèm đáp án và lời giải'),
                value: _answers,
                onChanged: _busy ? null : (v) => setState(() => _answers = v),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(_error!),
                ),
              FilledButton.icon(
                onPressed: _busy || subjects.isEmpty ? null : _export,
                icon: const Icon(Icons.download_outlined),
                label: Text(_busy ? 'Đang xuất…' : 'Mở / tải tài liệu'),
              ),
            ],
          );
        },
      ),
    ),
  );
}
