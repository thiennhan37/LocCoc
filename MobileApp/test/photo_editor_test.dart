import 'package:mobile_app/core/theme/app_theme.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_app/features/auth/data/auth_api.dart';
import 'package:mobile_app/features/posts/application/chibi_painter.dart';
import 'package:mobile_app/features/posts/application/face_finder.dart';
import 'package:mobile_app/features/posts/application/photo_renderer.dart';
import 'package:mobile_app/features/posts/application/sticker_shapes.dart';
import 'package:mobile_app/features/posts/data/post_api.dart';
import 'package:mobile_app/features/posts/presentation/photo_editor_screen.dart';

final sample = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAACAAAAAgCAYAAABzenr0AAAAAXNSR0IArs4c6QAAAARnQU1BAACxjwv8YQUAAAAJcEhZcwAADsMAAA7DAcdvqGQAAAAxSURBVFhH7c4hAQAACMAwItKI6OAJAGbi5mrRlf1Z7HEdAAAAAAAAAAAAAAAAAADAAPlINKZoOLjRAAAAAElFTkSuQmCC',
);

class FakePostApi extends PostApi {
  final owners = <String>[];
  final ids = <String>[];
  final captions = <String>[];
  final images = <Uint8List>[];
  @override
  Future<Map<String, dynamic>> publishPhoto({
    required String ownerId,
    required String requestId,
    required Uint8List png,
    String caption = '',
  }) async {
    owners.add(ownerId);
    ids.add(requestId);
    captions.add(caption);
    images.add(png);
    if (ids.length == 1) throw const ApiException('Mất mạng thử nghiệm');
    return {'id': requestId, 'mediaKey': '/posts/media/$requestId'};
  }
}

Future<void> loaded(WidgetTester tester) async {
  for (
    var i = 0;
    i < 50 && find.byKey(const ValueKey('edited-photo')).evaluate().isEmpty;
    i++
  ) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  expect(find.byKey(const ValueKey('edited-photo')), findsOneWidget);
}

Future<void> openEditor(WidgetTester tester, {FaceFinder? findFaces}) async {
  tester.view.physicalSize = const Size(390, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      home: PhotoEditorScreen(
        photo: sample,
        findFaces: findFaces ?? (_) async => const [],
      ),
    ),
  );
  await loaded(tester);
  await tester.pumpAndSettle();
}

List<PhotoSticker> stickersOf(WidgetTester tester) =>
    (tester
                .widget<CustomPaint>(find.byKey(const ValueKey('edited-photo')))
                .painter!
            as PhotoPainter)
        .stickers;

/// Chọn kiểu chibi rồi chờ phần đọc ảnh và nhận diện chạy xong.
Future<void> chooseChibi(WidgetTester tester, String style) async {
  final option = find.byKey(ValueKey('chibi-$style'));
  await tester.ensureVisible(option);
  await tester.pumpAndSettle();
  await tester.tap(option);
  await tester.pump();
  for (
    var i = 0;
    i < 100 && find.text('Đang tìm khuôn mặt…').evaluate().isNotEmpty;
    i++
  ) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
}

