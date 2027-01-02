import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/home/application/camera_session.dart';
import 'package:mobile_app/features/home/presentation/screens/home_screen.dart';

import 'package:mobile_app/features/posts/data/post_comment_api.dart';
import 'package:mobile_app/features/posts/presentation/post_comments_sheet.dart';

import 'home_screen_test.dart' show FakeCameraSession;
import 'user_social_test.dart' as fixtures;

void main() {
  testWidgets('opens comments from a post and creates a root and a reply', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    const postId = '12345678-1234-1234-1234-123456789000';
    final roots = <Map<String, dynamic>>[];
    final replies = <Map<String, dynamic>>[];
    bool isCounted(Map<String, dynamic> item) =>
        item['moderationStatus'] == 'APPROVED' &&
        const ['CLEAN', 'OFFENSIVE'].contains(item['displayLevel']);
    int commentCount() {
      final countedRoots = roots.where(isCounted).toList();
      final countedIds = countedRoots.map((item) => item['id']).toSet();
      return countedRoots.length +
          replies
              .where(
                (item) =>
                    countedIds.contains(item['parentId']) && isCounted(item),
              )
              .length;
    }

    final camera = FakeCameraSession()..status = CameraStatus.ready;
    final api = fixtures.apiFor((request) async {
      final path = request.url.path;
      if (path == '/posts/feed') {
        return fixtures.json({
          'data': [
            {
              'id': postId,
              'ownerId': fixtures.session.user.id,
              'mediaKey': '/unsupported',
              'mediaType': 0,
              'authorName': 'Chủ bài',
              'createdAt': '2026-12-29T08:00:00Z',
              'mine': true,
              'seen': false,
              'canComment': true,
              'commentCount': commentCount(),
            },
          ],
        });
      }
      if (path.endsWith('/reactions')) {
        return fixtures.json({'counts': {}, 'myReaction': null});
      }
      if (path == '/posts/$postId/comments') {
        if (request.method == 'GET') {
          final parent = request.url.queryParameters['parentId'];
          return fixtures.json({
            'items': parent == null ? roots : replies,
            'nextCursor': null,
            'commentCount': commentCount(),
          });
        }
        expect(request.method, 'POST');
        final input = jsonDecode(request.body) as Map<String, dynamic>;
        expect(input['requestId'], matches(RegExp(r'^[0-9a-f-]{36}$')));
        final parent = input['parentId'];
        if (parent != null) expect(parent, roots.single['id']);
        final item = <String, dynamic>{
          'id': parent == null ? 'root' : 'reply',
          'parentId': parent,
          'authorName': 'Chủ bài',
          'body': input['body'],
          'createdAt': '2026-12-29T08:00:00Z',
          'canEdit': true,
          'canHide': false,
          'replyCount': 0,
          'moderationStatus': 'APPROVED',
          'displayLevel': 'CLEAN',
        };
        (parent == null ? roots : replies).add(item);
        if (parent != null) roots.single['replyCount'] = 1;
        return fixtures.json(item);
      }
      if (path == '/posts/$postId/comments/root' && request.method == 'PATCH') {
        roots.single['body'] = jsonDecode(request.body)['body'];
        roots.single['moderationStatus'] = 'UNKNOWN';
        roots.single['editedAt'] = '2026-12-29T09:00:00Z';
        return fixtures.json(roots.single);
      }
      if (path == '/posts/$postId/comments/root' &&
          request.method == 'DELETE') {
        roots.clear();
        return fixtures.json({});
      }
      if (path == '/posts/$postId/comments/peer/hidden' &&
          request.method == 'PUT') {
        roots.removeWhere((item) => item['id'] == 'peer');
        return fixtures.json({});
      }
      return fixtures.json({'friendCount': 0, 'unseenCount': 0});
    });

    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          session: fixtures.session,
          camera: camera,
          userApi: api,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const ValueKey('feed-pager')),
      const Offset(0, -650),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('0 bình luận').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Chưa có bình luận'), findsOneWidget);

    final input = find.byKey(const ValueKey('comment-composer'));
    await tester.enterText(input, 'Màu ảnh đẹp!');
    await tester.tap(find.byTooltip('Gửi bình luận'));
    await tester.pumpAndSettle();
    expect(find.text('Màu ảnh đẹp!'), findsOneWidget);
    expect(find.text('Bình luận 1'), findsOneWidget);
    await tester.tap(find.byTooltip('Đóng'));
    await tester.pumpAndSettle();
    final commentButton = find.byTooltip('1 bình luận').hitTestable();
    expect(
      find.descendant(of: commentButton, matching: find.text('1')),
      findsOneWidget,
    );
    await tester.tap(commentButton);
    await tester.pumpAndSettle();

    await tester.tap(find.text('Trả lời'));
    await tester.pumpAndSettle();
    await tester.enterText(input, 'Cảm ơn bạn!');
    await tester.tap(find.byTooltip('Gửi bình luận'));
    await tester.pumpAndSettle();
    expect(find.text('Cảm ơn bạn!'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Trả lời'), findsNothing);

    await tester.tap(find.byTooltip('Về danh sách bình luận'));
    await tester.pumpAndSettle();
    expect(find.text('Xem 1 trả lời'), findsOneWidget);
    expect(find.text('Bình luận 2'), findsOneWidget);
    Future<void> choose(String action) async {
      await tester.tap(find.byTooltip('Thao tác bình luận'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(action));
      await tester.pumpAndSettle();
    }

    await choose('Sửa');
    tester.view.viewInsets = const FakeViewPadding(bottom: 290);
    addTearDown(tester.view.resetViewInsets);
    await tester.pumpAndSettle();
    await tester.enterText(input, 'Ảnh hoàng hôn đẹp quá!');
    final save = find.byTooltip('Lưu chỉnh sửa');
    expect(tester.getRect(save).bottom, lessThanOrEqualTo(844 - 290));
    await tester.tap(save.hitTestable());
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(find.text('Ảnh hoàng hôn đẹp quá!'), findsOneWidget);
    expect(find.textContaining('Đã sửa'), findsOneWidget);
    expect(find.text('Bình luận chưa được hiển thị'), findsOneWidget);
    expect(find.text('Xem 1 trả lời'), findsNothing);
    expect(find.text('Bình luận 0'), findsOneWidget);
    final peer = {
      ...roots.single,
      'id': 'peer',
      'authorName': 'Minh',
      'body': 'Bình luận của bạn bè',
      'canEdit': false,
      'canHide': true,
      'editedAt': null,
      'replyCount': 0,
      'moderationStatus': 'APPROVED',
    };
    await choose('Xóa');
    expect(
      find.text('Các trả lời trong chuỗi này cũng sẽ bị ẩn.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Hủy'));
    await tester.pumpAndSettle();
    expect(roots, hasLength(1));
    await choose('Xóa');
    await tester.tap(find.byKey(const ValueKey('confirm-delete-comment')));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có bình luận'), findsOneWidget);

    roots.add(peer);
    await tester.tap(find.byTooltip('Đóng'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('0 bình luận').hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('Bình luận 1'), findsOneWidget);
    await tester.tap(find.byTooltip('Thao tác bình luận'));
    await tester.pumpAndSettle();
    expect(find.text('Sửa'), findsNothing);
    expect(find.text('Xóa'), findsNothing);
    await tester.tap(find.text('Ẩn bình luận'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-hide-comment')));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có bình luận'), findsOneWidget);
    expect(find.text('Bình luận 0'), findsOneWidget);
    expect(roots, isEmpty);
    await tester.tap(find.byTooltip('Đóng'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('0 bình luận').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    camera.dispose();
  });

  testWidgets('requests a review and confirms only the edited version', (
    tester,
  ) async {
    final actions = <Map<String, dynamic>>[];
    Map<String, dynamic>? item;
    var count = 0;
    final api = fixtures.apiFor((request) async {
      final path = request.url.path;
      if (request.method == 'GET') {
        return fixtures.json({
          'commentCount': count,
          'items': [if (item case final draft? when count == 0) draft],
        });
      }
      final data = jsonDecode(request.body) as Map<String, dynamic>;
      if (request.method == 'POST' && path == '/posts/sample/comments') {
        item = {
          'id': 'draft',
          'body': data['body'],
          'authorName': 'Tác giả',
          'createdAt': '2026-12-29T08:00:00Z',
          'replyCount': 0,
          'canEdit': true,
          'canHide': false,
          'moderationStatus': 'UNKNOWN',
          'moderationAction': 'BLOCKED',
          'contentVersion': 1,
          'canRequestReview': true,
        };
      } else if (request.method == 'PATCH' && path.endsWith('/draft')) {
        item = {
          ...item!,
          'body': data['body'],
          'moderationAction': 'UNCERTAIN_CONFIRM',
          'contentVersion': 2,
          'reviewRequested': false,
        };
      } else if (request.method == 'PUT' &&
          path.endsWith('/draft/moderation')) {
        actions.add(data);
        if (data['action'] == 'REQUEST_REVIEW') {
          item = {...item!, 'reviewRequested': true};
        } else {
          expect(data['action'], 'CONFIRM');
          item = {
            ...item!,
            'moderationStatus': 'APPROVED',
            'moderationAction': null,
            'displayLevel': 'OFFENSIVE',
          };
          count++;
        }
      } else {
        fail('Unexpected request ${request.method} $path');
      }
      return fixtures.json(item!);
    });
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PostCommentsSheet(
            postId: 'sample',
            comments: PostCommentApi(api),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final input = find.byKey(const ValueKey('comment-composer'));
    await tester.enterText(input, 'Câu đầu');
    await tester.tap(find.byTooltip('Gửi bình luận'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(input).controller!.text, 'Câu đầu');
    expect(find.text('Bình luận 0'), findsOneWidget);
    expect(find.text('Vẫn gửi'), findsNothing);

    await tester.tap(find.text('Yêu cầu xem xét lại'));
    await tester.pumpAndSettle();
    expect(find.text('Đã gửi yêu cầu xem xét'), findsOneWidget);
    expect(find.text('Yêu cầu xem xét lại'), findsNothing);
    expect(find.text('Bình luận 0'), findsOneWidget);

    await tester.tap(find.text('Chỉnh sửa'));
    await tester.enterText(input, 'Câu đã chỉnh sửa');
    await tester.pump();
    await tester.tap(find.byTooltip('Lưu chỉnh sửa'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(input).controller!.text,
      'Câu đã chỉnh sửa',
    );
    expect(find.text('Vẫn gửi'), findsOneWidget);
    expect(find.text('Đã gửi yêu cầu xem xét'), findsNothing);
    await tester.tap(find.text('Vẫn gửi'));
    await tester.pumpAndSettle();
    expect(find.text('Bình luận 1'), findsOneWidget);
    expect(find.text('Câu đã chỉnh sửa'), findsNothing);
    expect(actions, [
      {'contentVersion': 1, 'action': 'REQUEST_REVIEW'},
      {'contentVersion': 2, 'action': 'CONFIRM'},
    ]);
    expect(tester.takeException(), isNull);
  });

  for (final owner in [false, true]) {
    testWidgets('shows comment modes for ${owner ? 'owner' : 'friend'}', (
      tester,
    ) async {
      final requests = <String>[];
      final api = fixtures.apiFor((request) async {
        final view = request.url.queryParameters['view'] ?? 'DEFAULT';
        requests.add(view);
        expect(owner || view != 'ALL', isTrue);
        return fixtures.json({
          'canViewAll': owner,
          'commentCount': 2,
          'items': [
            for (final (level, body) in [
              ('CLEAN', 'Ảnh đẹp quá'),
              if (view != 'DEFAULT') ('OFFENSIVE', 'Bình luận hạn chế'),
              if (view == 'ALL') ('HATE', 'Nội dung chỉ chủ bài xem'),
            ])
              {
                'id': level,
                'displayLevel': level,
                'authorName': 'Bạn bè',
                'createdAt': '2026-12-29T08:00:00Z',
                'body': body,
                'canEdit': false,
                'canHide': owner,
                'replyCount': 0,
              },
          ],
        });
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PostCommentsSheet(
              postId: 'sample',
              comments: PostCommentApi(api),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final modes = find.byKey(const ValueKey('comment-view'));
      expect(find.text('Ảnh đẹp quá'), findsOneWidget);
      expect(find.text('Bình luận hạn chế'), findsNothing);
      expect(find.text('Bình luận 2'), findsOneWidget);
      await tester.tap(modes);
      await tester.pumpAndSettle();
      expect(find.text('Xem tất cả'), owner ? findsOneWidget : findsNothing);
      await tester.tap(find.text('Xem bình luận có thể gây khó chịu').last);
      await tester.pumpAndSettle();
      expect(find.text('Bình luận hạn chế'), findsOneWidget);
      expect(find.text('Nội dung chỉ chủ bài xem'), findsNothing);
      expect(requests, ['DEFAULT', 'EXPANDED']);

      if (owner) {
        await tester.tap(modes);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Xem tất cả').last);
        await tester.pumpAndSettle();
        expect(requests.last, 'ALL');
        expect(find.text('Nội dung chỉ chủ bài xem'), findsNothing);
        await tester.tap(find.text('Hiện bình luận thù ghét'));
        await tester.pumpAndSettle();
        expect(find.text('Nội dung chỉ chủ bài xem'), findsOneWidget);
        expect(find.text('Bình luận 2'), findsOneWidget);
        await tester.tap(modes);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Hiển thị mặc định').last);
        await tester.pumpAndSettle();
        expect(requests.last, 'DEFAULT');
        expect(find.text('Nội dung chỉ chủ bài xem'), findsNothing);
        expect(find.text('Bình luận hạn chế'), findsNothing);
      }
    });
  }
}
