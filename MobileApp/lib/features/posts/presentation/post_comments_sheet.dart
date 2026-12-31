import 'dart:math';

import 'package:flutter/material.dart';

import '../../auth/data/services/auth_api_client.dart';
import '../data/post_comment_api.dart';

class PostCommentsSheet extends StatefulWidget {
  const PostCommentsSheet({
    super.key,
    required this.postId,
    required this.comments,
    this.commentCount,
    this.onCountChanged,
  });

  final String postId;
  final PostCommentsRepository comments;
  final int? commentCount;
  final ValueChanged<int>? onCountChanged;

  @override
  State<PostCommentsSheet> createState() => _PostCommentsSheetState();
}

enum _Action { edit, delete, hide }

class _PostCommentsSheetState extends State<PostCommentsSheet> {
  final _text = TextEditingController();
  final _focus = FocusNode();
  final _items = <PostComment>[];
  final _revealed = <String>{};
  CommentView _view = CommentView.standard;
  bool _canViewAll = false;
  PostComment? _parent;
  PostComment? _editing;
  String? _cursor;
  String? _requestId;
  String? _loadError;
  String? _draftRoot;
  bool _loading = false;
  bool _writing = false;
  bool _unavailable = false;
  bool _retryAppend = false;
  int? _commentCount;

