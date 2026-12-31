import 'dart:typed_data';
import 'package:flutter/material.dart';

class ChatPostImage extends StatefulWidget {
  final Object? identity;
  final Future<Uint8List>? Function()? load;
  final bool preview;
  const ChatPostImage({
    super.key,
    this.identity,
    required this.load,
    this.preview = false,
  });

  @override
  State<ChatPostImage> createState() => _ChatPostImageState();
}

class _ChatPostImageState extends State<ChatPostImage> {
  Future<Uint8List>? _image;

  @override
  void initState() {
    super.initState();
    _image = widget.load?.call();
  }

  @override
  void didUpdateWidget(ChatPostImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.identity != oldWidget.identity ||
        widget.preview != oldWidget.preview) {
      _image = widget.load?.call();
    }
  }

  void _retry() {
    final next = widget.load?.call();
    if (!identical(next, _image)) {
      setState(() {
        _image = next;
      });
    }
  }

  Widget _fallback({bool retryable = false}) {
    final content = ColoredBox(
      color: const Color(0xff303030),
      child: Center(
        child: widget.preview
            ? const Icon(Icons.broken_image_outlined, color: Colors.white70)
            : const Padding(
                padding: EdgeInsets.all(12),
                child: Text(
                  'Ảnh không còn khả dụng',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70),
                ),
              ),
      ),
    );
    if (!retryable || widget.load == null) return content;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _retry,
      child: content,
    );
  }

  @override
  Widget build(BuildContext context) {
    const loading = ColoredBox(
      color: Color(0xff303030),
      child: Center(child: CircularProgressIndicator()),
    );
    return SizedBox(
      key: widget.preview ? null : const Key('chat-post-image'),
      width: 240,
      child: AspectRatio(
        aspectRatio: 1,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: _image == null
              ? _fallback()
              : FutureBuilder<Uint8List>(
                  future: _image,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return loading;
                    }
                    final bytes = snapshot.data;
                    if (snapshot.hasError || bytes == null || bytes.isEmpty) {
                      return _fallback(retryable: true);
                    }
                    return Image.memory(
                      bytes,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => _fallback(retryable: true),
                    );
                  },
                ),
        ),
      ),
    );
  }
}
