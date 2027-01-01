import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/core/theme/app_theme.dart';
import 'package:mobile_app/features/auth/data/services/google_sign_in_service.dart';
import 'package:mobile_app/features/chat/data/chat_api.dart';
import 'package:mobile_app/features/chat/domain/chat_models.dart';
import 'package:mobile_app/features/chat/presentation/chat_controller.dart';
import 'package:mobile_app/features/chat/presentation/chat_screens.dart';
import 'package:mobile_app/features/home/presentation/screens/home_screen.dart';
import 'package:mobile_app/features/home/presentation/widgets/home_navigation.dart';
import 'chat_controller_test.dart' as fixtures;
import 'user_social_test.dart' as social;

class FakeNotesChatApi extends fixtures.FakeChatApi
    implements ChatNotesRepository {
  ChatNote? currentMyNote;
  List<ChatNote> currentFriendNotes;
  final List<PresetGifItem> catalog;
  int upsertCalls = 0;
  int deleteCalls = 0;

  FakeNotesChatApi({
    this.currentMyNote,
    List<ChatNote>? friendNotes,
    List<PresetGifItem>? gifs,
  }) : currentFriendNotes = friendNotes ?? [],
       catalog =
           gifs ??
           const [
             PresetGifItem(
               id: 'happy',
               title: 'Vui vẻ',
               url: '/chat/gifs/happy.gif',
               tags: ['vui', 'cuoi', 'happy'],
             ),
             PresetGifItem(
               id: 'love',
               title: 'Thả tim',
               url: '/chat/gifs/love.gif',
               tags: ['tim', 'yeu', 'tha tim', 'love'],
             ),
             PresetGifItem(
               id: 'sleepy',
               title: 'Buồn ngủ',
               url: '/chat/gifs/sleepy.gif',
               tags: ['buon ngu', 'ngu', 'sleepy'],
             ),
           ];

  @override
  Future<ChatNotesFeed> listNotes() async => ChatNotesFeed(
    myNote: currentMyNote,
    friendNotes: List.of(currentFriendNotes),
  );

  @override
  Future<ChatNote> upsertMyNote({String? content, String? gifUrl}) async {
    upsertCalls++;
    final now = DateTime.now().toUtc();
    final saved = ChatNote(
      id: currentMyNote?.id ?? 'note-self-1',
      userId: accountId,
      author: const ChatPeer('me', 'minhanh', 'Minh Anh', null),
      mine: true,
      content: content,
      gifUrl: gifUrl,
      createdAt: now,
      expiresAt: now.add(const Duration(hours: 24)),
    );
    currentMyNote = saved;
    return saved;
  }

  @override
  Future<void> deleteMyNote() async {
    deleteCalls++;
    currentMyNote = null;
  }

  @override
  Future<List<PresetGifItem>> listGifs({String? query}) async => catalog;

  @override
  Future<ChatNoteReplyResult> replyToNote({
    required String noteId,
    required String clientMessageId,
    required String text,
  }) async {
    final note = currentFriendNotes.firstWhere((n) => n.id == noteId);
    final msg = ChatMessage(
      id: 'reply-msg-1',
      conversationId: current.id,
      senderId: accountId,
      clientMessageId: clientMessageId,
      sequence: BigInt.one,
      text: text,
      noteAttachment: ChatNoteAttachment(
        noteId: note.id,
        authorId: note.userId,
        content: note.content,
        gifUrl: note.gifUrl,
        createdAt: note.createdAt,
      ),
      createdAt: DateTime.utc(2026, 11, 29, 10, 5),
    );
    current = current.copyWith(lastMessage: msg);
    onHistory = (_) async => ChatMessagePage([msg], false);
    return ChatNoteReplyResult(conversationId: current.id, message: msg);
  }
}

