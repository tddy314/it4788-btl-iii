import '../../app/reconnect.dart';
import '../search/post_search_screen.dart';
import 'profile_posts_screen.dart';
import '../../core/widgets/app_glass_surface.dart';

import 'dart:async';

import '../relationships/block_monitor.dart';

import 'package:flutter/material.dart';

import '../../app/app_scope.dart';
import '../../core/widgets/app_network_image.dart';
import '../../core/widgets/app_states.dart';
import '../badges/badges_screen.dart';
import '../relationships/relationships_screen.dart';
import '../relationships/social_models.dart';
import '../relationships/social_repository.dart';
import '../relationships/social_state.dart';
import '../relationships/social_widgets.dart';
import '../settings/settings_screen.dart';
import '../posts/media_viewer.dart';
import '../posts/post_models.dart';
import 'edit_profile_screen.dart';
import 'profile_content_screen.dart';
import 'profile_controller.dart';
import 'profile_models.dart';
import 'profile_repository.dart';
import '../lecturer/academic_workspace.dart';
import '../question_bank/my_classes_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.changes,
    this.userId,
    this.embedded = false,
  });
  final SocialChanges changes;
  final String? userId;
  final bool embedded;
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with Reconnect<ProfileScreen> {
  @override
  void onReconnect() {
    _controller.load();
  }

  Timer? _blockTimer;
  SocialRepository? _social;
  late ProfileController _controller;
  int _revision = 0;

  String? _message;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_social != null) return;
    final dependencies = AppScope.of(context);
    final social = _social = SocialRepository(
      api: dependencies.api,
      lease: widget.changes.lease(),
    );
    _controller = ProfileController(
      repository: ProfileRepository(social),
      cache: dependencies.cache,
      id: widget.userId ?? social.lease.userId,
    );
    _revision = widget.changes.revision;
    widget.changes.addListener(_changed);
    if (!_controller.own) {
      _blockTimer = monitorBlocks(context, () {
        if (!_controller.loading) unawaited(social.checkBlock(_controller.id));
      });
    }
    unawaited(_controller.load());
  }

  void _changed() {
    if (!mounted || !_social!.lease.active) return;
    if (_revision != widget.changes.revision) {
      _revision = widget.changes.revision;
      _controller.invalidate(
        hide: widget.changes.lastBlockedUserId == _controller.id,
      );
      unawaited(_controller.load());
    }
    setState(() {});
  }

  Future<void> _act(SocialAction action) async {
    if (widget.changes.busy || !_controller.writable) return;
    if ([
      SocialAction.block,
      SocialAction.unfriend,
      SocialAction.cancelRequest,
    ].contains(action)) {
      final confirmed = await confirmSocialAction(
        context,
        action.label,
        action == SocialAction.block
            ? 'Chặn người dùng này sẽ hủy quan hệ bạn bè và theo dõi hai chiều. '
                  'Bỏ chặn không tự khôi phục các quan hệ đó.'
            : action == SocialAction.cancelRequest
            ? 'Bạn có muốn hủy lời mời kết bạn?'
            : 'Bạn có muốn hủy kết bạn với người này?',
      );
      if (!confirmed || !mounted) return;
    }
    setState(() => _message = null);
    try {
      final done = await widget.changes.mutate(
        () => _social!.change(action, _controller.id),
        blockedUserId: action == SocialAction.block ? _controller.id : null,
        unblockedUserId: action == SocialAction.unblock ? _controller.id : null,
      );
      if (mounted && _social!.lease.active && done) {
        _success('Thành công');
      }
    } catch (error) {
      if (mounted && _social!.lease.active) {
        setState(() => _message = socialWriteError(error));
      }
    }
  }

  void _success(String text) {
    setState(() => _message = null);
    showSocialSuccess(context, text);
  }

  Future<void> _edit() async {
    if (!_controller.writable || widget.changes.busy) return;
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => EditProfileScreen(
          profile: _controller.profile!,
          changes: widget.changes,
        ),
      ),
    );
    if (mounted && changed == true) {
      _success('Đã lưu hồ sơ.');
    }
  }

  void _people(RelationshipList kind) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) =>
          RelationshipsScreen(changes: widget.changes, initial: kind),
    ),
  );

  @override
  void dispose() {
    _blockTimer?.cancel();
    widget.changes.removeListener(_changed);
    _controller.dispose();
    _social?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final body = ListenableBuilder(
      listenable: _controller,
      builder: (context, _) {
        final profile = _controller.profile;
        if (widget.embedded && _controller.own && profile != null) {
          return _timeline(profile);
        }
        return Column(
          children: [
            if (_controller.own && profile == null)
              Align(alignment: Alignment.centerRight, child: _settings()),
            Expanded(
              child: profile == null
                  ? _controller.loading
                        ? const AppLoadingState()
                        : AppErrorState(
                            message:
                                _controller.failure?.message ??
                                'Không thể tải hồ sơ.',
                            onRetry: () => _controller.load(),
                          )
                  : ProfilePostsScreen(
                      key: ValueKey(profile.id),
                      userId: profile.id,
                      changes: widget.changes,
                      refreshHeader: () => _controller.load(),
                      header: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_controller.loading) const AppLoadingLine(),
                            if (_message != null)
                              SocialNotice(message: _message!),
                            if (_controller.fromCache ||
                                _controller.failure != null)
                              SocialNotice(
                                message:
                                    _controller.failure?.message ??
                                    'Đang hiển thị thông tin đã lưu trên máy.',
                                onRetry: _controller.loading
                                    ? null
                                    : () => _controller.load(),
                              ),
                            if (_controller.statsFailure != null)
                              SocialNotice(
                                message:
                                    'Chưa tải được trạng thái quan hệ. ${_controller.statsFailure!.message}',
                                onRetry: _controller.loading
                                    ? null
                                    : () => _controller.load(),
                              ),
                            _header(profile),
                            const SizedBox(height: 16),
                            _counts(profile),
                            const SizedBox(height: 16),
                            if (_controller.own)
                              OutlinedButton.icon(
                                onPressed:
                                    _controller.writable && !widget.changes.busy
                                    ? _edit
                                    : null,
                                icon: const Icon(Icons.edit_outlined),
                                label: const Text('Chỉnh sửa hồ sơ'),
                              )
                            else
                              _actions(),
                            const SizedBox(height: 16),
                            ListTile(
                              leading: const Icon(
                                Icons.workspace_premium_rounded,
                                color: Color(0xFFE5AB39),
                              ),
                              title: const Text('Huy hiệu'),
                              trailing: const Icon(Icons.chevron_right),
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => BadgesScreen.collection(
                                    userId: _controller.own ? null : profile.id,
                                  ),
                                ),
                              ),
                            ),
                            if (_controller.own && !_controller.fromCache)
                              BadgesScreen.collection(
                                key: ObjectKey(profile),
                                preview: true,
                              ),
                            const SizedBox(height: 16),
                            Card(
                              child: Column(
                                children: [
                                  if (_controller.own &&
                                      profile.text('role') == 'STUDENT')
                                    ListTile(
                                      leading: const Icon(
                                        Icons.school_outlined,
                                      ),
                                      title: const Text('Lớp học của tôi'),
                                      trailing: const Icon(Icons.chevron_right),
                                      onTap: () => Navigator.push(
                                        context,
                                        MaterialPageRoute<void>(
                                          builder: (_) => MyClassesScreen(
                                            changes: widget.changes,
                                          ),
                                        ),
                                      ),
                                    ),
                                  if (_controller.own &&
                                      profile.text('role') == 'LECTURER')
                                    ListTile(
                                      leading: const Icon(
                                        Icons.school_outlined,
                                      ),
                                      title: const Text(
                                        'Không gian giảng viên',
                                      ),
                                      subtitle: const Text(
                                        'Duyệt câu hỏi, tạo đề và lớp phụ trách',
                                      ),
                                      trailing: const Icon(Icons.chevron_right),
                                      onTap: () => Navigator.push(
                                        context,
                                        MaterialPageRoute<void>(
                                          builder: (workspaceContext) =>
                                              Scaffold(
                                                appBar: AppBar(
                                                  leading: IconButton(
                                                    tooltip: 'Quay lại',
                                                    icon:
                                                        const BackButtonIcon(),
                                                    onPressed: () =>
                                                        Navigator.of(
                                                          workspaceContext,
                                                        ).pop(),
                                                  ),
                                                  title: const Text(
                                                    'Không gian giảng viên',
                                                  ),
                                                ),
                                                body: const SafeArea(
                                                  child: AcademicWorkspace(),
                                                ),
                                              ),
                                        ),
                                      ),
                                    ),
                                  for (final sessions in <bool>[
                                    if (_controller.own &&
                                        profile.text('role') != 'LECTURER')
                                      true,
                                  ])
                                    ListTile(
                                      leading: Icon(
                                        sessions
                                            ? Icons.menu_book_outlined
                                            : Icons.article_outlined,
                                      ),
                                      title: Text(
                                        sessions ? 'Phiên đề xuất' : 'Bài viết',
                                      ),
                                      trailing: const Icon(Icons.chevron_right),
                                      enabled:
                                          !sessions ||
                                          (!_controller.fromCache &&
                                              _controller.failure == null),
                                      onTap: () => Navigator.push(
                                        context,
                                        MaterialPageRoute<void>(
                                          builder: (_) => ProfileContentScreen(
                                            userId: profile.id,
                                            changes: widget.changes,
                                            sessions: sessions,
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            _information(profile),
                            const SizedBox(height: 16),
                            Text(
                              'Bài viết',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            if (_controller.own) ...[
                              const SizedBox(height: 8),
                              ListTile(
                                leading: const Icon(Icons.block_outlined),
                                title: const Text('Danh sách chặn'),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => _people(RelationshipList.blocked),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
            ),
          ],
        );
      },
    );
    return widget.embedded
        ? body
        : Scaffold(
            appBar: AppBar(title: const Text('Hồ sơ')),
            body: SafeArea(child: body),
          );
  }

  void _viewImage(String? url) {
    final uri = Uri.tryParse(url ?? '');
    if (uri == null ||
        !uri.hasAuthority ||
        !['http', 'https'].contains(uri.scheme)) {
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MediaViewer(
          media: [PostMedia(url: url!, type: 'IMAGE')],
        ),
      ),
    );
  }

  Widget _timeline(UserProfile profile) {
    final theme = Theme.of(context);
    final cover = profile.text('cover_url') ?? '';
    final avatar = profile.text('avatar_url');
    final color = theme.brightness == Brightness.dark
        ? const Color(0xff101011)
        : theme.colorScheme.surface;
    final hasSessions = profile.text('role') == 'STUDENT';
    void details() {
      Navigator.push(
        context,
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            appBar: AppBar(title: const Text('Thông tin hồ sơ')),
            body: SafeArea(
              child: ListView(
                children: [
                  _information(profile),
                  if (_controller.own && profile.text('role') == 'STUDENT')
                    ListTile(
                      leading: const Icon(Icons.school_outlined),
                      title: const Text('Lớp học của tôi'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              MyClassesScreen(changes: widget.changes),
                        ),
                      ),
                    ),
                  if (_controller.own && profile.text('role') == 'LECTURER')
                    ListTile(
                      leading: const Icon(Icons.school_outlined),
                      title: const Text('Không gian giảng viên'),
                      subtitle: const Text(
                        'Duyệt câu hỏi, tạo đề và lớp phụ trách',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (workspaceContext) => Scaffold(
                            appBar: AppBar(
                              leading: IconButton(
                                tooltip: 'Quay lại',
                                icon: const BackButtonIcon(),
                                onPressed: () =>
                                    Navigator.of(workspaceContext).pop(),
                              ),
                              title: const Text('Không gian giảng viên'),
                            ),
                            body: const SafeArea(child: AcademicWorkspace()),
                          ),
                        ),
                      ),
                    ),

                  ListTile(
                    leading: const Icon(Icons.block_outlined),
                    title: const Text('Danh sách chặn'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _people(RelationshipList.blocked),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    Widget action(String label, VoidCallback? onTap) => TextButton(
      style: TextButton.styleFrom(
        backgroundColor: theme.colorScheme.surfaceContainerHighest,
        foregroundColor: theme.colorScheme.onSurface,
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
      ),
      onPressed: onTap,
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
    );
    return ColoredBox(
      color: color,
      child: ProfilePostsScreen(
        key: ValueKey(profile.id),
        userId: profile.id,
        changes: widget.changes,
        refreshHeader: () => _controller.load(),
        header: ColoredBox(
          color: color,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(
                children: [
                  if (cover.isEmpty)
                    Image.asset(
                      'assets/backgrounds/glass.png',
                      fit: BoxFit.cover,
                      width: double.infinity,
                      height: 158,
                      excludeFromSemantics: true,
                    )
                  else
                    InkWell(
                      onTap: () => _viewImage(cover),
                      child: Semantics(
                        label: 'Xem ảnh bìa',
                        button: true,
                        child: AppNetworkImage(
                          url: cover,
                          height: 158,
                          width: double.infinity,
                          memCacheWidth: 1080,
                        ),
                      ),
                    ),
                  Positioned(
                    top: 8 + MediaQuery.paddingOf(context).top,
                    right: 10,
                    child: Row(
                      children: [
                        GlassAction(
                          tooltip: 'Tìm bài viết',
                          icon: const Icon(Icons.search),
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute<void>(
                              builder: (_) => const PostSearchScreen(),
                            ),
                          ),
                        ),
                        GlassAction(
                          tooltip: 'Đoạn chat',
                          icon: const Icon(Icons.chat_bubble_outline_rounded),
                          onPressed: () =>
                              Navigator.pushNamed(context, '/conversations'),
                        ),
                        _settings(),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(top: 120),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(26),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(18, 16, 108, 4),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(
                            minHeight: 58,
                            minWidth: double.infinity,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                profile.name,
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 25,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                profile.roleLabel,
                                style: theme.textTheme.bodyMedium,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 16,
                    top: 110,
                    child: InkWell(
                      onTap: (avatar ?? '').isEmpty
                          ? null
                          : () => _viewImage(avatar),
                      child: Semantics(
                        label: 'Xem ảnh đại diện',
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: color,
                          ),
                          child: AppAvatar(
                            name: profile.name,
                            imageUrl: avatar,
                            size: 76,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_controller.loading) const AppLoadingLine(),
                    if (_message != null) SocialNotice(message: _message!),
                    if (_controller.fromCache || _controller.failure != null)
                      SocialNotice(
                        message:
                            _controller.failure?.message ??
                            'Đang hiển thị thông tin đã lưu trên máy.',
                        onRetry: _controller.loading
                            ? null
                            : () => _controller.load(),
                      ),
                    if (_controller.statsFailure != null)
                      SocialNotice(
                        message:
                            'Chưa tải được trạng thái quan hệ. ${_controller.statsFailure!.message}',
                        onRetry: _controller.loading
                            ? null
                            : () => _controller.load(),
                      ),

                    if ((profile.text('bio') ?? '').isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(profile.text('bio')!),
                      ),
                    _counts(profile),
                    Row(
                      children: [
                        Expanded(
                          child: action(
                            'Chỉnh sửa hồ sơ',
                            _controller.writable && !widget.changes.busy
                                ? _edit
                                : null,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(child: action('Xem thông tin', details)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (!_controller.fromCache)
                      BadgesScreen.collection(
                        key: ObjectKey(profile),
                        preview: true,
                      ),
                  ],
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: Container(
                      alignment: Alignment.center,
                      constraints: const BoxConstraints(minHeight: 48),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: theme.colorScheme.onSurface,
                            width: 2,
                          ),
                        ),
                      ),
                      child: const Text(
                        'Bài viết',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  if (hasSessions)
                    Expanded(
                      child: TextButton(
                        onPressed:
                            _controller.fromCache || _controller.failure != null
                            ? null
                            : () => Navigator.push(
                                context,
                                MaterialPageRoute<void>(
                                  builder: (_) => ProfileContentScreen(
                                    userId: profile.id,
                                    changes: widget.changes,
                                    sessions: true,
                                  ),
                                ),
                              ),
                        child: const Text(
                          'Phiên đề xuất',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => const BadgesScreen.collection(),
                        ),
                      ),
                      child: const Text('Huy hiệu'),
                    ),
                  ),
                ],
              ),
              const Divider(height: 1),
            ],
          ),
        ),
      ),
    );
  }

  Widget _settings() => GlassAction(
    tooltip: 'Cài đặt',
    icon: const Icon(Icons.settings_outlined),
    onPressed: () => Navigator.pushNamed(context, SettingsRoutes.settings),
  );

  Widget _header(UserProfile profile) {
    final cover = profile.text('cover_url') ?? '';
    final avatar = profile.text('avatar_url');
    final theme = Theme.of(context);
    return Column(
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            Padding(
              padding: EdgeInsets.only(bottom: cover.isEmpty ? 0 : 60),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: cover.isEmpty
                    ? ShaderMask(
                        blendMode: BlendMode.dstIn,
                        shaderCallback: (rect) => const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.transparent,
                            Colors.white,
                            Colors.transparent,
                          ],
                        ).createShader(rect),
                        child: Image.asset(
                          'assets/backgrounds/glass.png',
                          height: 112,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          excludeFromSemantics: true,
                        ),
                      )
                    : InkWell(
                        onTap: () => _viewImage(cover),
                        child: Semantics(
                          label: 'Xem ảnh bìa',
                          button: true,
                          child: AppNetworkImage(
                            url: cover,
                            height: 120,
                            width: double.infinity,
                            memCacheWidth: 1080,
                          ),
                        ),
                      ),
              ),
            ),
            Padding(
              padding: EdgeInsets.only(top: cover.isEmpty ? 0 : 80),
              child: InkWell(
                onTap: (avatar ?? '').isEmpty ? null : () => _viewImage(avatar),
                child: Semantics(
                  label: 'Xem ảnh đại diện',
                  button: true,
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: theme.colorScheme.surface,
                      border: Border.all(
                        color: theme.colorScheme.secondary,
                        width: 1.4,
                      ),
                    ),
                    padding: const EdgeInsets.all(2),
                    child: AppAvatar(
                      imageUrl: avatar,
                      name: profile.name,
                      size: 94,
                    ),
                  ),
                ),
              ),
            ),
            if (_controller.own)
              Positioned(top: 0, right: 0, child: _settings()),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          profile.name,
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall,
        ),
        Text(profile.roleLabel, style: theme.textTheme.bodySmall),
        if ((profile.text('bio') ?? '').isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text(profile.text('bio')!, textAlign: TextAlign.center),
          ),
      ],
    );
  }

  Widget _counts(UserProfile profile) {
    final stats = _controller.stats;
    final entries = [
      (
        RelationshipList.friends,
        stats?.friends ?? profile.count('friends_count'),
      ),
      (
        RelationshipList.followers,
        stats?.followers ?? profile.count('followers_count'),
      ),
      (
        RelationshipList.following,
        stats?.followingCount ?? profile.count('following_count'),
      ),
    ];
    if (widget.embedded && _controller.own) {
      return Wrap(
        spacing: 12,
        children: [
          for (final entry in entries)
            TextButton(
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
                textStyle: Theme.of(context).textTheme.bodySmall,
              ),
              onPressed: () => _people(entry.$1),
              child: Text(
                '${entry.$1 == RelationshipList.friends ? socialCountLabel(entry.$2) : entry.$2 ?? "—"} ${entry.$1.label.toLowerCase()}',
              ),
            ),
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final entry in entries)
          Expanded(
            child: TextButton(
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 1),
                foregroundColor: Theme.of(context).colorScheme.onSurface,
              ),
              onPressed: _controller.own ? () => _people(entry.$1) : null,
              child: Column(
                children: [
                  Text(
                    entry.$1 == RelationshipList.friends
                        ? socialCountLabel(entry.$2)
                        : entry.$2?.toString() ?? '—',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Text(
                    entry.$1.label,
                    style: Theme.of(context).textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _information(UserProfile profile) {
    final values = <String, String?>{
      'Khoa / trường': profile.text('school_faculty'),
      'Chuyên ngành': profile.text('major'),
      'Lớp': profile.text('class_name'),
      if (_controller.own) ...{
        'Email': profile.text('email'),
        'Mã sinh viên / giảng viên': profile.text('student_lecturer_code'),
        'Ngày sinh': birthLabel(profile.text('date_of_birth') ?? ''),
        'Múi giờ': zoneLabel(profile.text('timezone') ?? ''),
      },
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Giới thiệu', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            for (final entry in values.entries)
              if (entry.value != null && entry.value!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Text('${entry.key}: ${entry.value}'),
                ),
            if (values.values.every((value) => value == null || value.isEmpty))
              const Text('Chưa có thông tin giới thiệu.'),
          ],
        ),
      ),
    );
  }

  Widget _actions() {
    final stats = _controller.stats;
    final enabled =
        _controller.writable &&
        stats != null &&
        stats.blocked == false &&
        !widget.changes.busy;
    return Wrap(
      alignment: WrapAlignment.spaceEvenly,
      spacing: 4,
      runSpacing: 4,
      children: [
        if (stats?.isFriend == true)
          OutlinedButton.icon(
            onPressed: enabled ? () => _act(SocialAction.unfriend) : null,
            icon: const Icon(Icons.people_outline),
            label: const Text('Hủy kết bạn'),
          )
        else if (stats?.requestStatus == 'PENDING')
          if (_controller.requestDirection == FriendRequestDirection.sent)
            OutlinedButton(
              onPressed: enabled
                  ? () => _act(SocialAction.cancelRequest)
                  : null,
              child: const Text('Hủy lời mời'),
            )
          else if (_controller.requestDirection ==
              FriendRequestDirection.received)
            FilledButton(
              onPressed: enabled ? () => _act(SocialAction.accept) : null,
              child: const Text('Xác nhận'),
            )
          else
            const OutlinedButton(
              onPressed: null,
              child: Text('Lời mời kết bạn'),
            )
        else
          FilledButton.icon(
            onPressed: enabled ? () => _act(SocialAction.request) : null,
            icon: const Icon(Icons.person_add_outlined),
            label: const Text('Kết bạn'),
          ),
        OutlinedButton(
          onPressed: enabled && stats.isFollowing != null
              ? () => _act(
                  stats.isFollowing!
                      ? SocialAction.unfollow
                      : SocialAction.follow,
                )
              : null,
          child: Text(stats?.isFollowing == true ? 'Bỏ theo dõi' : 'Theo dõi'),
        ),
        OutlinedButton.icon(
          onPressed: enabled ? () => _act(SocialAction.block) : null,
          icon: const Icon(Icons.block),
          label: const Text('Chặn'),
        ),
      ],
    );
  }
}
