import 'package:flutter/material.dart';

import 'question_models.dart';

String courseClassSubject(CourseClassOption course) => [
  course.subjectCode,
  course.subjectName,
].where((part) => part.isNotEmpty).join(' · ');

String courseClassDetails(CourseClassOption course) => [
  if (course.classCode.isNotEmpty) 'Lớp ${course.classCode}',
  if (course.semesterName.isNotEmpty) 'Học kỳ ${course.semesterName}',
].join('\n');

/// A multiline field and scrollable picker keep long course names readable.
class CourseClassPicker extends StatelessWidget {
  const CourseClassPicker({
    super.key,
    required this.options,
    required this.value,
    required this.onSelected,
    this.enabled = true,
    this.errorText,
  });

  final List<CourseClassOption> options;
  final CourseClassOption? value;
  final ValueChanged<CourseClassOption> onSelected;
  final bool enabled;
  final String? errorText;

  Future<void> _choose(BuildContext context) async {
    final selected = await showModalBottomSheet<CourseClassOption>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: SizedBox(
          height: MediaQuery.sizeOf(sheetContext).height * .75,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Chọn lớp học phần',
                        style: Theme.of(sheetContext).textTheme.titleLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Đóng',
                      onPressed: () => Navigator.pop(sheetContext),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.separated(
                  itemCount: options.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final course = options[index];
                    final selected =
                        value?.courseClassId == course.courseClassId;
                    return ListTile(
                      enabled: course.canPropose,
                      selected: selected,
                      title: Text(courseClassSubject(course)),
                      subtitle: Text(
                        [
                          courseClassDetails(course),
                          if (!course.canPropose) 'Không nhận đề xuất',
                        ].where((s) => s.isNotEmpty).join('\n'),
                      ),
                      trailing: Icon(
                        selected
                            ? Icons.radio_button_checked
                            : Icons.radio_button_unchecked,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      onTap: course.canPropose
                          ? () => Navigator.pop(sheetContext, course)
                          : null,
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (context.mounted && selected != null && enabled) onSelected(selected);
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: enabled,
    child: InkWell(
      onTap: enabled ? () => _choose(context) : null,
      borderRadius: BorderRadius.circular(12),
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: 'Lớp học phần *',
          enabled: enabled,
          errorText: errorText,
          errorMaxLines: 3,
        ),
        child: Row(
          children: [
            Expanded(
              child: value == null
                  ? const Text('Chọn lớp học phần')
                  : Text(
                      [
                        courseClassSubject(value!),
                        courseClassDetails(value!),
                      ].where((s) => s.isNotEmpty).join('\n'),
                    ),
            ),
            const SizedBox(width: 8),
            const Icon(Icons.expand_more),
          ],
        ),
      ),
    ),
  );
}
