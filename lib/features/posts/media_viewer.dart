import 'dart:async';

import '../../core/widgets/photo_viewer.dart';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../../core/widgets/app_network_image.dart';
import '../../core/widgets/app_states.dart';
import 'post_models.dart';

class MediaViewer extends StatefulWidget {
  const MediaViewer({super.key, required this.media, this.initial = 0});
  final List<PostMedia> media;
  final int initial;
  @override
  State<MediaViewer> createState() => _MediaViewerState();
}

class _MediaViewerState extends State<MediaViewer> {
  late final PageController _pages = PageController(
    initialPage: widget.initial,
  );
  late int _index = widget.initial;
  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      automaticallyImplyLeading: widget.media[_index].isVideo,
      actions: [
        if (!widget.media[_index].isVideo)
          const Padding(
            padding: EdgeInsets.only(right: 12),
            child: PhotoCloseButton(),
          ),
      ],
      title: Text('${_index + 1}/${widget.media.length}'),
    ),
    body: PageView.builder(
      controller: _pages,
      itemCount: widget.media.length,
      onPageChanged: (v) => setState(() => _index = v),
      itemBuilder: (context, i) => widget.media[i].isVideo
          ? PostVideo(
              url: widget.media[i].url,
              thumbnail: widget.media[i].thumbnail,
              active: i == _index,
            )
          : SwipePhoto(
              child: Center(
                child: AppNetworkImage(
                  url: widget.media[i].url,
                  fit: BoxFit.contain,
                ),
              ),
            ),
    ),
  );
}

class PostVideo extends StatefulWidget {
  const PostVideo({
    super.key,
    required this.url,
    this.thumbnail,
    required this.active,
  });
  final String url;
  final String? thumbnail;
  final bool active;
  @override
  State<PostVideo> createState() => _PostVideoState();
}

class _PostVideoState extends State<PostVideo> with WidgetsBindingObserver {
  VideoPlayerController? _controller;
  String? _error;
  int _generation = 0;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    final old = _controller;
    _controller = null;
    if (old != null) await old.dispose();
    if (!mounted) return;
    setState(() => _error = null);
    final next = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    _controller = next;
    try {
      await next.initialize().timeout(const Duration(seconds: 20));
      if (!mounted || generation != _generation) return;
      next.addListener(_changed);
      if (widget.active &&
          ModalRoute.isCurrentOf(context) != false &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        unawaited(next.play());
      }
      setState(() {});
    } catch (_) {
      if (mounted && generation == _generation) {
        setState(
          () => _error = 'Không tải được video. Video cần kết nối mạng; hãy thử lại khi có Internet.',
        );
      }
    }
  }

  (bool, bool, bool)? _controls;
  void _changed() {
    final v = _controller?.value;
    if (v == null) return;
    final next = (v.isPlaying, v.isBuffering, v.hasError);
    if (next == _controls) return;
    _controls = next;
    if (!mounted) return;
    if (_controller?.value.hasError == true) {
      _error = 'Video bị gián đoạn. Kiểm tra kết nối rồi thử lại.';
    }
    setState(() {});
  }

  @override
  void didUpdateWidget(PostVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!widget.active) {
      unawaited(_controller?.pause());
    } else if (!oldWidget.active && _controller?.value.isInitialized == true) {
      unawaited(_controller?.play());
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) unawaited(_controller?.pause());
  }

  @override
  void dispose() {
    ++_generation;
    WidgetsBinding.instance.removeObserver(this);
    _controller?.removeListener(_changed);
    unawaited(_controller?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    if (_error != null) return AppErrorState(message: _error!, onRetry: _load);
    if (c == null || !c.value.isInitialized) {
      return Stack(
        fit: StackFit.expand,
        children: [
          if (widget.thumbnail?.isNotEmpty == true)
            AppNetworkImage(url: widget.thumbnail, fit: BoxFit.contain),
          const AppLoadingState(),
        ],
      );
    }
    return Center(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            AspectRatio(
              aspectRatio: c.value.aspectRatio > 0
                  ? c.value.aspectRatio
                  : 16 / 9,
              child: VideoPlayer(c),
            ),
            VideoProgressIndicator(
              c,
              allowScrubbing: true,
              padding: const EdgeInsets.all(16),
            ),
            if (c.value.isBuffering) const AppLoadingLine(),
            IconButton.filled(
              tooltip: c.value.isPlaying ? 'Tạm dừng' : 'Phát video',
              onPressed: () => c.value.isPlaying ? c.pause() : c.play(),
              icon: Icon(c.value.isPlaying ? Icons.pause : Icons.play_arrow),
            ),
          ],
        ),
      ),
    );
  }
}
