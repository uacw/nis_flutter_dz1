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

http.Response images(int count) => http.Response(
  jsonEncode([
    for (var i = 0; i < count; i++)
      {'id': '$i', 'url': 'https://images.example/$i.jpg'},
  ]),
  200,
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

  testWidgets('empty gallery reports unavailable photos', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BreedGallery(
            breed: const Breed(id: 'b', name: 'Breed'),
            repository: CatRepository(apiWith((_) async => images(0))),
            imageFor: (_) => pixel,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Фото недоступны'), findsOneWidget);
    expect(find.byKey(const ValueKey('gallery_next')), findsNothing);
  });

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
