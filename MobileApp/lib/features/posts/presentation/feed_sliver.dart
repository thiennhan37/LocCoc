import 'dart:typed_data';
import 'dart:math' as math;
import '../data/post_comment_api.dart';
import '../data/post_reaction_api.dart';
import 'post_actions.dart';
import 'post_comments_sheet.dart';
import 'package:flutter/material.dart';
import '../../../core/theme/lc_tokens.dart';
import '../../../core/theme/phosphor_icons.dart';
import '../../../core/widgets/lc_widgets.dart';
import '../../../core/widgets/user_avatar.dart';
import '../application/feed_controller.dart';
import '../data/feed_api.dart';
import 'view_dwell.dart';

class FeedSliver extends StatelessWidget {
  const FeedSliver({super.key, required this.controller, required this.active});
  final FeedController controller;
  final bool active;
  @override
  Widget build(BuildContext context) => SliverFillRemaining(
    hasScrollBody: true,
    child: FeedPages(controller: controller, active: active),
  );
}

/// A single pager keeps camera-to-feed gestures and post pagination consistent.
class FeedPages extends StatelessWidget {
  const FeedPages({
    super.key,
    required this.controller,
    required this.active,
    this.leading,
    this.pageController,
    this.onPageChanged,
    this.selectedPage,
    this.reactions,
    this.comments,
    this.onMessage,
    this.postHeader,
    this.onCapture,
    this.onFindFriends,
  });
  final FeedController controller;
  final bool active;
  final Widget? leading;
  final PageController? pageController;
  final ValueChanged<int>? onPageChanged;
  final int? selectedPage;
  final PostReactionsRepository? reactions;
  final PostCommentsRepository? comments;
  final Future<void> Function(FeedPost)? onMessage;
  final Widget? postHeader;

  /// Empty-feed actions (design 19).
  final VoidCallback? onCapture;
  final VoidCallback? onFindFriends;

  Widget _endPage(BuildContext context) {
    final t = context.lc;
    if (controller.loading) {
      return Center(child: CircularProgressIndicator(color: t.accent));
    }
    if (controller.error != null) {
      return Center(
        child: SingleChildScrollView(
          child: LcEmptyState(
            icon: PhosphorIconsRegular.wifiSlash,
            title: 'Chưa tải được khoảnh khắc',
            message: controller.error!,
            actions: [
              LcButton(
                label: 'Thử lại',
                expand: false,
                onPressed: controller.items.isEmpty
                    ? controller.refresh
                    : controller.loadMore,
              ),
            ],
          ),
        ),
      );
    }
    if (controller.items.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          child: LcEmptyState(
            framed: true,
            icon: PhosphorIconsRegular.camera,
            title: 'Chưa có khoảnh khắc nào',
            message: 'Đăng ảnh đầu tiên hoặc kết bạn để xem ảnh của mọi người.',
            actions: [
              if (onCapture != null)
                LcButton(
                  label: 'Chụp khoảnh khắc',
                  icon: PhosphorIconsRegular.camera,
                  expand: false,
                  onPressed: onCapture,
                ),
              if (onFindFriends != null)
                LcButton(
                  label: 'Tìm bạn bè',
                  icon: PhosphorIconsRegular.userPlus,
                  kind: LcButtonKind.neutral,
                  expand: false,
                  onPressed: onFindFriends,
                ),
            ],
          ),
        ),
      );
    }
    return Center(
      child: controller.hasMore
          ? LcButton(
              label: 'Xem thêm khoảnh khắc',
              kind: LcButtonKind.tonal,
              expand: false,
              onPressed: controller.loadMore,
            )
          : Text(
              'Bạn đã xem hết danh sách.',
              style: LcType.body.copyWith(color: t.text2),
            ),
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) {
      final offset = leading == null ? 0 : 1;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (leading == null)
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 16),
              child: Text(
                'Khoảnh khắc gần đây',
                style: LcType.contentTitle.copyWith(color: context.lc.text),
              ),
            ),
          Expanded(
            child: PageView.builder(
              key: const ValueKey('feed-pager'),
              controller: pageController,
              scrollDirection: Axis.vertical,
              itemCount: controller.items.length + 1 + offset,
              onPageChanged: (page) {
                onPageChanged?.call(page);
                final index = page - offset;
                controller.prepareImages(index);
                if (index >= 0 &&
                    index >= controller.items.length - 4 &&
                    controller.hasMore &&
                    controller.error == null) {
                  controller.loadMore();
                }
              },
              itemBuilder: (context, page) {
                if (leading != null && page == 0) return leading!;
                final index = page - offset;
                if (index == controller.items.length) {
                  final end = _endPage(context);
                  return postHeader == null
                      ? end
                      : Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                          child: Column(
                            children: [
                              Center(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 480,
                                  ),
                                  child: postHeader,
                                ),
                              ),
                              Expanded(child: end),
                            ],
                          ),
                        );
                }
                final post = controller.items[index];
                final card = _FeedCard(
                  key: ValueKey(post.id),
                  post: post,
                  controller: controller,
                  active:
                      active && (selectedPage == null || selectedPage == page),
                  reactions: reactions,
                  comments: comments,
                  onMessage: onMessage,
                  header: postHeader,
                );
                return leading == null
                    ? card
                    : Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                        child: card,
                      );
              },
            ),
          ),
        ],
      );
    },
  );
}

