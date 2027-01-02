import 'dart:math';

import 'package:flutter/material.dart';

import '../../../core/theme/lc_tokens.dart';
import '../../../core/theme/phosphor_icons.dart';
import '../../../core/widgets/lc_widgets.dart';
import '../../../core/widgets/user_avatar.dart';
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
    const replies = 'Các trả lời trong chuỗi này cũng sẽ bị ẩn.';
    final t = context.lc;
    final confirmed = hide
        ? await showLcConfirmSheet(
            context,
            leading: LcBadgedAvatar(
              icon: PhosphorIconsFill.eyeSlash,
              avatar: UserAvatar(displayName: item.authorName, size: 72),
            ),
            title: 'Ẩn bình luận của ${item.authorName}?',
            message: item.replyCount == 0
                ? 'Bình luận sẽ không còn hiển thị với mọi người.'
                : replies,
            confirmLabel: 'Ẩn bình luận',
            confirmKey: const ValueKey('confirm-hide-comment'),
          )
        : await showLcConfirmSheet(
            context,
            leading: Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: t.dangerSoft,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Icon(PhosphorIconsRegular.trash, color: t.danger),
            ),
            title: 'Xóa bình luận?',
            subtitle: '“${item.body}” sẽ bị xóa và không thể khôi phục.',
            message: item.replyCount == 0 ? '' : replies,
            confirmLabel: 'Xóa bình luận',
            confirmKey: const ValueKey('confirm-delete-comment'),
            danger: true,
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
    final t = context.lc;
    final parent = _parent;
    final moderation = _composerModeration;
    final count = _commentCount;
    final locked = _writing || _loading;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: keyboard),
        child: FractionallySizedBox(
          heightFactor: 0.86,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Row(
                  children: [
                    if (parent != null) ...[
                      LcCircleButton(
                        tooltip: 'Về danh sách bình luận',
                        icon: PhosphorIconsRegular.arrowLeft,
                        size: 40,
                        onPressed: locked ? null : () => _switchThread(null),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          text: parent == null ? 'Bình luận' : 'Trả lời',
                          children: [
                            if (parent == null &&
                                count != null &&
                                !_unavailable)
                              TextSpan(
                                text: ' $count',
                                style: TextStyle(color: t.accent),
                              ),
                          ],
                        ),
                        style: LcType.barTitle.copyWith(
                          color: t.text,
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    LcCircleButton(
                      tooltip: 'Đóng',
                      icon: PhosphorIconsBold.x,
                      size: 40,
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
              ),
              if (parent == null &&
                  (!_unavailable || _view != CommentView.standard))
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Row(
                    children: [
                      _viewMenu(locked),
                      const Spacer(),
                      if (_canViewAll)
                        const LcStatusPill(
                          label: 'Chủ bài',
                          tone: LcTone.accent,
                          icon: PhosphorIconsRegular.shieldCheck,
                        ),
                    ],
                  ),
                ),
              if (_loading)
                LinearProgressIndicator(minHeight: 2, color: t.accent),
              Expanded(
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  children: [
                    if (parent != null && !_unavailable)
                      _commentTile(parent, locked, highlighted: true),
                    for (final item in _items)
                      if (item.id != moderation?.id)
                        parent == null
                            ? _commentTile(item, locked)
                            : Container(
                                margin: const EdgeInsets.only(left: 22),
                                padding: const EdgeInsets.only(left: 12),
                                decoration: BoxDecoration(
                                  border: Border(
                                    left: BorderSide(color: t.line, width: 2),
                                  ),
                                ),
                                child: _commentTile(item, locked),
                              ),
                    if (_loadError case final error?)
                      LcNotice(
                        tone: LcTone.danger,
                        icon: PhosphorIconsFill.warningCircle,
                        message: error,
                        actions: [
                          TextButton(
                            onPressed: locked
                                ? null
                                : () => _load(append: _retryAppend),
                            child: const Text('Thử lại'),
                          ),
                        ],
                      )
                    else if (_cursor != null)
                      TextButton(
                        onPressed: locked ? null : () => _load(append: true),
                        child: const Text('Xem thêm'),
                      )
                    else if (!_loading && _items.isEmpty)
                      parent == null
                          ? LcEmptyState(
                              framed: true,
                              icon: PhosphorIconsRegular.chatCenteredText,
                              title: 'Chưa có bình luận',
                              message:
                                  'Hãy là người đầu tiên nói gì đó về bức ảnh này.',
                            )
                          : Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                'Chưa có trả lời',
                                textAlign: TextAlign.center,
                                style: LcType.body.copyWith(color: t.text2),
                              ),
                            ),
                  ],
                ),
              ),
              if (!_unavailable && moderation != null && keyboard == 0)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: _moderationControls(moderation, locked),
                ),
              if (!_unavailable) _composer(locked),
            ],
          ),
        ),
      ),
    );
  }

  Widget _viewMenu(bool locked) {
    final t = context.lc;
    final entries = <(CommentView, IconData, String, String)>[
      (
        CommentView.standard,
        PhosphorIconsRegular.eye,
        'Hiển thị mặc định',
        'Ẩn bình luận có thể gây khó chịu',
      ),
      (
        CommentView.expanded,
        PhosphorIconsRegular.warning,
        'Xem bình luận có thể gây khó chịu',
        'Có thể chứa nội dung nhạy cảm',
      ),
      if (_canViewAll || _view == CommentView.all)
        (
          CommentView.all,
          PhosphorIconsRegular.listBullets,
          'Xem tất cả',
          'Gồm cả bình luận bạn đã ẩn',
        ),
    ];
    final current = entries.firstWhere((e) => e.$1 == _view);
    return PopupMenuButton<CommentView>(
      key: const ValueKey('comment-view'),
      enabled: !locked,
      tooltip: 'Chọn cách hiển thị',
      position: PopupMenuPosition.under,
      onSelected: _changeView,
      itemBuilder: (context) => [
        for (final (view, icon, title, subtitle) in entries)
          PopupMenuItem(
            value: view,
            child: Row(
              children: [
                Icon(icon, size: 20, color: view == _view ? t.accent : t.text),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: LcType.bodyStrong.copyWith(
                          color: view == _view ? t.accent : t.text,
                        ),
                      ),
                      Text(
                        subtitle,
                        style: LcType.caption.copyWith(color: t.text2),
                      ),
                    ],
                  ),
                ),
                if (view == _view) ...[
                  const SizedBox(width: 8),
                  Icon(PhosphorIconsBold.check, size: 16, color: t.accent),
                ],
              ],
            ),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: t.surface2,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(current.$2, size: 16, color: t.text),
            const SizedBox(width: 6),
            Text(current.$3, style: LcType.label.copyWith(color: t.text)),
            const SizedBox(width: 4),
            Icon(PhosphorIconsBold.caretDown, size: 12, color: t.text2),
          ],
        ),
      ),
    );
  }

  String _ago(DateTime created) {
    final age = DateTime.now().difference(created);
    if (age.inDays > 6) {
      return MaterialLocalizations.of(
        context,
      ).formatShortDate(created.toLocal());
    }
    if (age.inDays > 0) return '${age.inDays} ngày trước';
    if (age.inHours > 0) return '${age.inHours} giờ trước';
    if (age.inMinutes > 0) return '${age.inMinutes} phút trước';
    return 'Vừa xong';
  }

  Widget _commentTile(
    PostComment item,
    bool locked, {
    bool highlighted = false,
  }) {
    final t = context.lc;
    final concealed =
        item.displayLevel == 'HATE' && !_revealed.contains(item.id);
    final time = _ago(item.createdAt);
    final editing = item.id == _editing?.id;
    final status = switch (item.moderationStatus) {
      'PENDING_REVIEW' => ('Đang chờ duyệt', t.warning),
      'UNKNOWN' when item.moderationAction == null => (
        'Bình luận chưa được hiển thị',
        t.text2,
      ),
      'REJECTED' => ('Đã bị từ chối', t.danger),
      _ => null,
    };
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(10, 10, 0, 6),
      decoration: BoxDecoration(
        color: highlighted || editing ? t.accentSoft : Colors.transparent,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UserAvatar(displayName: item.authorName, size: 36),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    text: item.authorName,
                    style: LcType.label.copyWith(color: t.text),
                    children: [
                      TextSpan(
                        text:
                            '  ${item.editedAt == null ? time : '$time · Đã sửa'}',
                        style: LcType.caption.copyWith(color: t.text3),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                if (concealed)
                  TextButton(
                    onPressed: locked
                        ? null
                        : () => setState(() => _revealed.add(item.id)),
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: LcType.label,
                    ),
                    child: const Text('Hiện bình luận thù ghét'),
                  )
                else
                  Text(item.body, style: LcType.body.copyWith(color: t.text)),
                if (status != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      status.$1,
                      style: LcType.caption.copyWith(color: status.$2),
                    ),
                  ),
                if (item.canEdit && !editing) ...[
                  const SizedBox(height: 6),
                  _moderationControls(item, locked),
                ],
                if (!highlighted &&
                    !concealed &&
                    _parent == null &&
                    item.moderationStatus == 'APPROVED')
                  TextButton(
                    onPressed: locked ? null : () => _switchThread(item),
                    style: TextButton.styleFrom(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(0, 32),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: LcType.label,
                    ),
                    child: Text(
                      item.replyCount == 0
                          ? 'Trả lời'
                          : 'Xem ${item.replyCount} trả lời',
                    ),
                  ),
              ],
            ),
          ),
          if (!highlighted && !concealed && (item.canEdit || item.canHide))
            PopupMenuButton<_Action>(
              tooltip: 'Thao tác bình luận',
              enabled: !locked,
              icon: Icon(PhosphorIconsBold.dotsThree, color: t.text2),
              onSelected: (action) => _act(item, action),
              itemBuilder: (_) => [
                if (item.canEdit) ...[
                  _menuItem(
                    _Action.edit,
                    PhosphorIconsRegular.pencilSimple,
                    'Sửa',
                    t.text,
                  ),
                  _menuItem(
                    _Action.delete,
                    PhosphorIconsRegular.trash,
                    'Xóa',
                    t.danger,
                  ),
                ],
                if (item.canHide)
                  _menuItem(
                    _Action.hide,
                    PhosphorIconsRegular.eyeSlash,
                    'Ẩn bình luận',
                    t.text,
                    subtitle: 'Ẩn cả các trả lời trong chuỗi',
                  ),
              ],
            )
          else
            const SizedBox(width: 12),
        ],
      ),
    );
  }

  PopupMenuItem<_Action> _menuItem(
    _Action value,
    IconData icon,
    String label,
    Color color, {
    String? subtitle,
  }) => PopupMenuItem(
    value: value,
    child: Row(
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 12),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: LcType.bodyStrong.copyWith(color: color)),
              if (subtitle != null)
                Text(
                  subtitle,
                  style: LcType.caption.copyWith(color: context.lc.text2),
                ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _moderationControls(PostComment item, bool locked) {
    final state = item.moderationAction;
    final (title, message) = switch (state) {
      'CONFIRM' => (
        'Bình luận có từ ngữ nhạy cảm',
        'Bình luận có thể chứa từ ngữ nhạy cảm.',
      ),
      'UNCERTAIN_CONFIRM' => (
        'Cần bạn xác nhận',
        'Hệ thống chưa chắc về nội dung bình luận này.',
      ),
      'BLOCKED' => (
        'Bình luận chưa được gửi',
        'Bình luận chưa được gửi vì có thể chứa nội dung công kích người khác.',
      ),
      'UNCERTAIN_BLOCKED' => (
        'Chưa thể gửi bình luận',
        'Hệ thống chưa xác định được bình luận này có phù hợp hay không.',
      ),
      'SHORTEN' => (
        'Bình luận quá dài',
        'Hãy rút gọn bình luận để hệ thống có thể kiểm tra đầy đủ.',
      ),
      'RETRY' => (
        'Chưa kiểm tra được bình luận',
        'Hiện chưa thể kiểm tra bình luận. Nội dung của bạn vẫn được giữ lại.',
      ),
      'PENDING' => ('Đang kiểm tra', 'Đang kiểm tra bình luận.'),
      'PUBLISH' => (
        'Đã được chấp thuận',
        'Yêu cầu đã được chấp thuận. Bạn có thể đăng bình luận.',
      ),
      _ => (null, null),
    };
    if (message == null && !item.canRequestReview && !item.reviewRequested) {
      return const SizedBox.shrink();
    }
    Widget action(String label, VoidCallback onPressed) => TextButton(
      onPressed: locked ? null : onPressed,
      style: TextButton.styleFrom(
        padding: EdgeInsets.zero,
        minimumSize: const Size(0, 32),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: LcType.label,
      ),
      child: Text(label),
    );
    final actions = [
      if (state == 'RETRY')
        action('Thử lại', () => _moderate(item, CommentAuthorAction.retry)),
      if (state != null && state != 'PENDING' && state != 'PUBLISH')
        action('Chỉnh sửa', () => _act(item, _Action.edit)),
      if (state == 'CONFIRM' ||
          state == 'UNCERTAIN_CONFIRM' ||
          state == 'PUBLISH')
        action(
          state == 'PUBLISH' ? 'Đăng bình luận' : 'Vẫn gửi',
          () => _moderate(item, CommentAuthorAction.confirm),
        ),
      if (state == 'PENDING') action('Cập nhật', _load),
      if (item.canRequestReview && !item.reviewRequested)
        action(
          'Yêu cầu xem xét lại',
          () => _moderate(item, CommentAuthorAction.requestReview),
        ),
    ];
    final requested = item.reviewRequested && item.canRequestReview;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, right: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (message != null || actions.isNotEmpty)
            LcNotice(
              tone: state == 'PUBLISH' ? LcTone.success : LcTone.warning,
              icon: state == 'PUBLISH'
                  ? PhosphorIconsFill.checkCircle
                  : PhosphorIconsFill.warning,
              title: title,
              message: message ?? 'Bạn có thể yêu cầu xem xét lại bình luận.',
              actions: actions,
            ),
          if (requested)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Đã gửi yêu cầu xem xét',
                style: LcType.caption.copyWith(color: context.lc.success),
              ),
            ),
        ],
      ),
    );
  }

  Widget _composer(bool locked) {
    final t = context.lc;
    final editing = _editing != null;
    final canSend = !locked && _composerModeration == null;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (editing)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 8, 0),
            child: Row(
              children: [
                Icon(PhosphorIconsFill.pencilSimple, size: 16, color: t.accent),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Đang sửa bình luận của bạn',
                    style: LcType.label.copyWith(color: t.accent),
                  ),
                ),
                IconButton(
                  tooltip: 'Hủy sửa',
                  onPressed: locked
                      ? null
                      : () => setState(() {
                          _editing = null;
                          _text.clear();
                        }),
                  icon: Icon(PhosphorIconsBold.x, size: 16, color: t.text2),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
          child: TextField(
            key: const ValueKey('comment-composer'),
            controller: _text,
            focusNode: _focus,
            enabled: !_writing,
            maxLength: 1000,
            maxLines: 3,
            minLines: 1,
            onChanged: (_) => setState(() => _requestId = null),
            style: LcType.body.copyWith(color: t.text),
            decoration: InputDecoration(
              hintText: editing
                  ? 'Sửa bình luận…'
                  : _parent != null
                  ? 'Trả lời ${_parent!.authorName}…'
                  : 'Viết bình luận…',
              counterText: '',
              contentPadding: const EdgeInsets.fromLTRB(18, 12, 6, 12),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(26),
                borderSide: BorderSide(color: editing ? t.accent : t.line),
              ),
              disabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(26),
                borderSide: BorderSide(color: t.line),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(26),
                borderSide: BorderSide(color: t.accent, width: 1.5),
              ),
              suffixIcon: Padding(
                padding: const EdgeInsets.all(5),
                child: IconButton(
                  tooltip: editing ? 'Lưu chỉnh sửa' : 'Gửi bình luận',
                  onPressed: canSend ? _submit : null,
                  style: IconButton.styleFrom(
                    backgroundColor: editing || _text.text.trim().isNotEmpty
                        ? t.accent
                        : t.surface2,
                    foregroundColor: editing || _text.text.trim().isNotEmpty
                        ? t.onAccent
                        : t.text3,
                    disabledBackgroundColor: t.surface2,
                    disabledForegroundColor: t.text3,
                  ),
                  icon: Icon(
                    editing
                        ? PhosphorIconsBold.check
                        : PhosphorIconsFill.paperPlaneTilt,
                    size: 18,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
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
