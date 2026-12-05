import '../question_bank/question_bank_cache.dart';

/// Reuse encrypted storage, limiting lecturer resources to 30 per account.
class LecturerCache extends QuestionBankCache {
  LecturerCache({required super.drafts, required super.legacy});
  Future<void> _queue = Future.value();
  static const _indexName = 'lecturer/cache-index';
  @override
  Future<void> write({
    required String userId,
    required String resource,
    required Object? data,
  }) {
    final next = _queue.then((_) async {
      final index = await drafts.read(userId: userId, name: _indexName);
      final resources =
          (index?['resources'] is List
                  ? (index!['resources'] as List).whereType<String>()
                  : <String>[])
              .toSet()
              .toList();
      await super.write(userId: userId, resource: resource, data: data);
      resources.remove(resource);
      resources.add(resource);
      while (resources.length > 30) {
        await super.remove(userId: userId, resource: resources.removeAt(0));
      }
      await drafts.save(
        userId: userId,
        name: _indexName,
        data: {'resources': resources},
      );
    });
    _queue = next.catchError((Object _) {});
    return next;
  }
}
