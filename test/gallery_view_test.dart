import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:nis_flutter_dz1/data/cat.dart';
import 'package:nis_flutter_dz1/data/cat_repository.dart';
import 'package:nis_flutter_dz1/data/photo_cache.dart';
import 'package:nis_flutter_dz1/gallery/breed_gallery.dart';
import 'package:nis_flutter_dz1/ui/breed_details.dart';
import 'package:nis_flutter_dz1/ui/cat_photo.dart';

import 'cat_app_test.dart' show pixel;
import 'cat_data_test.dart' show apiWith;

http.Response images(int count, {int start = 0, int? total}) => http.Response(
  jsonEncode([
    for (var i = start; i < start + count; i++)
      {'id': '$i', 'url': 'https://images.example/$i.jpg'},
  ]),
  200,
  headers: {if (total != null) 'pagination-count': '$total'},
);

Future<void> warm(WidgetTester tester) async => tester.runAsync(
  () => precacheImage(pixel, tester.element(find.byType(Scaffold).first)),
);

class RetryImage extends ImageProvider<RetryImage> {
  RetryImage(this.image);

  final ui.Image image;
  bool failing = false;
  int loads = 0;

  @override
  Future<RetryImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(RetryImage key, ImageDecoderCallback decode) {
    loads++;
    return OneFrameImageStreamCompleter(
      failing
          ? Future.error(StateError('This photo is temporarily unavailable'))
          : SynchronousFuture(ImageInfo(image: image.clone())),
    );
  }
}

class PendingImage extends ImageProvider<PendingImage> {
  final _frame = Completer<ImageInfo>();

  @override
  Future<PendingImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    PendingImage key,
    ImageDecoderCallback decode,
  ) => OneFrameImageStreamCompleter(_frame.future);
}

