import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../auth/data/services/auth_api_client.dart';
import '../../home/presentation/widgets/home_theme.dart';
import '../domain/chat_models.dart';
import 'chat_controller.dart';
import 'notes_bar.dart';

const List<String> _quickEmojis = [
  '😊',
  '😂',
  '🥰',
  '🥺',
  '😴',
  '🔥',
  '☕',
  '🎉',
  '👏',
  '🤔',
  '😎',
  '🤗',
  '😭',
  '🤩',
  '✨',
  '👀',
  '🙏',
  '💯',
  '🫶',
  '🥳',
  '😤',
  '🤭',
  '🌈',
  '🍕',
  '🎮',
  '📚',
  '💪',
  '❤️',
];

class _RuneLengthLimitingFormatter extends TextInputFormatter {
  final int maxRunes;
  const _RuneLengthLimitingFormatter(this.maxRunes);

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final runes = newValue.text.runes.toList();
    if (runes.length <= maxRunes) return newValue;
    final truncated = String.fromCharCodes(runes.take(maxRunes));
    return TextEditingValue(
      text: truncated,
      selection: TextSelection.collapsed(offset: truncated.length),
    );
  }
}

Future<void> showNoteComposerModal({
  required BuildContext context,
  required ChatController controller,
  required String selfDisplayName,
  String? selfAvatarUrl,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: HomeColors.surface,
    constraints: const BoxConstraints(maxWidth: 500),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (sheetContext) => _NoteComposerSheet(
      controller: controller,
      selfDisplayName: selfDisplayName,
      selfAvatarUrl: selfAvatarUrl,
    ),
  );
}

class _NoteComposerSheet extends StatefulWidget {
  final ChatController controller;
  final String selfDisplayName;
  final String? selfAvatarUrl;

  const _NoteComposerSheet({
    required this.controller,
    required this.selfDisplayName,
    this.selfAvatarUrl,
  });

  @override
  State<_NoteComposerSheet> createState() => _NoteComposerSheetState();
}

enum _PickerTab { emoji, gif }

class _NoteComposerSheetState extends State<_NoteComposerSheet> {
  late final ChatNote? _existing = widget.controller.myNote;
  late final TextEditingController _textController = TextEditingController(
    text: _existing?.content ?? '',
  );
  final TextEditingController _gifSearchController = TextEditingController();

  String? _selectedGifUrl;
  String? _selectedGifTitle;
  _PickerTab _tab = _PickerTab.emoji;
  List<PresetGifItem> _gifs = const [];
  bool _loadingGifs = false;
  bool _submitting = false;
  String? _error;

  int get _runeCount => _textController.text.runes.length;
  bool get _canPublish =>
      !_submitting &&
      (_textController.text.trim().isNotEmpty || _selectedGifUrl != null) &&
      _runeCount <= maxNoteLength;

  @override
  void initState() {
    super.initState();
    _selectedGifUrl = _existing?.gifUrl;
    unawaited(_loadGifs());
  }

  @override
  void dispose() {
    _textController.dispose();
    _gifSearchController.dispose();
    super.dispose();
  }

