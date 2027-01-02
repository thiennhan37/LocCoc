import 'package:mobile_app/core/theme/lc_tokens.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../utils/avatar_url.dart';
import '../theme/phosphor_icons.dart';
import 'lc_widgets.dart';

/// Full-screen viewer for user avatars and cover images with pinch-to-zoom.
class FullScreenImageViewer extends StatefulWidget {
  final String imageUrl;
  final String title;
  final String? subtitle;
  final Object? heroTag;

  const FullScreenImageViewer({
    super.key,
    required this.imageUrl,
    required this.title,
    this.subtitle,
    this.heroTag,
  });

  /// Opens the image in full screen if valid, or displays a SnackBar with [emptyMessage].
  static Future<void> open(
    BuildContext context, {
    required String? imageUrl,
    required String title,
    String? subtitle,
    required String emptyMessage,
    Object? heroTag,
  }) async {
    final uri = avatarUri(imageUrl, allowHttp: kDebugMode);
    if (uri == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(emptyMessage),
            behavior: SnackBarBehavior.floating,
          ),
        );
      return;
    }

    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => FullScreenImageViewer(
          imageUrl: uri.toString(),
          title: title,
          subtitle: subtitle,
          heroTag: heroTag,
        ),
      ),
    );
  }

  @override
  State<FullScreenImageViewer> createState() => _FullScreenImageViewerState();
}

class _FullScreenImageViewerState extends State<FullScreenImageViewer> {
  int _attempt = 0;

  @override
  Widget build(BuildContext context) {
    final t = context.lc;
    final uri = avatarUri(widget.imageUrl, allowHttp: kDebugMode);
    Widget failure(String title, String message, {bool retry = false}) =>
        LcEmptyState(
          framed: true,
          icon: PhosphorIconsRegular.question,
          title: title,
          message: message,
          actions: [
            if (retry)
              LcButton(
                label: 'Thử lại',
                icon: PhosphorIconsRegular.arrowClockwise,
                kind: LcButtonKind.tonal,
                expand: false,
                onPressed: () {
                  PaintingBinding.instance.imageCache.evict(
                    NetworkImage(uri.toString()),
                  );
                  setState(() => _attempt++);
                },
              ),
          ],
        );

    Widget imageWidget = uri == null
        ? failure('Không mở được ảnh', 'Đường dẫn ảnh không hợp lệ.')
        : Image.network(
            uri.toString(),
            key: ValueKey(_attempt),
            fit: BoxFit.contain,
            // Intentionally no application Authorization/cookies on image requests.
            loadingBuilder: (context, child, loadingProgress) {
              if (loadingProgress == null) return child;
              final expected = loadingProgress.expectedTotalBytes;
              final loaded = loadingProgress.cumulativeBytesLoaded;
              return Center(
                child: CircularProgressIndicator(
                  value: expected != null && expected > 0
                      ? loaded / expected
                      : null,
                  color: t.accent,
                ),
              );
            },
            errorBuilder: (_, _, _) => failure(
              'Không tải được ảnh',
              'Kiểm tra kết nối mạng rồi thử lại.',
              retry: true,
            ),
          );

    if (widget.heroTag != null && uri != null) {
      imageWidget = Hero(tag: widget.heroTag!, child: imageWidget);
    }
    final subtitle = widget.subtitle?.trim();

    return Scaffold(
      backgroundColor: t.bg,
      body: SafeArea(
        child: Column(
          children: [
            SizedBox(
              height: 56,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    LcCircleButton(
                      key: const Key('close_image_viewer'),
                      tooltip: 'Đóng',
                      icon: PhosphorIconsBold.x,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    Expanded(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.title,
                            style: LcType.barTitle.copyWith(color: t.text),
                          ),
                          if (subtitle != null && subtitle.isNotEmpty)
                            Text(
                              subtitle,
                              style: LcType.caption.copyWith(color: t.text2),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 44),
                  ],
                ),
              ),
            ),
            Expanded(
              child: Center(
                child: InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 5.0,
                  child: imageWidget,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