void main() {
  test('production photo sizes wrap the original provider once', () {
    final uri = Uri.https('images.example', '/reference.jpg');
    for (final provider in [
      catImage(uri),
      thumbnailImage(uri, catImage),
      fullPhotoImage(uri, catImage),
    ]) {
      final resized = provider as ResizeImage;
      expect(resized.imageProvider, CachedPhotoImage(uri));
      expect(resized.policy, ResizeImagePolicy.fit);
    }
  });

  testWidgets('gallery keeps showing progress while the thumbnail is pending', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CatPhoto(
            provider: PendingImage(),
            placeholder: PendingImage(),
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
    expect(find.bySemanticsLabel('Загружаем фото'), findsOneWidget);
  });

  testWidgets(
    'gallery keeps its area on early open and shows one photo without arrows',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 720);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final page = Completer<http.Response>();
      final repository = CatRepository(apiWith((_) => page.future));
      await tester.pumpWidget(
        MaterialApp(
          home: BreedDetails(
            breed: const Breed(
              id: 'b',
              name: 'Breed',
              description: 'Description',
            ),
            repository: repository,
            imageFor: (_) => pixel,
          ),
        ),
      );
      await warm(tester);
      await tester.pump();
      expect(find.text('Description'), findsOneWidget);
      final gallery = find.byKey(const ValueKey('breed_gallery'));
      final before = tester.getSize(gallery);
      final description = tester.getTopLeft(find.text('Description'));
      expect(find.byType(CircularProgressIndicator), findsWidgets);
      page.complete(images(1));
      await tester.pumpAndSettle();
      expect(tester.getSize(gallery), before);
      expect(tester.getTopLeft(find.text('Description')), description);
      expect(find.byKey(const ValueKey('gallery_previous')), findsNothing);
      expect(find.byKey(const ValueKey('gallery_next')), findsNothing);
    },
  );

  testWidgets('arrows, fullscreen swipe and pinch keep the selected index', (
    tester,
  ) async {
    final repository = CatRepository(apiWith((_) async => images(3)));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BreedGallery(
            breed: const Breed(id: 'b', name: 'Breed'),
            repository: repository,
            imageFor: (_) => pixel,
          ),
        ),
      ),
    );
    await warm(tester);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('gallery_previous')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('gallery_next')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('gallery_previous')), findsOneWidget);
    await tester.tapAt(
      tester.getCenter(find.byKey(const ValueKey('breed_gallery'))),
    );
    await tester.pumpAndSettle();
    final fullscreen = find.byKey(const ValueKey('fullscreen_gallery'));
    expect(fullscreen, findsOneWidget);
    await tester.drag(fullscreen, const Offset(-600, 0));
    await tester.pumpAndSettle();
    final fullPage = tester.widget<PageView>(
      find.descendant(of: fullscreen, matching: find.byType(PageView)),
    );
    expect(fullPage.controller!.page, 2);
    double scale() => tester
        .widgetList<Transform>(
          find.descendant(of: fullscreen, matching: find.byType(Transform)),
        )
        .map((widget) => widget.transform.getMaxScaleOnAxis())
        .fold(0.0, (a, b) => a > b ? a : b);
    final before = scale();
    final center = tester.getCenter(fullscreen);
    final a = await tester.startGesture(
      center - const Offset(45, 0),
      pointer: 1,
    );
    final b = await tester.startGesture(
      center + const Offset(45, 0),
      pointer: 2,
    );
    await a.moveBy(const Offset(-70, 0));
    await b.moveBy(const Offset(70, 0));
    await tester.pump();
    await a.up();
    await b.up();
    await tester.pumpAndSettle();
    expect(scale(), greaterThan(before));
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('gallery_previous')), findsOneWidget);
    expect(find.byKey(const ValueKey('gallery_next')), findsNothing);
    final page = tester.widget<PageView>(
      find.byKey(const ValueKey('gallery_pages')),
    );
    expect(page.controller!.page, 2);
  });

  testWidgets(
    'empty gallery waits for the reference and retries page failure',
    (tester) async {
      final reference = Completer<http.Response>();
      var pages = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BreedGallery(
              breed: const Breed(
                id: 'b',
                name: 'Breed',
                referenceImageId: 'ref',
              ),
              repository: CatRepository(
                apiWith((request) async {
                  if (request.url.path.endsWith('/images/ref')) {
                    return reference.future;
                  }
                  expect(request.url.queryParameters['page'], '0');
                  return ++pages == 1 ? http.Response('', 503) : images(0);
                }),
              ),
              imageFor: (_) => pixel,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final gallery = find.byKey(const ValueKey('breed_gallery'));
      final retry = find.byTooltip('Повторить загрузку списка фото');
      final empty = find.text('В каталоге нет фото');
      expect(tester.getCenter(retry).dx, tester.getCenter(gallery).dx);
      expect(empty, findsNothing);
      await tester.tap(retry);
      await tester.pump();
      expect(find.bySemanticsLabel('Загружаем список фото'), findsOneWidget);
      expect(empty, findsNothing);
      reference.complete(http.Response('', 404));
      await tester.pumpAndSettle();
      expect(empty, findsOneWidget);
      expect(retry, findsNothing);
      expect(find.byKey(const ValueKey('gallery_next')), findsNothing);
    },
  );

  testWidgets(
    'paging progress and retry yield the right slot to a ready neighbor',
    (tester) async {
      final first = Completer<http.Response>();
      final second = Completer<http.Response>();
      final retry = Completer<http.Response>();
      final calls = <String>[];
      final seedUrl = Uri.https('images.example', '/seed.jpg');
      final seedImage = PendingImage();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BreedGallery(
              breed: const Breed(id: 'b', name: 'Breed'),
              repository: CatRepository(
                apiWith((request) {
                  calls.add(request.url.queryParameters['page']!);
                  return [first, second, retry][calls.length - 1].future;
                }),
              ),
              initialPhoto: BreedPhoto(id: 'seed', url: seedUrl),
              imageFor: (uri) => uri == seedUrl ? seedImage : pixel,
            ),
          ),
        ),
      );
      await warm(tester);
      await tester.pump();
      final gallery = find.byKey(const ValueKey('breed_gallery'));
      final progress = find.bySemanticsLabel('Загружаем ещё фото');
      final frameProgress = find.bySemanticsLabel('Загружаем фото');
      final next = find.byTooltip('Следующее фото');
      final retryButton = find.byTooltip('Повторить загрузку списка фото');
      expect(progress, findsOneWidget);
      expect(frameProgress, findsOneWidget);
      expect(tester.getCenter(frameProgress), tester.getCenter(gallery));
      final rightSlot = tester.getCenter(progress);
      expect(rightSlot.dx, greaterThan(tester.getCenter(gallery).dx));
      expect(rightSlot.dy, tester.getCenter(gallery).dy);

      first.complete(images(3, total: 21));
      await tester.pump();
      expect(tester.getCenter(next), rightSlot);
      expect(progress, findsNothing);

      Future<void> advance() async {
        await tester.tap(next);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 225));
        await tester.pump();
      }

      await advance();
      expect(calls, ['0', '1']);
      expect(next.hitTestable(), findsOneWidget);
      expect(progress, findsNothing);
      await advance();
      await advance();
      expect(tester.getCenter(progress), rightSlot);
      second.complete(http.Response('', 503));
      await tester.pumpAndSettle();
      expect(tester.getCenter(retryButton), rightSlot);
      expect(find.byTooltip('Повторить загрузку фото'), findsNothing);
      await tester.tap(retryButton);
      await tester.pump();
      expect(calls, ['0', '1', '1']);
      expect(tester.getCenter(progress), rightSlot);
      retry.complete(images(1, start: 3, total: 21));
      await tester.pumpAndSettle();
      expect(tester.getCenter(next), rightSlot);
      await advance();
      expect(next, findsNothing);
      expect(progress, findsNothing);
      expect(retryButton, findsNothing);
    },
  );

  testWidgets(
    'preview crops four aspect ratios and fullscreen fits the frame',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(400, 720);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final sources = await tester.runAsync(() async {
        final images = <MemoryImage>[];
        for (final (width, height) in [
          (160, 90),
          (120, 90),
          (90, 90),
          (90, 160),
        ]) {
          final recorder = ui.PictureRecorder();
          Canvas(recorder).drawColor(const Color(0xffa45034), BlendMode.src);
          final picture = recorder.endRecording();
          final image = await picture.toImage(width, height);
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          image.dispose();
          picture.dispose();
          images.add(MemoryImage(data!.buffer.asUint8List()));
        }
        return images;
      });
      await tester.pumpWidget(
        MaterialApp(
          home: BreedDetails(
            breed: const Breed(
              id: 'b',
              name: 'Breed',
              description: 'Description',
            ),
            repository: CatRepository(apiWith((_) async => images(4))),
            imageFor: (uri) =>
                sources![int.parse(uri.pathSegments.single.split('.').first)],
          ),
        ),
      );
      await tester.runAsync(() async {
        for (final source in sources!) {
          await precacheImage(
            source,
            tester.element(find.byType(BreedDetails)),
          );
        }
      });
      await tester.pumpAndSettle();
      final gallery = find.byKey(const ValueKey('breed_gallery'));
      final description = find.text('Description');
      final descriptionPosition = tester.getTopLeft(description);
      final size = tester.getSize(gallery);
      expect(size.width, size.height);
      final next = find.byTooltip('Следующее фото');
      for (final (index, source) in sources!.indexed) {
        final visibleImage = find.byWidgetPredicate(
          (widget) => widget is Image && widget.image == source,
        );
        final image = tester.widget<Image>(visibleImage);
        expect(image.fit, BoxFit.cover);
        expect(image.alignment, Alignment.center);
        expect(tester.getSize(visibleImage), size);
        expect(tester.getTopLeft(description), descriptionPosition);
        if (index < sources.length - 1) {
          await tester.tap(next);
          await tester.pumpAndSettle();
        }
      }
      await tester.tapAt(tester.getCenter(gallery));
      await tester.pumpAndSettle();
      final current = find.byWidgetPredicate(
        (widget) => widget is Image && widget.image == sources.last,
      );
      expect(tester.widget<Image>(current).fit, BoxFit.contain);

      await tester.pageBack();
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(720, 360);
      await tester.pumpAndSettle();
      final rotated = tester.getRect(gallery);
      expect(rotated.width, rotated.height);
      expect(rotated.bottom, lessThanOrEqualTo(360));
      expect(find.byTooltip('Предыдущее фото').hitTestable(), findsOneWidget);
    },
  );

  testWidgets(
    'fullscreen retries the selected photo and loads only neighbors',
    (tester) async {
      final decoded = await tester.runAsync(() async {
        final codec = await ui.instantiateImageCodec(pixel.bytes);
        final frame = await codec.getNextFrame();
        codec.dispose();
        return frame.image;
      });
      addTearDown(decoded!.dispose);
      final requested = <Uri, RetryImage>{};
      final current = Uri.https('images.example', '/0.jpg');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: BreedGallery(
              breed: const Breed(id: 'b', name: 'Breed'),
              repository: CatRepository(apiWith((_) async => images(12))),
              imageFor: (uri) => requested.putIfAbsent(
                uri,
                () => RetryImage(decoded)..failing = uri == current,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(requested.keys.map((uri) => uri.path), ['/0.jpg', '/1.jpg']);
      expect(find.byTooltip('Повторить загрузку фото'), findsOneWidget);
      expect(find.byTooltip('Повторить загрузку списка фото'), findsNothing);
      final gallery = find.byKey(const ValueKey('breed_gallery'));
      await tester.tapAt(tester.getTopLeft(gallery) + const Offset(60, 35));
      await tester.pumpAndSettle();
      final fullscreen = find.byKey(const ValueKey('fullscreen_gallery'));
      final retry = find.descendant(
        of: fullscreen,
        matching: find.byTooltip('Повторить загрузку фото'),
      );
      expect(retry, findsOneWidget);
      final image = requested[current]!;
      final loadCount = image.loads;
      image.failing = false;
      await tester.tap(retry);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(image.loads, loadCount + 1);
      expect(retry, findsNothing);
      expect(fullscreen, findsOneWidget);
      expect(requested.keys.map((uri) => uri.path), ['/0.jpg', '/1.jpg']);
    },
  );
}