  Future<void> _loadGifs([String? query]) async {
    setState(() => _loadingGifs = true);
    try {
      final list = await widget.controller.loadPresetGifs(query: query);
      if (!mounted) return;
      setState(() {
        _gifs = list;
        if (_selectedGifUrl != null && _selectedGifTitle == null) {
          for (final g in list) {
            if (g.url == _selectedGifUrl) {
              _selectedGifTitle = g.title;
              break;
            }
          }
        }
      });
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Chưa tải được danh sách GIF mẫu.');
      }
    } finally {
      if (mounted) setState(() => _loadingGifs = false);
    }
  }

  void _insertEmoji(String emoji) {
    final current = _textController.text;
    final addRunes = emoji.runes.length;
    if (current.runes.length + addRunes > maxNoteLength) return;
    final selection = _textController.selection;
    final start = selection.isValid ? selection.start : current.length;
    final end = selection.isValid ? selection.end : current.length;
    final updated = current.replaceRange(start, end, emoji);
    if (updated.runes.length > maxNoteLength) return;
    setState(() {
      _textController.value = TextEditingValue(
        text: updated,
        selection: TextSelection.collapsed(offset: start + emoji.length),
      );
      _error = null;
    });
  }

  Future<void> _publish() async {
    if (!_canPublish) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final trimmed = _textController.text.trim();
      await widget.controller.saveMyNote(
        content: trimmed.isEmpty ? null : trimmed,
        gifUrl: _selectedGifUrl,
      );
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = e is ArgumentError
            ? e.message.toString()
            : e is AuthApiException && e.statusCode == 400
            ? 'Nội dung ghi chú không hợp lệ (tối đa 60 ký tự).'
            : 'Chưa thể đăng ghi chú. Hãy thử lại.';
      });
    }
  }

  Future<void> _delete() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.controller.deleteMyNote();
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = 'Chưa thể xóa ghi chú lúc này.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final previewUri = widget.controller.gifUri(_selectedGifUrl);
    final previewText = _textController.text.trim();

    return Theme(
      data: HomeColors.theme,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _existing == null ? 'Ghi chú mới' : 'Cập nhật ghi chú',
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: HomeColors.textPrimary,
                      ),
                    ),
                  ),
                  if (_existing != null)
                    TextButton.icon(
                      key: const Key('delete-note-button'),
                      onPressed: _submitting ? null : _delete,
                      style: TextButton.styleFrom(
                        foregroundColor: HomeColors.error,
                      ),
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text('Xóa ghi chú'),
                    ),
                  const SizedBox(width: 6),
                  FilledButton(
                    key: const Key('publish-note-button'),
                    onPressed: _canPublish ? _publish : null,
                    child: _submitting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text(
                            'Đăng',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Tự động hết hạn sau 24 giờ · Ghi chú mới sẽ ghi đè ghi chú cũ',
                style: TextStyle(fontSize: 12, color: HomeColors.textSecondary),
              ),
              const SizedBox(height: 16),
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    NoteSpeechBubble(
                      content: previewText.isEmpty ? null : previewText,
                      gifUri: previewUri,
                      placeholder: previewText.isEmpty && previewUri == null
                          ? 'Chia sẻ suy nghĩ của bạn…'
                          : null,
                      compact: false,
                    ),
                    const SizedBox(height: 4),
                    UserAvatar(
                      avatarUrl: widget.selfAvatarUrl,
                      displayName: widget.selfDisplayName,
                      size: 62,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                key: const Key('note-content-input'),
                controller: _textController,
                enabled: !_submitting,
                maxLines: 2,
                minLines: 1,
                inputFormatters: const [
                  _RuneLengthLimitingFormatter(maxNoteLength),
                ],
                onChanged: (_) => setState(() => _error = null),
                style: const TextStyle(color: HomeColors.textPrimary),
                decoration: InputDecoration(
                  hintText: 'Viết ghi chú ngắn hoặc thả emoji…',
                  filled: true,
                  fillColor: const Color(0xFF26262A),
                  counterText: '',
                  suffixIcon: Padding(
                    padding: const EdgeInsets.only(right: 12),
                    child: Align(
                      widthFactor: 1,
                      alignment: Alignment.centerRight,
                      child: Text(
                        '$_runeCount/$maxNoteLength',
                        key: const Key('note-char-counter'),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: _runeCount >= maxNoteLength
                              ? HomeColors.primary
                              : HomeColors.textSecondary,
                        ),
                      ),
                    ),
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: const BorderSide(color: HomeColors.border),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(18),
                    borderSide: const BorderSide(color: HomeColors.border),
                  ),
                ),
              ),
              if (_selectedGifUrl != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: HomeColors.coralLight,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: HomeColors.coralBorder),
                  ),
                  child: Row(
                    children: [
                      if (previewUri != null)
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.network(
                            previewUri.toString(),
                            width: 34,
                            height: 34,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => const Icon(
                              Icons.gif_box_outlined,
                              color: HomeColors.primary,
                            ),
                          ),
                        ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'GIF đính kèm: ${_selectedGifTitle ?? 'Biểu cảm'}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: HomeColors.textPrimary,
                          ),
                        ),
                      ),
                      IconButton(
                        key: const Key('remove-note-gif'),
                        tooltip: 'Gỡ GIF',
                        visualDensity: VisualDensity.compact,
                        onPressed: _submitting
                            ? null
                            : () => setState(() {
                                _selectedGifUrl = null;
                                _selectedGifTitle = null;
                              }),
                        icon: const Icon(Icons.close_rounded, size: 18),
                      ),
                    ],
                  ),
                ),
              ],
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      color: HomeColors.error,
                      fontSize: 12.5,
                    ),
                  ),
                ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      key: const Key('note-tab-emoji'),
                      label: const Text('😊 Emoji'),
                      selected: _tab == _PickerTab.emoji,
                      onSelected: (_) => setState(() => _tab = _PickerTab.emoji),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ChoiceChip(
                      key: const Key('note-tab-gif'),
                      label: const Text('🎬 Kho GIF'),
                      selected: _tab == _PickerTab.gif,
                      onSelected: (_) => setState(() => _tab = _PickerTab.gif),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (_tab == _PickerTab.emoji)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: _quickEmojis
                      .map(
                        (emoji) => InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: _submitting ? null : () => _insertEmoji(emoji),
                          child: Container(
                            width: 42,
                            height: 42,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: const Color(0xFF26262A),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: HomeColors.border),
                            ),
                            child: Text(
                              emoji,
                              style: const TextStyle(fontSize: 21),
                            ),
                          ),
                        ),
                      )
                      .toList(),
                )
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      key: const Key('note-gif-search'),
                      controller: _gifSearchController,
                      onChanged: (q) => unawaited(_loadGifs(q)),
                      style: const TextStyle(color: HomeColors.textPrimary),
                      decoration: InputDecoration(
                        hintText: 'Tìm GIF theo tên hoặc cảm xúc (vui, tim, ngủ…)',
                        prefixIcon: const Icon(Icons.search_rounded, size: 20),
                        isDense: true,
                        filled: true,
                        fillColor: const Color(0xFF26262A),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(
                            color: HomeColors.border,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 210,
                      child: _loadingGifs && _gifs.isEmpty
                          ? const Center(child: CircularProgressIndicator())
                          : _gifs.isEmpty
                          ? const Center(
                              child: Text(
                                'Không tìm thấy GIF phù hợp.',
                                style: TextStyle(
                                  color: HomeColors.textSecondary,
                                ),
                              ),
                            )
                          : LayoutBuilder(
                              builder: (context, constraints) {
                                final cols = constraints.maxWidth >= 400
                                    ? 4
                                    : 3;
                                return GridView.builder(
                                  gridDelegate:
                                      SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: cols,
                                        mainAxisSpacing: 8,
                                        crossAxisSpacing: 8,
                                        childAspectRatio: 0.92,
                                      ),
                                  itemCount: _gifs.length,
                                  itemBuilder: (context, index) {
                                    final item = _gifs[index];
                                    final selected =
                                        _selectedGifUrl == item.url;
                                    final itemUri = widget.controller.gifUri(
                                      item.url,
                                    );
                                    return InkWell(
                                      key: Key('preset-gif-${item.id}'),
                                      borderRadius: BorderRadius.circular(14),
                                      onTap: _submitting
                                          ? null
                                          : () => setState(() {
                                              _selectedGifUrl = item.url;
                                              _selectedGifTitle = item.title;
                                              _error = null;
                                            }),
                                      child: Container(
                                        padding: const EdgeInsets.all(6),
                                        decoration: BoxDecoration(
                                          color: selected
                                              ? HomeColors.coralLight
                                              : const Color(0xFF26262A),
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                          border: Border.all(
                                            color: selected
                                                ? HomeColors.primary
                                                : HomeColors.border,
                                            width: selected ? 2 : 1,
                                          ),
                                        ),
                                        child: Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            Expanded(
                                              child: itemUri == null
                                                  ? const Icon(
                                                      Icons.gif_box_outlined,
                                                      color: HomeColors.primary,
                                                    )
                                                  : ClipRRect(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            10,
                                                          ),
                                                      child: Image.network(
                                                        itemUri.toString(),
                                                        fit: BoxFit.contain,
                                                        errorBuilder:
                                                            (_, _, _) =>
                                                                const Icon(
                                                                  Icons
                                                                      .gif_box_outlined,
                                                                  color:
                                                                      HomeColors
                                                                          .primary,
                                                                ),
                                                      ),
                                                    ),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              item.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w600,
                                                color: HomeColors.textPrimary,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                );
                              },
                            ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

Future<String?> showNoteReplyModal({
  required BuildContext context,
  required ChatController controller,
  required ChatNote note,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: HomeColors.surface,
    constraints: const BoxConstraints(maxWidth: 500),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (sheetContext) =>
        _NoteReplySheet(controller: controller, note: note),
  );
}

class _NoteReplySheet extends StatefulWidget {
  final ChatController controller;
  final ChatNote note;

  const _NoteReplySheet({required this.controller, required this.note});

  @override
  State<_NoteReplySheet> createState() => _NoteReplySheetState();
}

class _NoteReplySheetState extends State<_NoteReplySheet> {
  final TextEditingController _replyController = TextEditingController();
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _replyController.dispose();
    super.dispose();
  }

  String _remainingLabel(DateTime expiresAt) {
    final diff = expiresAt.difference(DateTime.now());
    if (diff.isNegative) return 'Đã hết hạn';
    if (diff.inHours >= 1) return 'Còn ${diff.inHours} giờ';
    final mins = diff.inMinutes.clamp(1, 59);
    return 'Còn $mins phút';
  }

  Future<void> _sendReply() async {
    final text = _replyController.text.trim();
    if (_sending || text.isEmpty) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final conversationId = await widget.controller.replyToNote(
        widget.note,
        text,
      );
      if (mounted) Navigator.of(context).pop(conversationId);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _sending = false;
        _error = e is AuthApiException && e.statusCode == 404
            ? 'Ghi chú này vừa hết hạn hoặc đã bị xóa.'
            : e is AuthApiException && e.statusCode == 403
            ? 'Hiện không thể gửi tin nhắn cho người này.'
            : 'Chưa gửi được phản hồi. Hãy thử lại.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final note = widget.note;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final gifUri = widget.controller.gifUri(note.gifUrl);

    return Theme(
      data: HomeColors.theme,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottomInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                UserAvatar(
                  avatarUrl: note.author.avatarUrl,
                  displayName: note.author.displayName,
                  size: 40,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        note.author.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15.5,
                          color: HomeColors.textPrimary,
                        ),
                      ),
                      Text(
                        '@${note.author.username} · ${_remainingLabel(note.expiresAt)}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: HomeColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  NoteSpeechBubble(
                    content: note.content,
                    gifUri: gifUri,
                    compact: false,
                  ),
                  const SizedBox(height: 4),
                  UserAvatar(
                    avatarUrl: note.author.avatarUrl,
                    displayName: note.author.displayName,
                    size: 64,
                  ),
                ],
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: HomeColors.error,
                    fontSize: 12.5,
                  ),
                ),
              ),
            const SizedBox(height: 20),
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('note-reply-input'),
                    controller: _replyController,
                    autofocus: true,
                    enabled: !_sending,
                    minLines: 1,
                    maxLines: 3,
                    textCapitalization: TextCapitalization.sentences,
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => _sendReply(),
                    style: const TextStyle(color: HomeColors.textPrimary),
                    decoration: InputDecoration(
                      hintText:
                          'Trả lời ghi chú của ${note.author.displayName}…',
                      filled: true,
                      fillColor: const Color(0xFF26262A),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(22),
                        borderSide: const BorderSide(color: HomeColors.border),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  key: const Key('note-reply-send'),
                  tooltip: 'Gửi phản hồi vào đoạn chat',
                  onPressed:
                      !_sending && _replyController.text.trim().isNotEmpty
                      ? _sendReply
                      : null,
                  icon: _sending
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send_rounded),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