void main() {
  testWidgets(
    'NotesBar renders self tile first, enforces 60-char & preset GIF selection, overwrites, and deletes note',
    (tester) async {
      final api = FakeNotesChatApi();
      final socket = fixtures.FakeRealtime();
      final c = ChatController(api: api, socket: socket);

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: ChatInboxScreen(
            controller: c,
            selfDisplayName: 'Minh Anh',
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('chat-notes-bar')), findsOneWidget);
      expect(find.text('Ghi chú của bạn'), findsOneWidget);

      await tester.tap(find.byKey(const Key('note-item-self')));
      await tester.pumpAndSettle();

      expect(find.text('Ghi chú mới'), findsOneWidget);
      expect(find.text('0/60'), findsOneWidget);

      // Overlong input is capped at 60 Unicode characters.
      await tester.enterText(
        find.byKey(const Key('note-content-input')),
        'A' * 75,
      );
      await tester.pump();
      expect(find.text('60/60'), findsOneWidget);

      // Switch to Preset GIF library, filter by Vietnamese keyword, and select GIF.
      await tester.enterText(
        find.byKey(const Key('note-content-input')),
        'Đang vui quá 😊',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('note-tab-gif')));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('note-gif-search')), 'tha tim');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('preset-gif-love')), findsOneWidget);
      expect(find.byKey(const Key('preset-gif-sleepy')), findsNothing);

      await tester.tap(find.byKey(const Key('preset-gif-love')));
      await tester.pump();
      expect(find.textContaining('GIF đính kèm: Thả tim'), findsOneWidget);

      await tester.tap(find.byKey(const Key('publish-note-button')));
      await tester.pumpAndSettle();

      expect(api.upsertCalls, 1);
      expect(c.myNote?.content, 'Đang vui quá 😊');
      expect(c.myNote?.gifUrl, '/chat/gifs/love.gif');
      expect(find.text('Đang vui quá 😊'), findsOneWidget);

      // Reopen composer to overwrite and then delete note.
      await tester.tap(find.byKey(const Key('note-item-self')));
      await tester.pumpAndSettle();
      expect(find.text('Cập nhật ghi chú'), findsOneWidget);
      expect(find.byKey(const Key('delete-note-button')), findsOneWidget);

      await tester.tap(find.byKey(const Key('delete-note-button')));
      await tester.pumpAndSettle();

      expect(api.deleteCalls, 1);
      expect(c.myNote, isNull);

      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );

  testWidgets(
    'Tapping friend note opens reply modal, sends Reply-to-DM, and renders quoted note in ChatDetailScreen',
    (tester) async {
      final futureExpiry = DateTime.now().toUtc().add(const Duration(hours: 20));
      final friendNote = ChatNote(
        id: 'note-friend-1',
        userId: 'peer',
        author: const ChatPeer('peer', 'banbe', 'Hoàng Nam', null),
        mine: false,
        content: 'Tối nay đi cà phê không? ☕',
        gifUrl: '/chat/gifs/happy.gif',
        createdAt: DateTime.now().toUtc(),
        expiresAt: futureExpiry,
      );
      final api = FakeNotesChatApi(friendNotes: [friendNote]);
      final socket = fixtures.FakeRealtime();
      final c = ChatController(
        api: api,
        socket: socket,
        idGenerator: () => '00000000-0000-4000-8000-000000000123',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: ChatInboxScreen(controller: c, selfDisplayName: 'Minh Anh'),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('note-item-peer')), findsOneWidget);
      expect(find.text('Tối nay đi cà phê không? ☕'), findsOneWidget);

      await tester.tap(find.byKey(const Key('note-item-peer')));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('note-reply-input')), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('note-reply-input')),
        '7h tối ở quán quen nhé!',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('note-reply-send')));
      await tester.pumpAndSettle();

      // Automatically navigated into 1-1 DM with quoted Note preview card.
      expect(find.byKey(const Key('chat-note-quote-reply-msg-1')), findsOneWidget);
      expect(find.text('Đã trả lời ghi chú'), findsOneWidget);
      expect(find.text('Tối nay đi cà phê không? ☕'), findsOneWidget);
      expect(find.text('7h tối ở quán quen nhé!'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      c.dispose();
    },
  );

  testWidgets(
    'Friends tab displays Đăng ghi chú plus button, opens Note composer, and renders active notes',
    (tester) async {
      final friendNote = ChatNote(
        id: 'note-friend-2',
        userId: 'peer',
        author: const ChatPeer('peer', 'nam', 'Nam', null),
        mine: false,
        content: 'Hôm nay trời đẹp quá ✨',
        gifUrl: '/chat/gifs/happy.gif',
        createdAt: DateTime.now().toUtc(),
        expiresAt: DateTime.now().toUtc().add(const Duration(hours: 20)),
      );
      final notesApi = FakeNotesChatApi(friendNotes: [friendNote]);
      final users = social.apiFor((request) async {
        final path = request.url.path;
        if (path == '/posts/feed') {
          return social.json({'data': [], 'nextCursor': null});
        }
        if (path.contains('/friends')) {
          return social.json({'items': [], 'total': 0});
        }
        return social.json({
          'friendCount': 1,
          'unseenCount': 0,
          'unreadCount': 0,
        });
      });

      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            session: social.session,
            userApi: users,
            profile: const {'displayName': 'Minh Anh'},
            googleAuthService: GoogleAuthService(apiClient: users.auth),
            initialDestination: HomeTab.friends,
            chatControllerFactory: () => ChatController(
              api: notesApi,
              socket: fixtures.FakeRealtime(),
              idGenerator: () => '00000000-0000-4000-8000-000000000999',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Đăng ghi chú'), findsOneWidget);
      expect(find.text('Thêm tin'), findsNothing);
      // Existing friend icons remain displayed as before
      expect(find.text('Thảo Vy'), findsOneWidget);
      expect(find.text('Linh'), findsOneWidget);
      expect(find.text('Hôm nay trời đẹp quá ✨'), findsOneWidget);
      expect(find.byKey(const Key('friends-my-note-item')), findsNothing);

      await tester.tap(find.byKey(const Key('friends-post-note-button')));
      await tester.pumpAndSettle();

      expect(find.text('Ghi chú mới'), findsOneWidget);
      await tester.enterText(
        find.byKey(const Key('note-content-input')),
        'Chào buổi tối nhé 🌙',
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('publish-note-button')));
      await tester.pumpAndSettle();

      expect(notesApi.upsertCalls, 1);
      expect(find.byKey(const Key('friends-my-note-item')), findsOneWidget);
      expect(find.text('Ghi chú của bạn'), findsOneWidget);
      expect(find.text('Chào buổi tối nhé 🌙'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
    },
  );
}