void main() {
  testWidgets('sticker can be added, dragged and deleted', (tester) async {
    await openEditor(tester);
    await tester.tap(find.byKey(const ValueKey('tool-sticker')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('sticker-heart')));
    await tester.pumpAndSettle();
    final before = stickersOf(tester).single;

    final photo = tester.getRect(find.byKey(const ValueKey('edited-photo')));
    final unit = photo.width / 1080;
    await tester.dragFrom(
      photo.topLeft + before.center * unit,
      const Offset(0, 60),
    );
    await tester.pumpAndSettle();
    final after = stickersOf(tester).single;
    expect(after.center.dx, closeTo(before.center.dx, 1));
    expect(after.center.dy, closeTo(before.center.dy + 60 / unit, 1));
    // Trang không được cuộn theo khi đang kéo sticker.
    expect(tester.getRect(find.byKey(const ValueKey('edited-photo'))), photo);

    await tester.tap(find.byTooltip('Xóa sticker'));
    await tester.pumpAndSettle();
    expect(stickersOf(tester), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('every tool fits on one page without moving the buttons', (
    tester,
  ) async {
    await openEditor(tester);
    final send = find.byKey(const ValueKey('send-photo'));
    final photo = find.byKey(const ValueKey('edited-photo'));
    for (final size in const [Size(390, 900), Size(411, 820), Size(360, 592)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      final sendRect = tester.getRect(send);
      final photoRect = tester.getRect(photo);
      expect(photoRect.width, closeTo(photoRect.height, .01));
      for (final tool in ['chibi', 'sticker', 'filter']) {
        await tester.tap(find.byKey(ValueKey('tool-$tool')));
        await tester.pumpAndSettle();
        expect(tester.getRect(send), sendRect, reason: '$size $tool');
        expect(tester.getRect(photo), photoRect, reason: '$size $tool');
      }
      final label = tester.getRect(find.text('Gửi khoảnh khắc'));
      expect(label.bottom, lessThanOrEqualTo(size.height));
      await tester.drag(photo, const Offset(0, -80));
      await tester.pumpAndSettle();
      expect(tester.getRect(send), sendRect, reason: '$size scrolled');
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('sticker groups can be browsed and text labels added', (
    tester,
  ) async {
    await openEditor(tester);
    await tester.tap(find.byKey(const ValueKey('tool-sticker')));
    await tester.pumpAndSettle();
    for (final (tab, sticker) in [
      ('Phụ kiện', 'crown'),
      ('Chữ', 'Xinh xỉu'),
      ('Mặt cười', '😀'),
      ('Đi chơi', '⚽'),
    ]) {
      final button = find.byKey(ValueKey('sticker-tab-$tab'));
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      final tile = find.byKey(ValueKey('sticker-$sticker'));
      await tester.ensureVisible(tile);
      await tester.pumpAndSettle();
      await tester.tap(tile);
      await tester.pumpAndSettle();
    }
    final arts = stickersOf(tester).map((sticker) => sticker.art).toList();
    expect(arts, hasLength(4));
    expect((arts[0] as ShapeArt).shape, StickerShape.crown);
    expect((arts[1] as TextArt).text, 'Xinh xỉu');
    expect((arts[3] as EmojiArt).emoji, '⚽');
    expect(tester.takeException(), isNull);
  });

  testWidgets('chibi covers each detected face and keeps its place', (
    tester,
  ) async {
    await openEditor(
      tester,
      findFaces: (_) async => const [
        FaceSpot(center: Offset(300, 400), width: 200, leftEyeOpen: false),
        FaceSpot(center: Offset(800, 420), width: 150, angle: .2, smile: .9),
      ],
    );
    await tester.tap(find.byKey(const ValueKey('tool-chibi')));
    await tester.pumpAndSettle();
    await chooseChibi(tester, 'long');
    final heads = stickersOf(tester);
    expect(heads, hasLength(2));
    expect(heads.first.size, closeTo(460, .01));
    expect(heads.first.center, const Offset(300, 380));
    expect((heads.first.art as ChibiArt).look.leftEyeOpen, isFalse);
    expect(heads.last.angle, .2);
    expect(find.byKey(const ValueKey('photo-notice')), findsNothing);

    await chooseChibi(tester, 'cat');
    final restyled = stickersOf(tester);
    expect(restyled.first.center, heads.first.center);
    expect((restyled.first.art as ChibiArt).look.style, ChibiStyle.cat);

    await chooseChibi(tester, 'none');
    expect(stickersOf(tester), isEmpty);
    expect(tester.takeException(), isNull);
  });

  testWidgets('chibi can be placed by hand when no face is found', (
    tester,
  ) async {
    await openEditor(tester, findFaces: (_) => throw UnsupportedError('test'));
    await tester.tap(find.byKey(const ValueKey('tool-chibi')));
    await tester.pumpAndSettle();
    await chooseChibi(tester, 'short');
    expect(stickersOf(tester), hasLength(1));
    expect(find.byKey(const ValueKey('photo-notice')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('caption text stays readable with the app light input theme', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: PhotoEditorScreen(photo: sample),
      ),
    );
    await loaded(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Thêm chữ'));
    await tester.pumpAndSettle();
    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('photo-caption')),
    );
    final decoration = field.decoration!.applyDefaults(
      Theme.of(
        tester.element(find.byKey(const ValueKey('photo-caption'))),
      ).inputDecorationTheme,
    );
    final background = decoration.fillColor!;
    final foreground = field.style!.color!;
    final contrast =
        (foreground.computeLuminance() + 0.05) /
        (background.computeLuminance() + 0.05);
    expect(contrast, greaterThanOrEqualTo(4.5));
    await tester.enterText(
      find.byKey(const ValueKey('photo-caption')),
      'Lời nhắn dễ đọc',
    );
    expect(field.controller!.text, 'Lời nhắn dễ đọc');
    await tester.tap(find.text('Xong'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'edited photo is retained on failure and retry reuses the same request',
    (tester) async {
      final api = FakePostApi();
      AuthApi.userId = '11111111-1111-4111-8111-111111111111';
      addTearDown(AuthApi.clearSession);
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      PublishedPhoto? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await Navigator.push<PublishedPhoto>(
                  context,
                  MaterialPageRoute(
                    builder: (_) => PhotoEditorScreen(
                      photo: sample,
                      api: api,
                      ownerId: '22222222-2222-4222-8222-222222222222',
                    ),
                  ),
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open'));
      await tester.pump();
      await loaded(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Đen trắng'));
      await tester.pump();
      await tester.tap(find.byTooltip('Thêm chữ'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('photo-caption')),
        'Xin chào',
      );
      await tester.tap(find.text('Xong'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('send-photo')));
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('send-photo')));
        for (var i = 0; i < 100 && api.ids.isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      await tester.pumpAndSettle();
      expect(find.text('Mất mạng thử nghiệm'), findsOneWidget);
      expect(result, isNull);
      await tester.ensureVisible(find.text('Đen trắng'));
      await tester.tap(find.text('Đen trắng'));
      await tester.tap(find.byTooltip('Thêm chữ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Xong'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const ValueKey('send-photo')));
      await tester.tap(find.byKey(const ValueKey('send-photo')));
      await tester.pumpAndSettle();
      expect(api.ids.length, 2);
      expect(api.owners, everyElement('22222222-2222-4222-8222-222222222222'));
      expect(api.ids[0], api.ids[1]);
      expect(api.images[0], api.images[1]);
      expect(api.captions, ['Xin chào', 'Xin chào']);
      expect(result?.postId, api.ids.last);
      expect(tester.takeException(), isNull);
    },
  );
  testWidgets('filter groups and strength update the preview', (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(home: PhotoEditorScreen(photo: sample)),
    );
    await loaded(tester);
    await tester.pumpAndSettle();
    PhotoPainter preview() =>
        tester
                .widget<CustomPaint>(find.byKey(const ValueKey('edited-photo')))
                .painter!
            as PhotoPainter;
    final slider = find.byKey(const ValueKey('filter-strength'));
    expect(slider, findsNothing);

    await tester.tap(find.text('Film'));
    await tester.pumpAndSettle();
    expect(find.text('Gốc'), findsOneWidget);
    expect(find.text('Đen trắng'), findsNothing);
    await tester.tap(find.text('Vintage'));
    await tester.pumpAndSettle();
    expect(preview().filter, PhotoFilter.vintage);
    expect(preview().strength, 1);

    tester.widget<Slider>(slider).onChanged!(.4);
    await tester.pump();
    expect(preview().strength, .4);
    expect(find.text('40%'), findsOneWidget);

    // Đổi filter thì độ đậm trở về mặc định; chọn "Gốc" thì ẩn thanh trượt.
    await tester.tap(find.text('Film nắng'));
    await tester.pumpAndSettle();
    expect(preview().strength, 1);
    await tester.tap(find.text('Gốc'));
    await tester.pumpAndSettle();
    expect(slider, findsNothing);
    expect(tester.takeException(), isNull);
  });
  testWidgets('compact editor prevents unauthenticated publishing', (
    tester,
  ) async {
    AuthApi.clearSession();
    final api = FakePostApi();
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: PhotoEditorScreen(photo: sample, api: api),
      ),
    );
    await loaded(tester);
    await tester.ensureVisible(find.byKey(const ValueKey('send-photo')));
    await tester.tap(find.byKey(const ValueKey('send-photo')));
    await tester.pump();
    expect(api.ids, isEmpty);
    expect(find.text('Hãy đăng nhập để gửi ảnh.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('editor visual preview', (tester) async {
    final fontPath = Platform.environment['LOCCOC_QA_FONT'];
    if (fontPath == null) return;
    await tester.runAsync(() async {
      final loader = FontLoader('Roboto')
        ..addFont(
          File(
            fontPath,
          ).readAsBytes().then((bytes) => ByteData.sublistView(bytes)),
        );
      await loader.load();
      final icons = FontLoader('MaterialIcons')
        ..addFont(
          File(
            'D:/Flutter/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf',
          ).readAsBytes().then((bytes) => ByteData.sublistView(bytes)),
        );
      await icons.load();
    });
    Uint8List? photo;
    await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawRect(
        const Rect.fromLTWH(0, 0, 1080, 1080),
        Paint()
          ..shader = ui.Gradient.linear(
            const Offset(0, 0),
            const Offset(1080, 1080),
            [const Color(0xFF78BDC2), const Color(0xFFF8DFB1)],
          ),
      );
      canvas.drawCircle(
        const Offset(760, 260),
        100,
        Paint()..color = const Color(0xFFFFE6AE),
      );
      final hills = Path()
        ..moveTo(0, 740)
        ..quadraticBezierTo(320, 340, 620, 760)
        ..quadraticBezierTo(900, 490, 1080, 660)
        ..lineTo(1080, 1080)
        ..lineTo(0, 1080)
        ..close();
      canvas.drawPath(hills, Paint()..color = const Color(0xFF568A73));
      final picture = recorder.endRecording();
      final image = await picture.toImage(1080, 1080);
      photo = (await image.toByteData(
        format: ui.ImageByteFormat.png,
      ))!.buffer.asUint8List();
      image.dispose();
      picture.dispose();
    });
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final key = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: key,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          home: PhotoEditorScreen(photo: photo!),
        ),
      ),
    );
    await loaded(tester);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Thêm chữ'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('photo-caption')),
      'Một ngày thật dịu dàng',
    );
    await tester.tap(find.text('Xong'));
    await tester.pumpAndSettle();
    await tester.runAsync(() async {
      final image =
          await (key.currentContext!.findRenderObject()
                  as RenderRepaintBoundary)
              .toImage(pixelRatio: 2);
      final bytes = (await image.toByteData(
        format: ui.ImageByteFormat.png,
      ))!.buffer.asUint8List();
      await File('build/photo-editor-preview.png').writeAsBytes(bytes);
      image.dispose();
    });
    expect(tester.takeException(), isNull);
  });
}
