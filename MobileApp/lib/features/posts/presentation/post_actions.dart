import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/theme/lc_tokens.dart';
import '../../../core/theme/phosphor_icons.dart';
import '../data/feed_api.dart';
import '../data/post_reaction_api.dart';

class PostActions extends StatefulWidget {
  const PostActions({
    super.key,
    required this.post,
    required this.reactions,
    required this.active,
    this.onMessage,
    this.authorName,
  });
  final FeedPost post;
  final PostReactionsRepository reactions;
  final bool active;
  final Future<void> Function(FeedPost)? onMessage;

  /// Shown in the reply composer ("Nhắn cho …").
  final String? authorName;
  @override
  State<PostActions> createState() => _PostActionsState();
}

class _PostActionsState extends State<PostActions> {
  ReactionSummary? _summary;
  bool _loading = false, _busy = false, _failed = false, _choosing = false;
  @override
  void initState() {
    super.initState();
    if (widget.active) unawaited(_load());
  }

  @override
  void didUpdateWidget(PostActions old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) unawaited(_load());
  }

  Future<void> _load() async {
    if (_loading || _busy || _choosing) return;
    setState(() => _loading = true);
    try {
      final data = await widget.reactions.load(widget.post.id);
      if (mounted) {
        setState(() {
          _summary = data;
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _react(String emoji) async {
    if (widget.post.mine ||
        _busy ||
        _loading ||
        _summary == null ||
        !widget.active) {
      return;
    }
    setState(() => _busy = true);
    try {
      final result = await widget.reactions.set(
        widget.post.id,
        _summary!.myReaction == emoji ? null : emoji,
      );
      if (mounted) {
        setState(() {
          _summary = result;
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Chưa lưu được cảm xúc. Bạn hãy thử lại.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _message() async {
    if (_busy ||
        widget.post.mine ||
        !widget.active ||
        widget.onMessage == null) {
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.onMessage!(widget.post);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _more() async {
    if (widget.post.mine || _busy || _loading || !widget.active) return;
    _choosing = true;
    final emoji = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      builder: (context) {
        final t = context.lc;
        final mine = _summary?.myReaction;
        return SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Thả cảm xúc',
                  style: LcType.barTitle.copyWith(
                    color: t.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    for (final emoji in postReactionEmoji)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Material(
                            color: mine == emoji ? t.accentSoft : t.surface,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(18),
                              side: BorderSide(
                                color: mine == emoji ? t.accent : t.line,
                                width: mine == emoji ? 1.5 : 1,
                              ),
                            ),
                            child: InkWell(
                              key: ValueKey('reaction-sheet-$emoji'),
                              borderRadius: BorderRadius.circular(18),
                              onTap: () => Navigator.pop(context, emoji),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                ),
                                child: Column(
                                  children: [
                                    FittedBox(
                                      child: Text(
                                        emoji,
                                        style: const TextStyle(fontSize: 28),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      '${_summary?.counts[emoji] ?? 0}',
                                      style: LcType.caption.copyWith(
                                        color: t.text2,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  mine == null
                      ? 'Chạm để thả cảm xúc cho khoảnh khắc này.'
                      : 'Bạn đã thả $mine. Chạm lần nữa để bỏ.',
                  textAlign: TextAlign.center,
                  style: LcType.caption.copyWith(color: t.text2),
                ),
              ],
            ),
          ),
        );
      },
    );
    // Home becomes inactive while the sheet covers it. Wait for its route
    // visibility to rebuild, without starting a competing summary reload.
    await WidgetsBinding.instance.endOfFrame;
    _choosing = false;
    if (mounted && emoji != null) await _react(emoji);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    final enabled =
        !widget.post.mine &&
        widget.active &&
        !_busy &&
        !_loading &&
        !_failed &&
        _summary != null;
    final mine = _summary?.myReaction;
    final extra = mine != null && !postReactionEmoji.take(3).contains(mine);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          key: ValueKey('post-actions-${widget.post.id}'),
          children: [
            for (final emoji in postReactionEmoji.take(3))
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Semantics(
                    selected: mine == emoji,
                    child: IconButton(
                      key: ValueKey('reaction-$emoji'),
                      tooltip: 'Cảm xúc $emoji',
                      onPressed: enabled ? () => _react(emoji) : null,
                      constraints: const BoxConstraints(minHeight: 48),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      style: IconButton.styleFrom(
                        backgroundColor: mine == emoji
                            ? t.accentSoft
                            : t.surface,
                        disabledBackgroundColor: mine == emoji
                            ? t.accentSoft
                            : t.surface,
                        shape: StadiumBorder(
                          side: BorderSide(
                            color: mine == emoji ? t.accent : t.line,
                            width: mine == emoji ? 1.5 : 1,
                          ),
                        ),
                      ),
                      icon: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(emoji, style: const TextStyle(fontSize: 20)),
                            const SizedBox(width: 8),
                            Text(
                              _summary == null
                                  ? '—'
                                  : '${_summary!.counts[emoji] ?? 0}',
                              style: LcType.label.copyWith(
                                color: mine == emoji ? t.accent : t.text,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            SizedBox.square(
              dimension: 48,
              child: _loading || _busy
                  ? Center(
                      child: SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: t.accent,
                        ),
                      ),
                    )
                  : IconButton(
                      tooltip: _failed ? 'Tải lại cảm xúc' : 'Thêm cảm xúc',
                      onPressed: _failed
                          ? _load
                          : enabled
                          ? _more
                          : null,
                      style: IconButton.styleFrom(
                        backgroundColor: extra ? t.accentSoft : t.surface,
                        disabledBackgroundColor: t.surface,
                        shape: CircleBorder(
                          side: BorderSide(color: extra ? t.accent : t.line),
                        ),
                      ),
                      icon: _failed
                          ? Icon(
                              PhosphorIconsRegular.arrowClockwise,
                              color: t.text,
                            )
                          : extra
                          ? Text(mine, style: const TextStyle(fontSize: 20))
                          : Icon(PhosphorIconsRegular.smiley, color: t.text2),
                    ),
            ),
          ],
        ),
        if (!widget.post.mine && widget.onMessage != null) ...[
          const SizedBox(height: 10),
          Material(
            color: t.surface,
            shape: StadiumBorder(side: BorderSide(color: t.line)),
            child: InkWell(
              key: const ValueKey('message-author'),
              customBorder: const StadiumBorder(),
              onTap: widget.active && !_busy ? _message : null,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 5, 5, 5),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Nhắn cho ${widget.authorName ?? widget.post.authorName}…',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: LcType.body.copyWith(color: t.text3),
                      ),
                    ),
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: t.accent,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        PhosphorIconsFill.paperPlaneTilt,
                        size: 18,
                        color: t.onAccent,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
