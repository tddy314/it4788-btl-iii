import 'package:it4788_btl/core/widgets/sqb_refresh.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/errors/app_failure.dart';
import '../../core/widgets/app_states.dart';
import 'lecturer_repository.dart';

/// Bounded cursor lists, disk cache and stale-request guards for lecturer pages.
class LecturerResource extends StatefulWidget {
  const LecturerResource({
    super.key,
    required this.repository,
    required this.path,
    required this.builder,
    this.query = const {},
    this.paged = false,
    this.cacheName,
    this.controller,
  });
  final LecturerRepository repository;
  final String path;
  final Record query;
  final bool paged;
  final String? cacheName;
  final LecturerResourceController? controller;
  final Widget Function(BuildContext, Object?, Future<void> Function()) builder;
  @override
  State<LecturerResource> createState() => _LecturerResourceState();
}

class LecturerResourceController {
  Future<void> Function()? refresh;
}

class _LecturerResourceState extends State<LecturerResource> {
  Object? _data;
  String? _message;
  bool _busy = true, _cached = false;
  int _generation = 0;
  String get _key => widget.cacheName ?? 'lecturer/${widget.path}';
  @override
  void initState() {
    super.initState();
    widget.controller?.refresh = _load;
    unawaited(_load(restore: true));
  }

  @override
  void didUpdateWidget(LecturerResource oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?.refresh = null;
      widget.controller?.refresh = _load;
    }
  }

  bool _active(int generation) =>
      mounted && generation == _generation && widget.repository.lease.active;

  Future<void> _load({bool restore = false, bool more = false}) async {
    if (more && _busy) return;
    final generation = ++_generation;
    final old = _data;
    final pagination = old is Map ? old['pagination'] : null;
    final cursor = more && pagination is Map ? pagination['after'] : null;
    setState(() {
      _busy = true;
      _message = null;
    });
    if (restore) {
      try {
        final entry = await widget.repository.cache.read(
          userId: widget.repository.lease.userId,
          resource: _key,
        );
        if (!_active(generation)) return;
        if (entry != null) {
          validateLecturerData(widget.path, entry.data);
          setState(() {
            _data = entry.data;
            _cached = true;
          });
        }
      } catch (_) {
        /* Disk failure must not block server reads. */
      }
    }
    try {
      Object? next = await widget.repository.read(
        widget.path,
        query: {
          ...widget.query,
          if (widget.paged) 'limit': 20,
          if (more && cursor != null) 'after': cursor,
        },
      );
      if (!_active(generation)) return;
      if (widget.paged) {
        final page = lecturerObject(next);
        final items = lecturerItems(page['items']);
        final paging = lecturerObject(page['pagination']);
        if (paging['has_next'] == true &&
            (paging['after'] == null || (more && paging['after'] == cursor))) {
          throw AppFailure.invalidData;
        }
        if (more) {
          final previous = lecturerItems(lecturerObject(old)['items']);
          final merged = <Object?, Record>{};
          for (final row in [...previous, ...items]) {
            final id = row['session_id'] ?? row['exam_id'];
            merged[lecturerId(id)] = row;
          }
          next = {...page, 'items': merged.values.take(200).toList()};
        }
      }
      setState(() {
        _data = next;
        _cached = false;
      });
      try {
        await widget.repository.cache.write(
          userId: widget.repository.lease.userId,
          resource: _key,
          data: next,
        );
      } catch (_) {
        /* A successful read stays successful if cache is full. */
      }
    } catch (error) {
      if (!_active(generation)) return;
      final revoked =
          error is AppFailure &&
          [
            FailureKind.forbidden,
            FailureKind.notFound,
            FailureKind.unauthorized,
          ].contains(error.kind);
      if (revoked) {
        _data = null;
        try {
          await widget.repository.cache.remove(
            userId: widget.repository.lease.userId,
            resource: _key,
          );
        } catch (_) {}
      }
      if (!_active(generation)) return;
      setState(() {
        _message = lecturerError(error);
        _cached = _data != null;
      });
    } finally {
      if (_active(generation)) setState(() => _busy = false);
    }
  }

  @override
  void dispose() {
    ++_generation;
    widget.controller?.refresh = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.repository.lease.active) return const SizedBox.shrink();
    if (_data == null) {
      return _busy
          ? const AppLoadingState(message: 'Đang tải…')
          : AppErrorState(
              message: _message ?? 'Không có dữ liệu.',
              onRetry: _load,
            );
    }
    final page = _data is Map ? _data as Map : null;
    final paging = page?['pagination'];
    final canMore =
        widget.paged &&
        paging is Map &&
        paging['has_next'] == true &&
        lecturerItems(page!['items']).length < 200;
    return Column(
      children: [
        if (_message != null || _cached)
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              _message ?? 'Đang hiển thị dữ liệu đã lưu trên thiết bị.',
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        if (_busy) const AppLoadingLine(),
        Expanded(
          child: SqbRefresh(
            onRefresh: _load,
            child: widget.builder(context, _data, _load),
          ),
        ),
        if (canMore)
          TextButton(
            onPressed: _busy ? null : () => _load(more: true),
            child: const Text('Tải thêm'),
          ),
      ],
    );
  }
}
