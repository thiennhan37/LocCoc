import 'dart:ui';
import 'package:flutter/material.dart';
import '../../../../core/widgets/user_avatar.dart';
import '../../home/presentation/widgets/home_theme.dart';
import '../domain/chat_models.dart';
import 'chat_controller.dart';

class NotesBar extends StatelessWidget {
  final ChatController controller;
  final String selfDisplayName;
  final String? selfAvatarUrl;
  final VoidCallback onComposeTap;
  final ValueChanged<ChatNote> onFriendNoteTap;

  const NotesBar({
    super.key,
    required this.controller,
    required this.selfDisplayName,
    this.selfAvatarUrl,
    required this.onComposeTap,
    required this.onFriendNoteTap,
  });

  @override
  Widget build(BuildContext context) {
    if (!controller.supportsNotes) return const SizedBox.shrink();
    final myNote = controller.myNote;
    final friends = controller.friendNotes;

    return Container(
      key: const Key('chat-notes-bar'),
      padding: const EdgeInsets.only(top: 6, bottom: 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFF232326))),
      ),
      child: SizedBox(
        height: 138,
        child: ScrollConfiguration(
          behavior: ScrollConfiguration.of(context).copyWith(
            dragDevices: const {
              PointerDeviceKind.touch,
              PointerDeviceKind.mouse,
              PointerDeviceKind.trackpad,
            },
          ),
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: 1 + friends.length,
            separatorBuilder: (_, _) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              if (index == 0) {
                return _NoteAvatarTile(
                  key: const Key('note-item-self'),
                  label: 'Ghi chú của bạn',
                  displayName: selfDisplayName,
                  avatarUrl: selfAvatarUrl ?? myNote?.author.avatarUrl,
                  note: myNote,
                  gifUri: controller.gifUri(myNote?.gifUrl),
                  isSelf: true,
                  onTap: onComposeTap,
                );
              }
              final item = friends[index - 1];
              return _NoteAvatarTile(
                key: Key('note-item-${item.userId}'),
                label: item.author.displayName,
                displayName: item.author.displayName,
                avatarUrl: item.author.avatarUrl,
                note: item,
                gifUri: controller.gifUri(item.gifUrl),
                isSelf: false,
                onTap: () => onFriendNoteTap(item),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _NoteAvatarTile extends StatelessWidget {
  final String label;
  final String displayName;
  final String? avatarUrl;
  final ChatNote? note;
  final Uri? gifUri;
  final bool isSelf;
  final VoidCallback onTap;

  const _NoteAvatarTile({
    super.key,
    required this.label,
    required this.displayName,
    required this.avatarUrl,
    required this.note,
    required this.gifUri,
    required this.isSelf,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final hasNote = note != null;
    return Semantics(
      button: true,
      label: isSelf ? 'Ghi chú của bạn' : 'Ghi chú của $label',
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: SizedBox(
          width: 92,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Expanded(
                child: Stack(
                  clipBehavior: Clip.none,
                  alignment: Alignment.bottomCenter,
                  children: [
                    Positioned(
                      bottom: 4,
                      child: Container(
                        padding: const EdgeInsets.all(2.2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: hasNote
                                ? HomeColors.primary
                                : HomeColors.border,
                            width: hasNote ? 2.0 : 1.2,
                          ),
                        ),
                        child: UserAvatar(
                          avatarUrl: avatarUrl,
                          displayName: displayName,
                          size: 56,
                        ),
                      ),
                    ),
                    if (isSelf)
                      Positioned(
                        right: 12,
                        bottom: 2,
                        child: Container(
                          width: 22,
                          height: 22,
                          decoration: BoxDecoration(
                            color: HomeColors.primary,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: HomeColors.background,
                              width: 2,
                            ),
                          ),
                          child: Icon(
                            hasNote ? Icons.edit_rounded : Icons.add_rounded,
                            size: 13,
                            color: const Color(0xFF35100B),
                          ),
                        ),
                      ),
                    Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: NoteSpeechBubble(
                          content: note?.content,
                          gifUri: gifUri,
                          placeholder: isSelf && !hasNote
                              ? 'Chia sẻ…'
                              : null,
                          compact: true,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 5),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: hasNote ? FontWeight.w600 : FontWeight.w500,
                  color: isSelf && !hasNote
                      ? HomeColors.textSecondary
                      : HomeColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class NoteSpeechBubble extends StatelessWidget {
  final String? content;
  final Uri? gifUri;
  final String? placeholder;
  final bool compact;

  const NoteSpeechBubble({
    super.key,
    this.content,
    this.gifUri,
    this.placeholder,
    this.compact = true,
  });

  @override
  Widget build(BuildContext context) {
    final hasText = content != null && content!.trim().isNotEmpty;
    final hasGif = gifUri != null;
    if (!hasText && !hasGif && placeholder == null) {
      return const SizedBox.shrink();
    }

    final gifSize = compact ? (hasText ? 26.0 : 36.0) : 92.0;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          constraints: BoxConstraints(
            minWidth: compact ? 46 : 84,
            maxWidth: compact ? 92 : 260,
          ),
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 8 : 14,
            vertical: compact ? 5 : 10,
          ),
          decoration: BoxDecoration(
            color: const Color(0xFF28282D),
            borderRadius: BorderRadius.circular(compact ? 14 : 20),
            border: Border.all(
              color: placeholder != null
                  ? HomeColors.border
                  : HomeColors.coralBorder.withValues(alpha: 0.75),
              width: 1,
            ),
            boxShadow: const [
              BoxShadow(
                color: Colors.black54,
                blurRadius: 8,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: placeholder != null
              ? Text(
                  placeholder!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: HomeColors.textSecondary,
                  ),
                )
              : compact
              ? Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (hasGif)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(7),
                        child: Image.network(
                          gifUri.toString(),
                          width: gifSize,
                          height: gifSize,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => Icon(
                            Icons.gif_box_outlined,
                            size: gifSize * 0.8,
                            color: HomeColors.primary,
                          ),
                        ),
                      ),
                    if (hasGif && hasText) const SizedBox(width: 5),
                    if (hasText)
                      Flexible(
                        child: Text(
                          content!,
                          maxLines: hasGif ? 1 : 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 11,
                            height: 1.2,
                            fontWeight: FontWeight.w600,
                            color: HomeColors.textPrimary,
                          ),
                        ),
                      ),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (hasGif)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Image.network(
                          gifUri.toString(),
                          width: gifSize,
                          height: gifSize,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) => const SizedBox(
                            width: 72,
                            height: 72,
                            child: Icon(
                              Icons.gif_box_outlined,
                              size: 40,
                              color: HomeColors.primary,
                            ),
                          ),
                        ),
                      ),
                    if (hasGif && hasText) const SizedBox(height: 8),
                    if (hasText)
                      Text(
                        content!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 16,
                          height: 1.35,
                          fontWeight: FontWeight.w600,
                          color: HomeColors.textPrimary,
                        ),
                      ),
                  ],
                ),
        ),
        Transform.translate(
          offset: const Offset(-8, -2),
          child: Container(
            width: compact ? 7 : 10,
            height: compact ? 7 : 10,
            decoration: BoxDecoration(
              color: const Color(0xFF28282D),
              shape: BoxShape.circle,
              border: Border.all(
                color: placeholder != null
                    ? HomeColors.border
                    : HomeColors.coralBorder.withValues(alpha: 0.7),
                width: 0.8,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
