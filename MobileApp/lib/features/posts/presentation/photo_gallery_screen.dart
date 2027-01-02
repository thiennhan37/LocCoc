import 'package:flutter/material.dart';
import '../../../core/theme/lc_tokens.dart';
import '../../../core/theme/phosphor_icons.dart';
import '../../../core/widgets/lc_widgets.dart';
import '../../../core/widgets/user_avatar.dart';
import '../application/gallery_controller.dart';
import '../data/feed_api.dart';

class PhotoGalleryScreen extends StatelessWidget {
  const PhotoGalleryScreen({
    super.key,
    required this.controller,
    this.imageBuilder,
  });
  final GalleryController controller;
  final Widget Function(FeedPost)? imageBuilder;

  Widget _image(FeedPost post, {bool full = false}) {
    if (imageBuilder != null) return imageBuilder!(post);
    try {
      return Image.network(
        controller.api.imageUri(post.mediaKey).toString(),
        fit: full ? BoxFit.contain : BoxFit.cover,
        errorBuilder: (context, _, _) => Center(
          child: Icon(
            PhosphorIconsRegular.imageBroken,
            color: context.lc.text3,
          ),
        ),
        loadingBuilder: (context, child, progress) => progress == null
            ? child
            : Center(
                child: Icon(
                  PhosphorIconsRegular.image,
                  color: context.lc.text3,
                ),
              ),
      );
    } on FormatException {
      return Builder(
        builder: (context) => Center(
          child: Icon(PhosphorIconsRegular.image, color: context.lc.text3),
        ),
      );
    }
  }

  String _name(FeedPost post) =>
      post.ownerId == controller.ownerId ? 'Bạn' : post.authorName;

  void _open(BuildContext context, FeedPost post) {
    final date = post.occurredAt.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) {
          final t = context.lc;
          return Scaffold(
            backgroundColor: t.bg,
            appBar: LcTopBar(title: _name(post)),
            body: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(LcTokens.rPhoto),
                        child: ColoredBox(
                          color: t.surface2,
                          child: InteractiveViewer(
                            child: Center(child: _image(post, full: true)),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (post.caption?.isNotEmpty == true)
                      Text(
                        post.caption!,
                        style: LcType.barTitle.copyWith(
                          color: t.text,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    Text(
                      '${two(date.day)}/${two(date.month)}/${date.year} · '
                      '${two(date.hour)}:${two(date.minute)}',
                      style: LcType.caption.copyWith(color: t.text2),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  static String _dayLabel(DateTime day) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'Hôm nay';
    if (diff == 1) return 'Hôm qua';
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(day.day)}/${two(day.month)}/${day.year}';
  }

  Widget _tile(BuildContext context, FeedPost post) {
    final t = context.lc;
    return Semantics(
      button: true,
      label: 'Xem ảnh của ${post.authorName}',
      child: InkWell(
        key: ValueKey('gallery-${post.id}'),
        borderRadius: BorderRadius.circular(20),
        onTap: () => _open(context, post),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Stack(
            fit: StackFit.expand,
            children: [
              ColoredBox(color: t.surface2, child: _image(post)),
              Positioned(
                left: 6,
                bottom: 6,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                  child: UserAvatar(displayName: _name(post), size: 24),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) {
      final t = context.lc;
      final posts = controller.items;
      final days = <DateTime, List<FeedPost>>{};
      for (final post in posts) {
        final d = post.occurredAt.toLocal();
        days.putIfAbsent(DateTime(d.year, d.month, d.day), () => []).add(post);
      }
      return Scaffold(
        backgroundColor: t.bg,
        appBar: const LcTopBar(title: 'Thư viện ảnh'),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: LcSegmented<GalleryFilter>(
                  selected: controller.filter,
                  onChanged: (value) => controller.filter = value,
                  segments: const [
                    (GalleryFilter.all, 'Tất cả'),
                    (GalleryFilter.friends, 'Bạn bè'),
                    (GalleryFilter.mine, 'Của tôi'),
                  ],
                ),
              ),
              if (controller.loading)
                LinearProgressIndicator(minHeight: 2, color: t.accent),
              if (controller.error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: LcNotice(
                    tone: LcTone.danger,
                    icon: PhosphorIconsFill.warningCircle,
                    message: controller.error!,
                    actions: [
                      TextButton(
                        onPressed: controller.loading
                            ? null
                            : controller.refresh,
                        child: const Text('Thử lại'),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: RefreshIndicator(
                  color: t.accent,
                  onRefresh: controller.refresh,
                  child: posts.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            const SizedBox(height: 60),
                            if (controller.loading)
                              Center(
                                child: Text(
                                  'Đang tải ảnh…',
                                  style: LcType.body.copyWith(color: t.text2),
                                ),
                              )
                            else
                              LcEmptyState(
                                framed: true,
                                icon: PhosphorIconsRegular.image,
                                title: controller.error != null
                                    ? 'Chưa tải được ảnh'
                                    : 'Chưa có ảnh trong mục này',
                                message: controller.error != null
                                    ? 'Kéo xuống để tải lại.'
                                    : 'Ảnh bạn và bạn bè chia sẻ sẽ nằm ở đây.',
                                actions: [
                                  if (controller.error == null)
                                    LcButton(
                                      label: 'Chụp khoảnh khắc',
                                      icon: PhosphorIconsRegular.camera,
                                      expand: false,
                                      onPressed: () =>
                                          Navigator.of(context).maybePop(),
                                    ),
                                ],
                              ),
                          ],
                        )
                      : CustomScrollView(
                          key: const PageStorageKey('photo-gallery-grid'),
                          physics: const AlwaysScrollableScrollPhysics(),
                          slivers: [
                            for (final entry in days.entries) ...[
                              SliverPadding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  16,
                                  16,
                                  10,
                                ),
                                sliver: SliverToBoxAdapter(
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          _dayLabel(entry.key),
                                          style: LcType.barTitle.copyWith(
                                            color: t.text,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        '${entry.value.length} ảnh',
                                        style: LcType.caption.copyWith(
                                          color: t.text2,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              SliverPadding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                ),
                                sliver: SliverGrid.builder(
                                  gridDelegate:
                                      const SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: 3,
                                        crossAxisSpacing: 8,
                                        mainAxisSpacing: 8,
                                        childAspectRatio: .8,
                                      ),
                                  itemCount: entry.value.length,
                                  itemBuilder: (context, i) =>
                                      _tile(context, entry.value[i]),
                                ),
                              ),
                            ],
                            const SliverToBoxAdapter(
                              child: SizedBox(height: 24),
                            ),
                          ],
                        ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