class _FeedCard extends StatefulWidget {
  const _FeedCard({
    super.key,
    required this.post,
    required this.controller,
    required this.active,
    this.reactions,
    this.comments,
    this.onMessage,
    this.header,
  });
  final FeedPost post;
  final PostReactionsRepository? reactions;
  final PostCommentsRepository? comments;
  final Future<void> Function(FeedPost)? onMessage;
  final Widget? header;
  final FeedController controller;
  final bool active;
  @override
  State<_FeedCard> createState() => _FeedCardState();
}

class _FeedCardState extends State<_FeedCard> {
  bool _loaded = false;
  int _retry = 0;
  Future<Uint8List>? _protectedImage;
  @override
  void didUpdateWidget(covariant _FeedCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller.api != widget.controller.api ||
        oldWidget.post.id != widget.post.id) {
      _protectedImage = null;
      _loaded = false;
    }
  }

  void _imageReady(bool value) {
    if (_loaded == value) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _loaded != value) setState(() => _loaded = value);
    });
  }

  Widget _image(FeedPost post, String? url) => url == null
      ? const Center(
          child: Text(
            'Ảnh này chưa có bản xem trước.',
            textAlign: TextAlign.center,
          ),
        )
      : widget.controller.api is ProtectedFeedImages
      ? FutureBuilder<Uint8List>(
          future: _protectedImage ??=
              (widget.controller.api as ProtectedFeedImages).image(
                post.mediaKey,
              ),
          builder: (context, snapshot) {
            if (snapshot.hasData) {
              return Image.memory(
                snapshot.data!,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stack) {
                  _imageReady(false);
                  return const Center(child: Text('Không tải được ảnh'));
                },
                frameBuilder: (context, child, frame, sync) {
                  _imageReady(sync || frame != null);
                  return child;
                },
              );
            }
            _imageReady(false);
            if (snapshot.hasError) {
              return Center(
                child: TextButton(
                  onPressed: () => setState(() => _protectedImage = null),
                  child: const Text('Tải lại ảnh'),
                ),
              );
            }
            return const Center(child: CircularProgressIndicator());
          },
        )
      : Image.network(
          url,
          key: ValueKey('$url-$_retry'),
          fit: BoxFit.cover,
          frameBuilder: (context, child, frame, sync) {
            _imageReady(sync || frame != null);
            return child;
          },
          loadingBuilder: (context, child, progress) => progress == null
              ? child
              : const Center(child: CircularProgressIndicator()),
          errorBuilder: (context, error, stack) {
            _imageReady(false);
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    PhosphorIconsRegular.imageBroken,
                    size: 34,
                    color: context.lc.text2,
                  ),
                  const Text('Không tải được ảnh'),
                  TextButton(
                    onPressed: () async {
                      await NetworkImage(url).evict();
                      if (mounted) {
                        setState(() => _retry++);
                      }
                    },
                    child: const Text('Tải lại ảnh'),
                  ),
                ],
              ),
            );
          },
        );

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    final post = widget.post;
    String? url;
    try {
      if (post.mediaType == 0) {
        url = widget.controller.api.imageUri(post.mediaKey).toString();
      }
    } catch (_) {
      /* Metadata-only legacy posts may not have local media. */
    }
    final scale = MediaQuery.textScalerOf(context);
    final commentCount = widget.controller.commentCount(post);
    final canComment = widget.comments != null && post.canComment;
    return Column(
      children: [
        if (widget.header != null)
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: widget.header,
              ),
            ),
          ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final metadataHeight = math.max(
                48.0,
                scale.scale(16) * 1.5 + scale.scale(13) * 1.5 + 6,
              );
              final reactionsHeight = math.max(48.0, scale.scale(14) + 28);
              final composer = !post.mine && widget.onMessage != null
                  ? 10 + math.max(48.0, scale.scale(15) * 1.4 + 20)
                  : 0.0;
              final actionsHeight = widget.reactions == null
                  ? 0.0
                  : reactionsHeight + composer;
              final reserved =
                  12 +
                  metadataHeight +
                  (actionsHeight > 0 ? 12 + actionsHeight : 0) +
                  8;
              final width = math.min(constraints.maxWidth, 480.0);
              final imageSize = math.min(
                width,
                math.max(0.0, constraints.maxHeight - reserved),
              );
              return Center(
                child: SizedBox(
                  width: width,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: imageSize,
                        height: imageSize,
                        child: ViewDwell(
                          active:
                              widget.active && !widget.controller.isSeen(post),
                          ready: _loaded,
                          onViewed: () => widget.controller.markSeen(post.id),
                          child: ClipRRect(
                            key: ValueKey('post-photo-${post.id}'),
                            borderRadius: BorderRadius.circular(
                              LcTokens.rPhoto,
                            ),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                ColoredBox(
                                  // surface-2 in the app theme.
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.surfaceContainerHighest,
                                  child: _image(post, url),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: metadataHeight,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Row(
                            children: [
                              UserAvatar(
                                displayName: post.authorName,
                                size: 40,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      post.mine ? 'Bạn' : post.authorName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: LcType.bodyStrong.copyWith(
                                        color: t.text,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    Tooltip(
                                      message: post.occurredAt
                                          .toLocal()
                                          .toString(),
                                      child: Text.rich(
                                        TextSpan(
                                          text: _age(post.occurredAt),
                                          children: [
                                            if (widget.controller.isSeen(
                                              post,
                                            )) ...[
                                              const TextSpan(text: ' · '),
                                              WidgetSpan(
                                                alignment:
                                                    PlaceholderAlignment.middle,
                                                child: Icon(
                                                  PhosphorIconsBold.checks,
                                                  size: 14,
                                                  color: t.text2,
                                                ),
                                              ),
                                              const TextSpan(text: ' Đã xem'),
                                            ],
                                          ],
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: LcType.caption.copyWith(
                                          color: t.text2,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (canComment)
                                Tooltip(
                                  message: commentCount == null
                                      ? 'Bình luận'
                                      : '$commentCount bình luận',
                                  child: Material(
                                    color: t.surface2,
                                    shape: const StadiumBorder(),
                                    child: InkWell(
                                      customBorder: const StadiumBorder(),
                                      onTap: widget.active
                                          ? _showComments
                                          : null,
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 10,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(
                                              PhosphorIconsRegular.chatCircle,
                                              size: 18,
                                              color: t.text,
                                            ),
                                            if (commentCount != null) ...[
                                              const SizedBox(width: 6),
                                              Text(
                                                '$commentCount',
                                                style: LcType.label.copyWith(
                                                  color: t.text,
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                      if (widget.reactions != null) ...[
                        const SizedBox(height: 12),
                        SizedBox(
                          height: actionsHeight,
                          child: PostActions(
                            post: post,
                            reactions: widget.reactions!,
                            active: widget.active,
                            onMessage: widget.onMessage,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  String _age(DateTime created) {
    final age = DateTime.now().difference(created);
    if (age.inDays > 0) return '${age.inDays} ngày trước';
    if (age.inHours > 0) return '${age.inHours} giờ trước';
    if (age.inMinutes > 0) return '${age.inMinutes} phút trước';
    return 'Vừa xong';
  }

  void _showComments() {
    final comments = widget.comments;
    if (comments == null) return;
    final post = widget.post;
    final controller = widget.controller;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => PostCommentsSheet(
        postId: post.id,
        comments: comments,
        commentCount: controller.commentCount(post),
        onCountChanged: (count) => controller.updateCommentCount(post, count),
      ),
    );
  }
}
