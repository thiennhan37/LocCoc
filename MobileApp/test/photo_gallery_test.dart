import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/home/presentation/widgets/author_picker.dart';
import 'package:mobile_app/features/posts/application/gallery_controller.dart';
import 'package:mobile_app/features/posts/presentation/photo_gallery_screen.dart';
import 'package:mobile_app/features/posts/data/feed_api.dart';
import 'memories_calendar_test.dart' show MemoryApi, DeferredMemoryApi, post;

class GalleryApi extends MemoryApi {
  @override
  Future<FeedPage> page({String? cursor}) async {
    calls.add(cursor);
    if (this.fail) throw Exception('offline');
    return cursor == null
        ? FeedPage([post('own', 'me', DateTime(2026, 10))], 'next')
        : FeedPage([
            post('friend', 'friend', DateTime(2026, 11)),
            FeedPost(
              id: 'video',
              ownerId: 'me',
              mediaKey: '/video',
              authorName: 'Me',
              caption: null,
              createdAt: DateTime(2026, 12),
              mine: true,
              seen: false,
              mediaType: 1,
            ),
          ], null);
  }
}

void main() {
  test('ignores superseded refresh and response after disposal', () async {
    final api = DeferredMemoryApi();
    final controller = GalleryController(api, 'me');
    final old = controller.refresh();
    final current = controller.refresh();
    api.requests[1].complete(
      FeedPage([post('latest', 'me', DateTime(2026))], null),
    );
    await current;
    api.requests[0].complete(const FeedPage([], null));
    await old;
    expect(controller.items.single.id, 'latest');
    final pending = controller.refresh();
    controller.dispose();
    api.requests[2].complete(const FeedPage([], null));
    await pending;
    expect(controller.items.single.id, 'latest');
  });

  test('sorts all pages chronologically including videos and filters ownership', () async {
    final api = GalleryApi();
    final controller = GalleryController(api, 'me');
    addTearDown(controller.dispose);
    await controller.refresh();
    expect(api.calls, [null, 'next']);
    expect(controller.items.map((p) => p.id), ['video', 'friend', 'own']);
    controller.filter = GalleryFilter.mine;
    expect(controller.items.map((p) => p.id), ['video', 'own']);
    controller.filter = GalleryFilter.friends;
    expect(controller.items.single.id, 'friend');
    api.fail = true;
    await controller.refresh();
    expect(controller.error, isNotNull);
    expect(controller.items.single.id, 'friend');
    expect(controller.loading, false);
  });

  testWidgets('grid has three columns, includes videos, filters and opens selected item', (
    tester,
  ) async {
    final controller = GalleryController(GalleryApi(), 'me');
    addTearDown(controller.dispose);
    await controller.refresh();
    await tester.pumpWidget(
      MaterialApp(
        home: PhotoGalleryScreen(
          controller: controller,
          imageBuilder: (post) => Text('photo-${post.id}'),
        ),
      ),
    );
    final grid = tester.widget<GridView>(find.byType(GridView));
    expect(
      (grid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount)
          .crossAxisCount,
      3,
    );
    expect(find.text('photo-video'), findsOneWidget);
    expect(find.text('photo-friend'), findsOneWidget);
    await tester.tap(find.byType(DropdownButton<GalleryFilter>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Của tôi').last);
    await tester.pumpAndSettle();
    expect(find.text('photo-friend'), findsNothing);
    expect(find.text('photo-video'), findsOneWidget);
    expect(find.text('photo-own'), findsOneWidget);
    await tester.tap(find.text('photo-own'));
    await tester.pumpAndSettle();
    expect(find.text('own'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('author picker filters gallery to a specific friend', (
    tester,
  ) async {
    String? selectedOwner;
    final api = _AuthorGalleryApi(() => selectedOwner);
    final controller = GalleryController(api, 'me');
    addTearDown(controller.dispose);
    await controller.refresh();
    await tester.pumpWidget(
      MaterialApp(
        home: PhotoGalleryScreen(
          controller: controller,
          initialAuthor: const AuthorChoice(null, 'Tất cả bạn bè'),
          onChooseAuthor: (_, _) async =>
              const AuthorChoice('friend-1', 'Minh An'),
          onAuthorSelected: (choice) async {
            selectedOwner = choice.id;
            await controller.refresh(clear: true);
          },
          imageBuilder: (post) => Text('photo-${post.id}'),
        ),
      ),
    );
    expect(find.text('Tất cả bạn bè'), findsOneWidget);
    expect(find.text('photo-own'), findsOneWidget);
    expect(find.text('photo-friend-1'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('gallery-author-picker')));
    await tester.pumpAndSettle();
    expect(find.text('Minh An'), findsOneWidget);
    expect(find.text('photo-own'), findsNothing);
    expect(find.text('photo-friend-1'), findsOneWidget);
  });
}

class _AuthorGalleryApi extends MemoryApi {
  _AuthorGalleryApi(this.owner);
  final String? Function() owner;
  @override
  Future<FeedPage> page({String? cursor}) async {
    final all = [
      post('own', 'me', DateTime(2026, 10)),
      post('friend-1', 'friend-1', DateTime(2026, 11)),
    ];
    final target = owner();
    return FeedPage(
      target == null ? all : all.where((p) => p.ownerId == target).toList(),
      null,
    );
  }
}
