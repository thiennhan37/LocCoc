import 'dart:async';
import 'package:flutter/material.dart';
import '../../home/presentation/widgets/author_picker.dart';
import '../application/gallery_controller.dart';
import '../data/feed_api.dart';
import 'moment_video_player.dart';

class PhotoGalleryScreen extends StatefulWidget {
  const PhotoGalleryScreen({
    super.key,
    required this.controller,
    this.imageBuilder,
    this.detailMediaBuilder,
    this.initialAuthor,
    this.onChooseAuthor,
    this.onAuthorSelected,
  });
  final GalleryController controller;
  final Widget Function(FeedPost)? imageBuilder;
  final Widget Function(FeedPost)? detailMediaBuilder;
  final AuthorChoice? initialAuthor;
  final Future<AuthorChoice?> Function(
    BuildContext context,
    AuthorChoice current,
  )?
  onChooseAuthor;
  final Future<void> Function(AuthorChoice choice)? onAuthorSelected;

  @override
  State<PhotoGalleryScreen> createState() => _PhotoGalleryScreenState();
}

class _PhotoGalleryScreenState extends State<PhotoGalleryScreen> {
  late AuthorChoice _selectedAuthor =
      widget.initialAuthor ?? const AuthorChoice(null, 'Tất cả bạn bè');
  bool _authorMenuOpen = false;

  GalleryController get controller => widget.controller;
  bool get _usesAuthorPicker =>
      widget.initialAuthor != null || widget.onChooseAuthor != null;

  Widget _image(FeedPost post, {bool full = false}) {
    if (widget.imageBuilder != null) return widget.imageBuilder!(post);
    if (post.mediaType == 1 && controller.api is ProtectedFeedVideos) {
      return ProtectedVideoView(
        api: controller.api as ProtectedFeedVideos,
        post: post,
        interactive: false,
      );
    }
    try {
      return Image.network(
        controller.api.imageUri(post.mediaKey).toString(),
        fit: full ? BoxFit.contain : BoxFit.cover,
        errorBuilder: (_, _, _) => const Center(
          child: Icon(Icons.broken_image_outlined, color: Colors.white54),
        ),
        loadingBuilder: (_, child, progress) => progress == null
            ? child
            : const Center(
                child: Icon(Icons.photo_outlined, color: Colors.white38),
              ),
      );
    } on FormatException {
      return const Center(
        child: Icon(Icons.image_not_supported_outlined, color: Colors.white54),
      );
    }
  }

  Widget _detailMedia(FeedPost post) {
    if (widget.detailMediaBuilder != null) {
      return widget.detailMediaBuilder!(post);
    }
    if (widget.imageBuilder != null) return widget.imageBuilder!(post);
    if (post.mediaType == 1 && controller.api is ProtectedFeedVideos) {
      return ProtectedVideoView(
        api: controller.api as ProtectedFeedVideos,
        post: post,
        interactive: true,
        autoPlay: true,
      );
    }
    return _image(post, full: true);
  }

  Future<void> _pickAuthor() async {
    final chooser = widget.onChooseAuthor;
    if (chooser == null) return;
    setState(() => _authorMenuOpen = true);
    final choice = await chooser(context, _selectedAuthor);
    if (!mounted) return;
    setState(() => _authorMenuOpen = false);
    if (choice == null || choice.id == _selectedAuthor.id) return;
    setState(() => _selectedAuthor = choice);
    await widget.onAuthorSelected?.call(choice);
  }

  void _open(BuildContext context, FeedPost post) {
    final date = post.createdAt.toLocal();
    final isVideo = post.mediaType == 1;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            title: Text(
              post.ownerId == controller.ownerId ? 'Bạn' : post.authorName,
            ),
          ),
          body: SafeArea(
            child: Column(
              children: [
                Expanded(
                  child: isVideo
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(24),
                              child: AspectRatio(
                                aspectRatio: 1,
                                child: _detailMedia(post),
                              ),
                            ),
                          ),
                        )
                      : InteractiveViewer(
                          child: Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(24),
                                child: _detailMedia(post),
                              ),
                            ),
                          ),
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      if (post.caption?.isNotEmpty == true)
                        Text(
                          post.caption!,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                          ),
                        ),
                      const SizedBox(height: 8),
                      Text(
                        '${date.day}/${date.month}/${date.year}',
                        style: const TextStyle(color: Colors.white54),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderSelector() {
    if (_usesAuthorPicker) {
      return ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 260),
        child: FilledButton.icon(
          key: const ValueKey('gallery-author-picker'),
          onPressed: widget.onChooseAuthor == null ? null : _pickAuthor,
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF202020),
            disabledBackgroundColor: const Color(0xFF202020),
            foregroundColor: Colors.white,
            disabledForegroundColor: Colors.white70,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
              side: const BorderSide(color: Color(0xFF404044)),
            ),
          ),
          icon: Icon(_authorMenuOpen ? Icons.expand_less : Icons.expand_more),
          label: Text(
            _selectedAuthor.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: const Color(0xFF202020),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFF404044)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<GalleryFilter>(
          value: controller.filter,
          dropdownColor: const Color(0xFF1C1C1E),
          borderRadius: BorderRadius.circular(20),
          icon: const Icon(Icons.expand_more, color: Colors.white),
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
          items: const [
            DropdownMenuItem(value: GalleryFilter.all, child: Text('Tất cả')),
            DropdownMenuItem(
              value: GalleryFilter.friends,
              child: Text('Bạn bè'),
            ),
            DropdownMenuItem(
              value: GalleryFilter.mine,
              child: Text('Của tôi'),
            ),
          ],
          onChanged: (value) {
            if (value != null) controller.filter = value;
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) {
      final posts = controller.items;
      return Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          centerTitle: true,
          title: _buildHeaderSelector(),
        ),
        body: SafeArea(
          top: false,
          child: Column(
            children: [
              if (controller.loading)
                const LinearProgressIndicator(color: Color(0xFFFF9B8F)),
              if (controller.error != null)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    children: [
                      Text(
                        controller.error!,
                        style: const TextStyle(color: Colors.white70),
                      ),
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
                  onRefresh: controller.refresh,
                  child: posts.isEmpty
                      ? ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 80,
                                horizontal: 24,
                              ),
                              child: Text(
                                controller.loading
                                    ? 'Đang tải ảnh…'
                                    : controller.error != null
                                    ? 'Kéo xuống để tải lại.'
                                    : 'Chưa có ảnh trong mục này.',
                                textAlign: TextAlign.center,
                                style: const TextStyle(color: Colors.white70),
                              ),
                            ),
                          ],
                        )
                      : GridView.builder(
                          key: const PageStorageKey('photo-gallery-grid'),
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(8, 16, 8, 16),
                          itemCount: posts.length,
                          gridDelegate:
                              const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 3,
                                crossAxisSpacing: 6,
                                mainAxisSpacing: 6,
                              ),
                          itemBuilder: (context, index) {
                            final post = posts[index];
                            return Semantics(
                              button: true,
                              label: post.mediaType == 1
                                  ? 'Xem video của ${post.authorName}'
                                  : 'Xem ảnh của ${post.authorName}',
                              child: Material(
                                color: const Color(0xFF1C1C1E),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(18),
                                  side: const BorderSide(
                                    color: Color(0xFF36363A),
                                  ),
                                ),
                                clipBehavior: Clip.antiAlias,
                                child: InkWell(
                                  key: ValueKey('gallery-${post.id}'),
                                  borderRadius: BorderRadius.circular(18),
                                  onTap: () => _open(context, post),
                                  child: _image(post),
                                ),
                              ),
                            );
                          },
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
