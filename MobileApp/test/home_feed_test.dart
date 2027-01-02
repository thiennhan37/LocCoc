import 'home_screen_test.dart' show FakeCameraSession;
import 'package:mobile_app/features/home/application/camera_session.dart';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/home/presentation/screens/home_screen.dart';
import 'package:mobile_app/features/home/presentation/screens/capture_moment_screen.dart';
import 'package:mobile_app/features/posts/presentation/photo_editor_screen.dart';
import 'package:mobile_app/features/auth/data/services/google_sign_in_service.dart';
import 'user_social_test.dart' as fixtures;
import 'package:mobile_app/features/chat/data/chat_api.dart';
import 'package:mobile_app/features/chat/presentation/chat_controller.dart';
import 'chat_controller_test.dart' show FakeRealtime;

void main() {
  group('Home feed freshness', () {
    late FakeCameraSession camera;
    late FakeRealtime socket;
    late List<String> ids;
    late int requests;

    Future<void> openHome(WidgetTester tester) async {
      camera = FakeCameraSession()..status = CameraStatus.ready;
      socket = FakeRealtime();
      ids = ['first', 'older'];
      requests = 0;
      final api = fixtures.apiFor((request) async {
        if (request.url.path == '/posts/feed') {
          requests++;
          return fixtures.json({
            'data': [
              for (final id in ids)
                {
                  'id': id,
                  'ownerId': 'friend',
                  'mediaKey': '/unsupported',
                  'mediaType': 0,
                  'authorName': 'Minh',
                  'createdAt': '2026-11-17T00:00:00Z',
                  'mine': false,
                  'seen': false,
                },
            ],
            'nextCursor': null,
          });
        }
        if (request.url.path.startsWith('/chat/')) {
          return fixtures.json({'data': [], 'nextCursor': null});
        }
        return fixtures.json({'friendCount': 1, 'unseenCount': 0});
      });
      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            session: fixtures.session,
            camera: camera,
            userApi: api,
            chatControllerFactory: () =>
                ChatController(api: ChatApi(api), socket: socket),
            googleAuthService: GoogleAuthService(apiClient: api.auth),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(socket.tokens, [fixtures.session.accessToken]);
    }

    Future<void> swipe(WidgetTester tester, double dy) async {
      await tester.drag(
        find.byKey(const ValueKey('feed-pager')),
        Offset(0, dy),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'feed:new checks once immediately and reconnect recovers a missed post',
      (tester) async {
        await openHome(tester);
        await swipe(tester, -650);
        ids.insert(0, 'live');
        socket.emit('feed:new', {'postId': 'live', 'ownerId': 'friend'});
        await tester.pumpAndSettle();
        expect(requests, 2);
        expect(find.byKey(const ValueKey('live')), findsOneWidget);
        socket.emit('disconnect', {});
        ids.insert(0, 'missed');
        socket.emit('connect', {});
        await tester.pumpAndSettle();
        expect(requests, 3);
        expect(find.byKey(const ValueKey('missed')), findsOneWidget);
        await tester.pumpWidget(const SizedBox());
        expect(socket.stream.isClosed, isTrue);
        camera.dispose();
      },
    );

    testWidgets('feed:new waits for the reader to return to the first card', (
      tester,
    ) async {
      await openHome(tester);
      await swipe(tester, -650);
      await swipe(tester, -650);
      ids.insert(0, 'newer');
      socket.emit('feed:new', {'postId': 'newer', 'ownerId': 'friend'});
      await tester.pumpAndSettle();
      expect(requests, 1);
      expect(find.byKey(const ValueKey('older')), findsOneWidget);
      await swipe(tester, 650);
      expect(find.byKey(const ValueKey('newer')), findsOneWidget);
      expect(requests, 2);
      await tester.pumpWidget(const SizedBox());
      camera.dispose();
    });

    testWidgets(
      'Home reuses the socket in Chat and applies a hint when Chat closes',
      (tester) async {
        await openHome(tester);
        await swipe(tester, -650);
        await tester.tap(find.byKey(const Key('home_chat')).hitTestable());
        await tester.pumpAndSettle();
        ids.insert(0, 'covered');
        socket.emit('feed:new', {'postId': 'covered', 'ownerId': 'friend'});
        await tester.pumpAndSettle();
        expect(requests, 1);
        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('covered')), findsOneWidget);
        expect(socket.tokens.length, 1);
        expect(socket.stream.isClosed, isFalse);
        await tester.pumpWidget(const SizedBox());
        camera.dispose();
      },
    );

    testWidgets(
      'fallback polls only while visible and resumes with the session',
      (tester) async {
        await openHome(tester);
        await swipe(tester, -650);
        ids.insert(0, 'new');
        await tester.pump(const Duration(seconds: 30));
        await tester.pumpAndSettle();
        expect(requests, 2);
        expect(find.byKey(const ValueKey('new')), findsOneWidget);
        tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        final beforePause = requests;
        ids.insert(0, 'resumed');
        await tester.pump(const Duration(seconds: 30));
        expect(requests, beforePause);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('resumed')), findsOneWidget);
        expect(socket.disconnects, 1);
        expect(socket.tokens.length, 2);

        await tester.tap(find.byKey(const ValueKey('home_tab_profile')));
        await tester.pumpAndSettle();
        final beforeAway = requests;
        ids.insert(0, 'returned');
        await tester.pump(const Duration(seconds: 30));
        expect(requests, beforeAway);
        await tester.tap(find.byKey(const ValueKey('home_tab_home')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('returned')), findsOneWidget);

        await tester.pumpWidget(const SizedBox());
        camera.dispose();
      },
    );
  });

  testWidgets('home author menu filters posts to the selected friend', (
    tester,
  ) async {
    final camera = FakeCameraSession()..status = CameraStatus.ready;
    final api = fixtures.apiFor((request) async {
      if (request.url.path.endsWith('/friends')) {
        return fixtures.json({
          'data': [
            {'id': 'friend', 'displayName': 'Minh', 'avatarUrl': null},
          ],
          'hasMore': false,
        });
      }
      if (request.url.path == '/posts/feed') {
        final ownerId = request.url.queryParameters['ownerId'];
        if (ownerId != null) expect(request.url.queryParameters['limit'], '10');
        return fixtures.json({
          'data': [
            for (final owner
                in ownerId == null
                    ? [fixtures.session.user.id, 'friend']
                    : [ownerId])
              {
                'id': owner,
                'ownerId': owner,
                'mediaKey': '/unsupported',
                'mediaType': 0,
                'authorName': owner == 'friend' ? 'Minh' : 'Tôi',
                'createdAt': '2026-11-17T00:00:00Z',
                'caption': '',
                'mine': owner != 'friend',
                'seen': false,
              },
          ],
          'nextCursor': null,
        });
      }
      return fixtures.json({'friendCount': 1, 'unseenCount': 0});
    });
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          session: fixtures.session,
          camera: camera,
          userApi: api,
          googleAuthService: GoogleAuthService(apiClient: api.auth),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tất cả bạn bè').hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Minh'));
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const ValueKey('feed-pager')),
      const Offset(0, -650),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('friend')), findsOneWidget);
    expect(find.byKey(ValueKey(fixtures.session.user.id)), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    camera.dispose();
  });

  testWidgets('gallery opens from top-left header and back retains feed page', (
    tester,
  ) async {
    final camera = FakeCameraSession()..status = CameraStatus.ready;
    final api = fixtures.apiFor((request) async {
      if (request.url.path == '/posts/feed') {
        return fixtures.json({
          'data': [
            {
              'id': '11111111-1111-4111-8111-111111111111',
              'ownerId': fixtures.session.user.id,
              'mediaKey': '/posts/media/11111111-1111-4111-8111-111111111111',
              'mediaType': 0,
              'authorName': 'Me',
              'createdAt': '2026-11-17T00:00:00Z',
              'caption': '',
              'mine': true,
              'seen': false,
            },
          ],
          'nextCursor': null,
        });
      }
      return fixtures.json({'friendCount': 0, 'unseenCount': 0});
    });
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          session: fixtures.session,
          camera: camera,
          userApi: api,
          googleAuthService: GoogleAuthService(apiClient: api.auth),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final button = find
        .byKey(const ValueKey('open-photo-gallery'))
        .hitTestable();
    expect(button, findsOneWidget);
    expect(tester.getTopLeft(button).dy, lessThan(160));
    await tester.drag(
      find.byKey(const ValueKey('feed-pager')),
      const Offset(0, -650),
    );
    await tester.pumpAndSettle();
    expect(button, findsOneWidget);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('Tất cả'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(button, findsOneWidget);
    await tester.drag(
      find.byKey(const ValueKey('feed-pager')),
      const Offset(0, 650),
    );
    await tester.pumpAndSettle();
    expect(button, findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    camera.dispose();
  });

  testWidgets('profile memories shortcut loads personal calendar', (
    tester,
  ) async {
    final camera = FakeCameraSession()..status = CameraStatus.ready;
    var loads = 0;
    final api = fixtures.apiFor((request) async {
      if (request.url.path == '/posts/feed') {
        loads++;
        return fixtures.json({'data': [], 'nextCursor': null});
      }
      return fixtures.json({'friendCount': 0, 'unseenCount': 0});
    });
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          session: fixtures.session,
          camera: camera,
          userApi: api,
          initialTab: 2,
          googleAuthService: GoogleAuthService(apiClient: api.auth),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(loads, 1);
    await tester.ensureVisible(find.text('Xem tất cả'));
    await tester.tap(find.text('Xem tất cả'));
    await tester.pumpAndSettle();
    expect(loads, 2);
    expect(
      find.byKey(const PageStorageKey('memories-calendar')),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
    camera.dispose();
  });

  testWidgets(
    'Home reloads real feed after publish; failed images are not viewed',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final camera = FakeCameraSession()..status = CameraStatus.ready;
      var loads = 0, views = 0;
      final api = fixtures.apiFor((request) async {
        if (request.url.path == '/posts/feed') {
          loads++;
          final id = loads == 1
              ? '11111111-1111-4111-8111-111111111111'
              : '22222222-2222-4222-8222-222222222222';
          return fixtures.json({
            'data': [
              {
                'id': id,
                'ownerId': fixtures.session.user.id,
                'mediaKey': '/posts/media/$id',
                'mediaType': 0,
                'authorName': 'Alice',
                'createdAt': '2026-11-13T00:00:00Z',
                'caption': loads == 1 ? 'Bài trước' : 'Bài vừa đăng',
                'mine': true,
                'seen': false,
              },
              {
                'id': '33333333-3333-4333-8333-333333333333',
                'ownerId': 'friend',
                'mediaKey': '/posts/media/33333333-3333-4333-8333-333333333333',
                'mediaType': 0,
                'authorName': 'Bạn của tôi',
                'createdAt': '2026-11-13T00:00:00Z',
                'caption': '',
                'mine': false,
                'seen': false,
              },
            ],
            'nextCursor': null,
          });
        }
        if (request.url.path.endsWith('/seen')) views++;
        return fixtures.json({
          'unseenCount': 0,
          'unreadCount': 0,
          'friendCount': 0,
        });
      });
      await tester.pumpWidget(
        MaterialApp(
          home: HomeScreen(
            session: fixtures.session,
            camera: camera,
            userApi: api,
            googleAuthService: GoogleAuthService(apiClient: api.auth),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(loads, 1);
      expect(find.byType(CaptureMomentScreen), findsOneWidget);
      expect(
        tester
            .widget<CaptureMomentScreen>(find.byType(CaptureMomentScreen))
            .userApi,
        same(api),
      );
      tester
          .widget<CaptureMomentScreen>(find.byType(CaptureMomentScreen))
          .onPublished!(
        PublishedPhoto(Uint8List(0), '22222222-2222-4222-8222-222222222222'),
      );
      await tester.pumpAndSettle();
      expect(loads, 2);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const ValueKey('capture-moment')),
        const Offset(0, -650),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('22222222-2222-4222-8222-222222222222')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('11111111-1111-4111-8111-111111111111')),
        findsNothing,
      );
      expect(find.text('Bài vừa đăng'), findsNothing);
      expect(camera.stops, greaterThan(0));
      await tester.drag(
        find.byKey(const ValueKey('feed-pager')),
        const Offset(0, -650),
      );
      await tester.pumpAndSettle();
      expect(find.text('Bạn của tôi').hitTestable(), findsOneWidget);
      await tester.drag(
        find.byKey(const ValueKey('feed-pager')),
        const Offset(0, 650),
      );
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const ValueKey('feed-pager')),
        const Offset(0, 650),
      );
      await tester.pumpAndSettle();
      expect(
        find.byTooltip('Chọn ảnh từ thư viện').hitTestable(),
        findsOneWidget,
      );
      expect(camera.starts, greaterThan(1));

      await tester.pump(const Duration(seconds: 2));
      expect(views, 0);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      camera.dispose();
    },
  );
}