  @override
  void initState() {
    super.initState();
    _commentCount = widget.commentCount;
    _load();
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _load({bool append = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _loadError = null;
      _retryAppend = append;
    });
    try {
      final page = await widget.comments.list(
        widget.postId,
        parentId: _parent?.id,
        cursor: append ? _cursor : null,
        view: _view,
      );
      if (!mounted) return;
      setState(() {
        if (!append) {
          _items.clear();
          _revealed.clear();
        }
        _canViewAll = page.canViewAll;
        _commentCount = page.commentCount ?? _commentCount;
        for (final item in page.items) {
          _put(item);
        }
        _cursor = page.nextCursor;
        _unavailable = false;
      });
      if (page.commentCount case final count?) {
        widget.onCountChanged?.call(count);
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _unavailable = _accessLost(error);
        if (_unavailable) _items.clear();
        _loadError = _unavailable
            ? 'Bình luận hiện không khả dụng.'
            : 'Không thể tải bình luận.';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _refreshCount() async {
    final PostCommentPage page;
    try {
      page = await widget.comments.list(widget.postId, limit: 1);
    } catch (_) {
      // A later list load can refresh the total after a successful write.
      return;
    }
    if (page.commentCount case final count?) {
      if (mounted) setState(() => _commentCount = count);
      widget.onCountChanged?.call(count);
    }
  }

  bool _accessLost(Object error) =>
      error is AuthApiException &&
      const [401, 403, 404].contains(error.statusCode);

  void _changeView(CommentView view) {
    if (view == _view) return;
    setState(() {
      _view = view;
      _items.clear();
      _cursor = null;
      _revealed.clear();
      if (_editing != null) {
        _editing = null;
        _text.clear();
      }
    });
    _load();
  }

  void _switchThread(PostComment? parent) {
    if (_loading || _writing) return;
    _focus.unfocus();
    setState(() {
      if (_parent == null && _editing == null) _draftRoot = _text.text;
      _parent = parent;
      _editing = null;
      _requestId = null;
      _text.text = parent == null ? _draftRoot ?? '' : '';
      _items.clear();
      _cursor = null;
      _unavailable = false;
    });
    _load();
  }

  void _put(PostComment item) {
    _items.removeWhere((current) => current.id == item.id);
    _items.add(item);
    _items.sort((a, b) {
      final time = a.createdAt.compareTo(b.createdAt);
      final order = time == 0 ? a.id.compareTo(b.id) : time;
      return _parent == null ? -order : order;
    });
  }

  bool _matchesView(PostComment item) =>
      switch ((item.moderationStatus, item.displayLevel)) {
        ('APPROVED', 'HATE') => _view == CommentView.all,
        ('APPROVED', 'OFFENSIVE') => _view != CommentView.standard,
        _ => true,
      };

  PostComment? get _composerModeration => _items
      .where(
        (item) =>
            item.id == _editing?.id &&
            item.moderationAction != null &&
            item.body == _text.text.trim(),
      )
      .firstOrNull;

  Future<void> _submit() async {
    final body = _text.text.trim();
    if (_writing ||
        _loading ||
        _unavailable ||
        body.isEmpty ||
        _composerModeration != null) {
      return;
    }
    if (body.runes.length > 1000) {
      _notice('Bình luận tối đa 1.000 ký tự.');
      return;
    }
    final editing = _editing;
    setState(() => _writing = true);
    try {
      final item = editing == null
          ? await widget.comments.create(
              widget.postId,
              _requestId ??= _newRequestId(),
              body,
              parentId: _parent?.id,
              view: _view,
            )
          : await widget.comments.edit(
              widget.postId,
              editing.id,
              body,
              view: _view,
            );
      _applyWrite(item, updateComposer: true);
      await _refreshCount();
    } catch (error) {
      _writeError(error, 'Không thể lưu bình luận. Hãy thử lại.');
    } finally {
      if (mounted) setState(() => _writing = false);
    }
  }

  void _applyWrite(PostComment item, {required bool updateComposer}) {
    if (!mounted) return;
    setState(() {
      _revealed.remove(item.id);
      if (_matchesView(item)) {
        _put(item);
      } else {
        _items.removeWhere((current) => current.id == item.id);
      }
      if (updateComposer) {
        _requestId = null;
        if (item.moderationAction != null) {
          _editing = item;
          _text.text = item.body;
        } else {
          _editing = null;
          _text.clear();
          if (_parent == null) _draftRoot = null;
        }
      }
    });
    if (updateComposer) _focus.unfocus();
    if (!_matchesView(item)) {
      _notice('Bình luận được hiển thị ở chế độ xem phù hợp.');
    }
  }

  Future<void> _moderate(PostComment item, CommentAuthorAction action) async {
    if (_writing || _loading) return;
    final updateComposer = _composerModeration?.id == item.id;
    final review = action == CommentAuthorAction.requestReview;
    setState(() => _writing = true);
    try {
      final updated = await widget.comments.moderate(
        widget.postId,
        item,
        action,
        view: _view,
      );
      _applyWrite(updated, updateComposer: updateComposer);
      if (!review) await _refreshCount();
    } on AuthApiException catch (error) {
      if (error.statusCode == 409) {
        await _load();
        _notice('Bình luận đã thay đổi. Hãy kiểm tra lại nội dung.');
      } else {
        _writeError(error, 'Không thể hoàn tất thao tác. Hãy thử lại.');
      }
    } catch (error) {
      _writeError(error, 'Không thể hoàn tất thao tác. Hãy thử lại.');
    } finally {
      if (mounted) setState(() => _writing = false);
    }
  }

  Future<void> _act(PostComment item, _Action action) async {
    if (_writing || _loading) return;
    if (action == _Action.edit) {
      setState(() {
        _editing = item;
        _text.value = TextEditingValue(
          text: item.body,
          selection: TextSelection.collapsed(offset: item.body.length),
        );
        _requestId = null;
      });
      _focus.requestFocus();
      return;
    }
    final hide = action == _Action.hide;
    final label = hide ? 'Ẩn bình luận' : 'Xóa bình luận';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$label?'),
        content: item.replyCount == 0
            ? null
            : const Text('Các trả lời trong chuỗi này cũng sẽ bị ẩn.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Hủy'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(hide ? 'Ẩn' : 'Xóa'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    setState(() => _writing = true);
    try {
      if (hide) {
        await widget.comments.hide(widget.postId, item.id);
      } else {
        await widget.comments.delete(widget.postId, item.id);
      }
      if (mounted) {
        setState(() {
          _items.removeWhere((current) => current.id == item.id);
          if (_editing?.id == item.id) {
            _editing = null;
            _text.clear();
          }
        });
      }
      await _refreshCount();
    } catch (error) {
      _writeError(error, 'Không thể cập nhật bình luận. Hãy thử lại.');
    } finally {
      if (mounted) setState(() => _writing = false);
    }
  }

  void _writeError(Object error, String message) {
    if (!mounted) return;
    if (_accessLost(error)) {
      _load();
    }
    _notice(message);
  }

  void _notice(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final parent = _parent;
    final moderation = _composerModeration;
    final count = _commentCount;
    final title = count == null || _unavailable
        ? 'Bình luận'
        : 'Bình luận ($count)';
    final locked = _writing || _loading;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: FractionallySizedBox(
          heightFactor: 0.86,
          child: Column(
            children: [
              ListTile(
                leading: parent == null
                    ? null
                    : IconButton(
                        tooltip: 'Về danh sách bình luận',
                        onPressed: locked ? null : () => _switchThread(null),
                        icon: const Icon(Icons.arrow_back),
                      ),
                title: Text(parent == null ? title : 'Trả lời'),
                trailing: IconButton(
                  tooltip: 'Đóng',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ),
              if (parent == null &&
                  (!_unavailable || _view != CommentView.standard))
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: DropdownButton<CommentView>(
                    isExpanded: true,
                    value: _view,
                    onChanged: locked ? null : (view) => _changeView(view!),
                    items: [
                      const DropdownMenuItem(
                        value: CommentView.standard,
                        child: Text('Hiển thị mặc định'),
                      ),
                      const DropdownMenuItem(
                        value: CommentView.expanded,
                        child: Text('Xem bình luận có thể gây khó chịu'),
                      ),
                      if (_canViewAll || _view == CommentView.all)
                        const DropdownMenuItem(
                          value: CommentView.all,
                          child: Text('Xem tất cả'),
                        ),
                    ],
                  ),
                ),
              if (parent != null && !_unavailable)
                ListTile(
                  title: Text(
                    parent.authorName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    parent.body,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              if (_loading) const LinearProgressIndicator(),
              Expanded(
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (final item in _items)
                      if (item.id != moderation?.id) _commentTile(item, locked),
                    if (_loadError case final error?)
                      ListTile(
                        title: Text(error),
                        trailing: TextButton(
                          onPressed: locked
                              ? null
                              : () => _load(append: _retryAppend),
                          child: const Text('Thử lại'),
                        ),
                      )
                    else if (_cursor != null)
                      TextButton(
                        onPressed: locked ? null : () => _load(append: true),
                        child: const Text('Xem thêm'),
                      )
                    else if (!_loading && _items.isEmpty)
                      ListTile(
                        title: Text(
                          parent == null
                              ? 'Chưa có bình luận.'
                              : 'Chưa có trả lời.',
                        ),
                      ),
                  ],
                ),
              ),
              if (!_unavailable && moderation != null && keyboard == 0)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: _moderationControls(moderation, locked),
                ),
              if (!_unavailable) _composer(locked),
            ],
          ),
        ),
      ),
    );
  }

  Widget _commentTile(PostComment item, bool locked) {
    final concealed =
        item.displayLevel == 'HATE' && !_revealed.contains(item.id);
    final date = item.createdAt.toLocal();
    final time = MaterialLocalizations.of(context).formatShortDate(date);
    return ListTile(
      title: Text(
        item.authorName,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (concealed)
            TextButton(
              onPressed: locked
                  ? null
                  : () => setState(() => _revealed.add(item.id)),
              child: const Text('Hiện bình luận thù ghét'),
            )
          else
            Text(item.body),
          if (item.moderationStatus == 'PENDING_REVIEW')
            const Text('Đang chờ duyệt'),
          if (item.moderationStatus == 'UNKNOWN' &&
              item.moderationAction == null)
            const Text('Bình luận chưa được hiển thị'),
          if (item.moderationStatus == 'REJECTED') const Text('Đã bị từ chối'),
          if (item.canEdit && item.id != _editing?.id)
            _moderationControls(item, locked),
          Text(item.editedAt == null ? time : '$time · Đã sửa'),
          if (!concealed &&
              _parent == null &&
              item.moderationStatus == 'APPROVED')
            TextButton(
              onPressed: locked ? null : () => _switchThread(item),
              child: Text(
                item.replyCount == 0
                    ? 'Trả lời'
                    : 'Trả lời (${item.replyCount})',
              ),
            ),
        ],
      ),
      trailing: !concealed && (item.canEdit || item.canHide)
          ? PopupMenuButton<_Action>(
              tooltip: 'Thao tác bình luận',
              enabled: !locked,
              onSelected: (action) => _act(item, action),
              itemBuilder: (_) => [
                if (item.canEdit) ...const [
                  PopupMenuItem(value: _Action.edit, child: Text('Sửa')),
                  PopupMenuItem(value: _Action.delete, child: Text('Xóa')),
                ],
                if (item.canHide)
                  const PopupMenuItem(value: _Action.hide, child: Text('Ẩn')),
              ],
            )
          : null,
    );
  }

  Widget _moderationControls(PostComment item, bool locked) {
    final state = item.moderationAction;
    final message = switch (state) {
      'CONFIRM' => 'Bình luận có thể chứa từ ngữ nhạy cảm.',
      'UNCERTAIN_CONFIRM' => 'Hệ thống chưa chắc về nội dung bình luận này.',
      'BLOCKED' =>
        'Bình luận chưa được gửi vì có thể chứa nội dung công kích người khác.',
      'UNCERTAIN_BLOCKED' =>
        'Hệ thống chưa xác định được bình luận này có phù hợp hay không.',
      'SHORTEN' => 'Hãy rút gọn bình luận để hệ thống có thể kiểm tra đầy đủ.',
      'RETRY' =>
        'Hiện chưa thể kiểm tra bình luận. Nội dung của bạn vẫn được giữ lại.',
      'PENDING' => 'Đang kiểm tra bình luận.',
      'PUBLISH' => 'Yêu cầu đã được chấp thuận. Bạn có thể đăng bình luận.',
      _ => null,
    };
    if (message == null && !item.canRequestReview && !item.reviewRequested) {
      return const SizedBox.shrink();
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (message != null) Text(message),
        Wrap(
          children: [
            if (state != null && state != 'PENDING' && state != 'PUBLISH')
              TextButton(
                onPressed: locked ? null : () => _act(item, _Action.edit),
                child: const Text('Chỉnh sửa'),
              ),
            if (state == 'CONFIRM' ||
                state == 'UNCERTAIN_CONFIRM' ||
                state == 'PUBLISH')
              TextButton(
                onPressed: locked
                    ? null
                    : () => _moderate(item, CommentAuthorAction.confirm),
                child: Text(state == 'PUBLISH' ? 'Đăng bình luận' : 'Vẫn gửi'),
              ),
            if (state == 'RETRY')
              TextButton(
                onPressed: locked
                    ? null
                    : () => _moderate(item, CommentAuthorAction.retry),
                child: const Text('Thử lại'),
              ),
            if (state == 'PENDING')
              TextButton(
                onPressed: locked ? null : () => _load(),
                child: const Text('Cập nhật'),
              ),
            if (item.canRequestReview && !item.reviewRequested)
              TextButton(
                onPressed: locked
                    ? null
                    : () => _moderate(item, CommentAuthorAction.requestReview),
                child: const Text('Yêu cầu xem xét lại'),
              ),
          ],
        ),
        if (item.reviewRequested && item.canRequestReview)
          const Text('Đã gửi yêu cầu xem xét'),
      ],
    );
  }

