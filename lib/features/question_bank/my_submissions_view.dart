import '../../core/widgets/app_filter_chip.dart';

import 'package:flutter/material.dart';

import '../../app/app_scope.dart';
import 'paged_list_controller.dart';
import 'question_bank_repository.dart';
import 'question_bank_cache.dart';
import 'question_bank_routes.dart';
import 'question_bank_widgets.dart';
import 'question_models.dart';

/// Danh sách phiên đề xuất của người dùng, lọc theo trạng thái.
class MySubmissionsView extends StatefulWidget {
  const MySubmissionsView({super.key});
  @override
  State<MySubmissionsView> createState() => _MySubmissionsViewState();
}

class _MySubmissionsViewState extends State<MySubmissionsView>
    with AutomaticKeepAliveClientMixin, WidgetsBindingObserver {
  PagedListController<SubmissionSummary>? _controller;
  late QuestionBankRepository _repository;
  SessionStatus? _status;
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  void _refreshVisible() {
    if (!mounted || !_visible || ModalRoute.of(context)?.isCurrent == false) {
      return;
    }
    _controller?.refresh();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshVisible();
  }

  @override
  bool get wantKeepAlive => true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wasVisible = _visible;
    _visible = TickerMode.valuesOf(context).enabled;
    if (_controller != null) {
      if (_visible && !wasVisible) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _refreshVisible());
      }
      return;
    }
    final dependencies = AppScope.of(context);
    _repository = QuestionBankRepository(dependencies.api);
    _controller = PagedListController<SubmissionSummary>(
      fetch: _fetcher(null),
      idOf: (item) => item.sessionId,
      cache: QuestionBankCache(
        drafts: dependencies.drafts,
        legacy: dependencies.cache,
      ),
      userId: dependencies.session.tokens?.userId,
      encode: (item) => item.toJson(),
      decode: SubmissionSummary.fromJson,
    )..setResource(_resource(null));
    _controller!.refresh();
  }

  PageFetcher<SubmissionSummary> _fetcher(SessionStatus? status) =>
      (after) => _repository.mySubmissions(after: after, status: status);

  String _resource(SessionStatus? status) =>
      'qb.my-submissions.${status?.wire ?? 'ALL'}';

  void _filter(SessionStatus? status) {
    if (status == _status) return;
    setState(() => _status = status);
    _controller!.reset(_fetcher(status), resource: _resource(status));
  }

  Future<void> _open(String route, [Object? arguments]) async {
    final changed = await Navigator.of(context)
        .pushNamed(route, arguments: arguments);
    if (mounted &&
        (changed == true || route == QuestionBankRoutes.submission)) {
      await _controller!.refresh();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final controller = _controller!;
    return Scaffold(
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            margin: const EdgeInsets.fromLTRB(14, 12, 14, 4),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              color: const Color(0xff102334),
              image: const DecorationImage(
                image: AssetImage('assets/backgrounds/glass.png'),
                fit: BoxFit.cover,
                alignment: Alignment.centerRight,
                colorFilter: ColorFilter.mode(
                  Color(0x66081728),
                  BlendMode.darken,
                ),
              ),
              border: Border.all(color: const Color(0x557ad6ff)),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              children: [
                ListenableBuilder(
                  listenable: controller,
                  builder: (context, _) {
                    final exact =
                        controller.loadedOnce &&
                        !controller.isFromCache &&
                        controller.failure == null &&
                        !controller.hasNext;
                    return Text(
                      exact
                          ? '${controller.items.length} phiên đề xuất'
                          : 'Phiên đề xuất',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: Colors.white,
                        fontWeight: FontWeight.w600,
                      ),
                    );
                  },
                ),
                FilledButton.icon(
                  onPressed: () => _open(QuestionBankRoutes.compose),
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xffa5deff),
                    foregroundColor: Colors.black,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    minimumSize: const Size(0, 34),
                  ),

                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('Đề xuất câu hỏi'),
                ),
              ],
            ),
          ),
          _filters(),
          Expanded(child: _list(controller)),
        ],
      ),
    );
  }

  Widget _list(PagedListController<SubmissionSummary> controller) {
    return QbPagedList<SubmissionSummary>(
      controller: controller,
      bottomPadding: 24,
      emptyIcon: Icons.post_add_outlined,
      emptyTitle: _status == null
          ? 'Bạn chưa có đề xuất nào'
          : 'Không có đề xuất ${_status!.label.toLowerCase()}',
      emptyMessage: _status == null
          ? 'Bấm "Đề xuất câu hỏi" để gửi bộ câu hỏi đầu tiên cho lớp học phần của bạn.'
          : null,
      itemBuilder: (context, item) => _SubmissionCard(
        item: item,
        ordinal: controller.items.indexOf(item) + 1,
        onTap: () => _open(QuestionBankRoutes.submission, item.sessionId),
      ),
    );
  }

  Widget _filters() => GlassFilters<SessionStatus?>(
    options: [null, ...SessionStatus.filters],
    selected: _status,
    label: (v) => v?.label ?? 'Tất cả',
    choose: _filter,
  );
}

class _SubmissionCard extends StatelessWidget {
  final int ordinal;
  const _SubmissionCard({
    required this.ordinal,
    required this.item,
    required this.onTap,
  });
  final SubmissionSummary item;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final (icon, tint) = switch (item.status) {
      SessionStatus.pending => (
        Icons.schedule_rounded,
        dark ? const Color(0xffffd298) : const Color(0xff8a4a04),
      ),
      SessionStatus.reviewing => (
        Icons.manage_search_rounded,
        dark ? const Color(0xffb9c4ff) : const Color(0xff444ba0),
      ),
      SessionStatus.resolved => (
        Icons.fact_check_outlined,
        dark ? const Color(0xff96e4ff) : const Color(0xff005d8b),
      ),
      _ => (Icons.help_outline, Theme.of(context).colorScheme.outline),
    };
    final meta = [
      if (item.subjectLabel.isNotEmpty)
        item.subjectCode.isEmpty ? item.subjectName : item.subjectCode,
      if (item.questionCount != null) '${item.questionCount} câu hỏi',
      item.status.label,
    ].join(' · ');
    return Card(
      margin: EdgeInsets.zero,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: tint.withValues(alpha: .09),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: tint.withValues(alpha: .25)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, color: tint, size: 19),
                    Text(
                      ordinal.toString().padLeft(2, '0'),
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(
                        color: tint,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title.isEmpty ? 'Bộ câu hỏi không tên' : item.title,
                      style: text.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 5),
                    Tooltip(
                      message: [
                        item.subjectLabel,
                        if (item.classCode.isNotEmpty) 'Lớp ${item.classCode}',
                        if (item.createdAt != null)
                          qbFormatDate(item.createdAt),
                      ].join(' · '),
                      child: Text(
                        meta,
                        style: text.bodySmall?.copyWith(
                          color: tint,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    if (item.approvedCount != null)
                      Text(
                        'Được chọn ${item.approvedCount}${item.questionCount == null ? '' : '/${item.questionCount}'}',
                        style: text.bodySmall,
                      ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}
