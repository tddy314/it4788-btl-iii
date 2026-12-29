import '../../app/app_shell.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/app_scope.dart';
import '../../core/errors/app_failure.dart';
import '../../core/widgets/app_states.dart';
import '../question_bank/question_bank_tab.dart';
import '../posts/posts_list_screen.dart';
import '../question_bank/practice_catalog_view.dart';
import '../relationships/social_scope.dart';
import 'lecturer_repository.dart';
import 'lecturer_resource.dart';
import 'review_screen.dart';
import 'exams_screen.dart';
import 'classes_screen.dart';
import 'lecture_composer.dart';
import 'topics_screen.dart';

/// Resolve server role for both old sessions and newly logged-in accounts.
/// No email heuristics or user-selectable privileges.
class AcademicWorkspace extends StatefulWidget {
  const AcademicWorkspace({
    super.key,
    this.openCatalog = false,
    this.sessionBuilder,
  });
  final bool openCatalog;
  final Widget Function(bool lecturer)? sessionBuilder;
  @override
  State<AcademicWorkspace> createState() => _AcademicWorkspaceState();
}

class _AcademicWorkspaceState extends State<AcademicWorkspace> {
  LecturerRepository? _repository;
  String? _role, _error;
  bool _loading = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_repository != null) return;
    _repository = LecturerRepository(
      AppScope.of(context),
      SocialScope.maybeOf(context)!.lease(),
    );
    unawaited(_resolve());
  }

  Future<void> _resolve() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final repo = _repository!;
    String? cachedRole;
    try {
      final cached = await repo.cache.read(
        userId: repo.lease.userId,
        resource: 'academic-role',
      );
      if (!mounted || !repo.lease.active) return;
      if (_role == null && cached?.data is Map) {
        final role = (cached!.data as Map)['role'];
        if (['LECTURER', 'STUDENT', 'ADMIN'].contains(role)) {
          cachedRole = role as String;
          if (!widget.openCatalog && widget.sessionBuilder == null) {
            setState(() => _role = cachedRole);
          }
        }
      }
    } catch (_) {}
    try {
      final profile = lecturerObject(await repo.read('users/me'));
      if (!mounted || !repo.lease.active) return;
      final role = profile['role'];
      if (lecturerId(profile['user_id']).toString() != repo.lease.userId ||
          !['LECTURER', 'STUDENT', 'ADMIN'].contains(role)) {
        throw AppFailure.invalidData;
      }
      setState(() => _role = role as String);
      try {
        await repo.cache.write(
          userId: repo.lease.userId,
          resource: 'academic-role',
          data: {'role': role},
        );
      } catch (_) {}
    } catch (error) {
      if (!mounted || !repo.lease.active) return;
      if (error is AppFailure) {
        _role = error.canUseCache ? (_role ?? cachedRole) : null;
      }
      setState(() => _error = lecturerError(error));
    } finally {
      if (mounted && repo.lease.active) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _repository?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_role == null) {
      final state = _loading
          ? const AppLoadingState(message: 'Đang tải…')
          : AppErrorState(
              message: _error ?? 'Chưa xác định được vai trò.',
              onRetry: _resolve,
            );
      if (widget.sessionBuilder != null) {
        return Column(
          children: [
            AppBar(title: const Text('Phiên đề xuất')),
            Expanded(child: state),
          ],
        );
      }
      return state;
    }
    if (widget.sessionBuilder != null &&
        (_role == 'STUDENT' || _role == 'LECTURER')) {
      return widget.sessionBuilder!(_role == 'LECTURER');
    }
    if (_role == 'STUDENT') {
      return QuestionBankTab(openCatalog: widget.openCatalog);
    }
    if (_role != 'LECTURER') {
      return const AppEmptyState(
        message: 'Tài khoản quản trị sử dụng trang quản trị của hệ thống.',
      );
    }
    return DefaultTabController(
      length: 5,
      initialIndex: widget.openCatalog ? 1 : 0,
      child: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.school_outlined),
            title: const Text('Không gian giảng viên'),
            subtitle: const Text('Duyệt câu hỏi · Tạo đề · Lớp phụ trách'),
            trailing: IconButton(
              tooltip: 'Cập nhật vai trò',
              onPressed: _loading ? null : _resolve,
              icon: const Icon(Icons.refresh),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(_error!),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Wrap(
                spacing: 8,
                children: [
                  TextButton.icon(
                    icon: const Icon(Icons.video_library_outlined),
                    label: const Text('Đăng bài giảng'),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            LectureComposer(repository: _repository!),
                      ),
                    ),
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.topic_outlined),
                    label: const Text('Chủ đề theo môn'),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            TopicSubjectsScreen(repository: _repository!),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Duyệt câu hỏi'),
              Tab(text: 'Câu hỏi theo môn'),
              Tab(text: 'Đề thi'),
              Tab(text: 'Lớp học'),
              Tab(text: 'Video bài giảng'),
            ],
          ),
          Expanded(
            child: TabBarView(
              physics: AppShell.nestedTabPhysics(context),
              children: [
                ReviewQueue(repository: _repository!),
                const PracticeCatalogView(),
                ExamsScreen(repository: _repository!),
                ClassesScreen(repository: _repository!),
                const PostsListScreen(videos: true, embedded: true),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class ReviewQueue extends StatelessWidget {
  const ReviewQueue({super.key, required this.repository, this.classId});
  final LecturerRepository repository;
  final int? classId;
  @override
  Widget build(BuildContext context) => LecturerResource(
    repository: repository,
    path: 'lecturer/sessions/reviewable',
    paged: true,
    cacheName: 'lecturer/reviewable/${classId ?? 'all'}',
    query: {if (classId != null) 'course_class_id': classId},
    builder: (context, value, refresh) {
      final items = lecturerItems(lecturerObject(value)['items']);
      return ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 90),
        itemCount: items.isEmpty ? 1 : items.length,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (context, index) {
          if (items.isEmpty) {
            return const Padding(
              padding: EdgeInsets.all(32),
              child: Text('Chưa có đề xuất cần duyệt trong lớp phụ trách.'),
            );
          }
          final item = items[index];
          return ListTile(
            contentPadding: const EdgeInsets.all(16),
            title: Text(lecturerText(item['title'])),
            subtitle: Text(
              '${lecturerText(item['topic'])} · Lớp ${lecturerText(item['class_code'])}\n'
              '${item['status'] == 'REVIEWING' ? 'Đang duyệt' : 'Chờ duyệt'}',
            ),
            isThreeLine: true,
            trailing: const Icon(Icons.chevron_right),
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute<void>(
                  builder: (_) => ReviewScreen(
                    repository: repository,
                    sessionId: lecturerId(item['session_id']),
                    title: lecturerText(item['title']),
                  ),
                ),
              );
              if (context.mounted && repository.lease.active) await refresh();
            },
          );
        },
      );
    },
  );
}