  Widget _composer(bool locked) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 12),
      child: Row(
        children: [
          if (_editing != null)
            IconButton(
              tooltip: 'Hủy sửa',
              onPressed: locked
                  ? null
                  : () => setState(() {
                      _editing = null;
                      _text.clear();
                    }),
              icon: const Icon(Icons.close),
            ),
          Expanded(
            child: TextField(
              key: const ValueKey('comment-composer'),
              controller: _text,
              focusNode: _focus,
              enabled: !_writing,
              maxLength: 1000,
              maxLines: 3,
              minLines: 1,
              onChanged: (_) => setState(() => _requestId = null),
              decoration: InputDecoration(
                hintText: _editing != null
                    ? 'Sửa bình luận…'
                    : _parent != null
                    ? 'Viết trả lời…'
                    : 'Viết bình luận…',
                counterText: '',
              ),
            ),
          ),
          IconButton(
            tooltip: _editing == null ? 'Gửi bình luận' : 'Lưu chỉnh sửa',
            onPressed: locked || _composerModeration != null ? null : _submit,
            icon: Icon(_editing == null ? Icons.send_outlined : Icons.check),
          ),
        ],
      ),
    );
  }

  String _newRequestId() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-${hex.substring(16, 20)}-${hex.substring(20)}';
  }
}
