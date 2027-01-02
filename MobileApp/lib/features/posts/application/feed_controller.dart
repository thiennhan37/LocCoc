import 'dart:async';
import 'package:flutter/foundation.dart';
import '../data/feed_api.dart';
import '../../auth/data/services/auth_api_client.dart';

class FeedController extends ChangeNotifier {
  FeedController(this.api);
  final FeedApi api;
  List<FeedPost> _items = [];
  List<FeedPost> get items => List.unmodifiable(_items);
  bool loading = false;
  bool _checkingLatest = false;
  bool _disposed = false;
  String? error;
  String? _cursor;
  bool get hasMore => _cursor != null;
  int _generation = 0;
  int _imageIndex = 0;
  int _imageRevision = 0;
  bool _prefetching = false;
  final _seen = <String>{};
  final _pendingSeen = <String, Future<bool>>{};
  final _commentCounts = <String, int>{};
  bool isSeen(FeedPost post) => post.seen || _seen.contains(post.id);
  int? commentCount(FeedPost post) =>
      _commentCounts[post.id] ?? post.commentCount;

  void updateCommentCount(FeedPost post, int count) {
    if (_disposed || commentCount(post) == count || !_items.contains(post)) {
      return;
    }
    _commentCounts[post.id] = count;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> refresh() async {
    if (_disposed) return;
    if (api case FeedImageCache cache) cache.clearImages();
    final version = ++_generation;
    _items = [];
    _imageIndex = 0;
    _imageRevision++;
    _cursor = null;
    _seen.clear();
    _commentCounts.clear();
    error = null;
    loading = true;
    _notify();
    await _load(version, null);
  }

  /// Check for a new snapshot without clearing the visible card during I/O.
  Future<void> refreshLatest({required bool Function() canApply}) async {
    if (_disposed || loading || _checkingLatest || !canApply()) return;
    final version = _generation;
    _checkingLatest = true;
    final FeedPage page;
    try {
      page = await api.page();
    } catch (_) {
      // A transient failure should leave the current feed and retry UI intact.
      return;
    } finally {
      _checkingLatest = false;
    }
    if (_disposed || version != _generation || !canApply()) return;

    final ids = <String>{};
    final latest = page.data.where((post) => ids.add(post.id)).toList();
    final sameHead = listEquals(
      ids.toList(),
      _items.take(latest.length).map((post) => post.id).toList(),
    );
    final hasTail = _items.length > latest.length || hasMore;
    if (sameHead && hasTail == (page.nextCursor != null) && error == null) {
      return;
    }

    // A cursor belongs to one snapshot. Even a full page of new posts must
    // lead into its own next page, without a gap before the previous head.
    _items = latest;
    _cursor = page.nextCursor;
    error = null;
    prepareImages(0);
    _notify();
  }

  Future<void> loadMore() async {
    if (_disposed || loading || !hasMore) return;
    loading = true;
    error = null;
    _notify();
    await _load(++_generation, _cursor);
  }

  Future<void> _load(int version, String? cursor) async {
    try {
      final page = await api.page(cursor: cursor);
      if (_disposed || version != _generation) return;
      final ids = _items.map((p) => p.id).toSet();
      _items = [..._items, ...page.data.where((p) => ids.add(p.id))];
      _cursor = page.nextCursor;
      prepareImages(_imageIndex);
    } catch (failure) {
      if (!_disposed &&
          version == _generation &&
          cursor != null &&
          failure is AuthApiException &&
          failure.statusCode == 400) {
        await refresh();
        return;
      }
      if (!_disposed && version == _generation) {
        error = 'Không tải được bài đăng. Hãy thử lại.';
      }
    } finally {
      if (!_disposed && version == _generation) {
        loading = false;
        _notify();
      }
    }
  }

  /// Warm the visible photo and two ahead without holding up metadata or views.
  void prepareImages(int index) {
    if (_disposed || api is! ProtectedFeedImages || _items.isEmpty) return;
    _imageIndex = index < 0 ? 0 : index;
    _imageRevision++;
    if (!_prefetching) unawaited(_prefetchImages());
  }

  Future<void> _prefetchImages() async {
    _prefetching = true;
    try {
      while (!_disposed && _items.isNotEmpty) {
        final version = _generation;
        final revision = _imageRevision;
        final window = _items.skip(_imageIndex).take(3).toList();
        await Future.wait(
          window.map((post) async {
            if (post.mediaType != 0) return;
            try {
              await (api as ProtectedFeedImages).image(post.mediaKey);
            } catch (_) {
              // Background failures never prevent the visible card from retrying.
            }
          }),
        );
        if (_disposed ||
            (version == _generation && revision == _imageRevision)) {
          return;
        }
      }
    } finally {
      _prefetching = false;
    }
  }

  Future<bool> markSeen(String id) {
    if (_disposed) return Future.value(false);
    if (_seen.contains(id) || _items.any((p) => p.id == id && p.seen)) {
      return Future.value(true);
    }
    return _pendingSeen.putIfAbsent(id, () => _writeSeen(id));
  }

  Future<bool> _writeSeen(String id) async {
    try {
      await api.seen(id);
      if (!_disposed) {
        _seen.add(id);
        _notify();
      }
      return true;
    } catch (_) {
      return false;
    } finally {
      _pendingSeen.remove(id);
    }
  }

  @override
  void dispose() {
    if (api case FeedImageCache cache) cache.clearImages();
    _disposed = true;
    _generation++;
    super.dispose();
  }
}
