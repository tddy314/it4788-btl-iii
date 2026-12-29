import 'package:it4788_btl/core/widgets/sqb_refresh.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/app_scope.dart';
import '../../core/storage/cached_resource_controller.dart';
import '../../core/widgets/app_states.dart';
import '../relationships/social_repository.dart';
import '../relationships/social_state.dart';
import 'course_class_picker.dart';
import 'question_bank_cache.dart';
import 'question_bank_widgets.dart';
import 'question_models.dart';

class _EnrolledClass {
  _EnrolledClass(this.course, this.active);
  final CourseClassOption course;
  final bool? active;
  factory _EnrolledClass.fromJson(Object? value) {
    final json = qbObject(value);
    return _EnrolledClass(
      CourseClassOption.fromJson(json),
      qbBoolOrNull(json['active_semester']),
    );
  }
  Map<String, dynamic> toJson() => {
    ...course.toJson(),
    'active_semester': active,
  };
}

class MyClassesScreen extends StatefulWidget {
  const MyClassesScreen({super.key, required this.changes});
  final SocialChanges changes;
  @override
  State<MyClassesScreen> createState() => _MyClassesScreenState();
}

class _MyClassesScreenState extends State<MyClassesScreen>
    with WidgetsBindingObserver {
  SocialRepository? _social;
  late CachedResourceController<List<_EnrolledClass>> _controller;
  late Listenable _updates;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_social != null) return;
    final dependencies = AppScope.of(context);
    final social = _social = SocialRepository(
      api: dependencies.api,
      lease: widget.changes.lease(),
    );
    List<_EnrolledClass> decode(Object? data) => {
      for (final item in qbList(data).map(_EnrolledClass.fromJson))
        item.course.courseClassId: item,
    }.values.toList();
    _controller = CachedResourceController<List<_EnrolledClass>>(
      cache: QuestionBankCache(
        drafts: dependencies.drafts,
        legacy: dependencies.cache,
      ),
      userId: social.lease.userId,
      resource: 'qb.my-classes',
      fetch: () => social.read('sessions/my-enrolled-course-classes', decode),
      encode: (classes) => classes.map((c) => c.toJson()).toList(),
      decode: decode,
    );
    _updates = Listenable.merge([_controller, widget.changes]);
    unawaited(_controller.load());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        mounted &&
        _social?.lease.active == true &&
        ModalRoute.of(context)?.isCurrent != false) {
      unawaited(_controller.load());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    _social?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Lớp học của tôi')),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: _updates,
        builder: (context, _) {
          if (!_social!.lease.active) return const SizedBox.shrink();
          final classes = _controller.data;
          if (classes == null) {
            return _controller.isLoading
                ? const AppLoadingState()
                : AppErrorState(
                    message:
                        _controller.failure?.message ??
                        'Không thể tải lớp học.',
                    onRetry: _controller.load,
                  );
          }
          return SqbRefresh(
            onRefresh: _controller.load,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                if (_controller.isLoading) const AppLoadingLine(),
                if (_controller.failure != null)
                  QbNotice(
                    message: _controller.failure!.message,
                    onRetry: _controller.isLoading ? null : _controller.load,
                  ),
                if (_controller.isFromCache && _controller.failure == null)
                  const QbNotice(message: 'Dữ liệu đã lưu.', isError: false),
                if (classes.isEmpty)
                  const AppEmptyState(title: 'Bạn chưa tham gia lớp học nào'),
                for (final group in <(bool?, String)>[
                  (true, 'Học kỳ hiện tại'),
                  (false, 'Các học kỳ trước'),
                  (null, 'Lớp học'),
                ])
                  if (classes.any((c) => c.active == group.$1)) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
                      child: Text(
                        group.$2,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    for (final item in classes.where(
                      (c) => c.active == group.$1,
                    )) ...[
                      ListTile(
                        leading: const Icon(Icons.school_outlined),
                        title: Text(courseClassSubject(item.course)),
                        subtitle: Text(courseClassDetails(item.course)),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                      ),
                      const Divider(height: 1),
                    ],
                  ],
              ],
            ),
          );
        },
      ),
    ),
  );
}
