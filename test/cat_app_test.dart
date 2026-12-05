import 'dart:async';
import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nis_flutter_dz1/data/cat.dart';
import 'package:nis_flutter_dz1/data/cat_api.dart';
import 'package:nis_flutter_dz1/main.dart';
import 'package:nis_flutter_dz1/ui/breed_details.dart';

import 'cat_data_test.dart' show catJson, jsonResponse;

Finder element(String id) => find.byKey(ValueKey(id));

final pixel = MemoryImage(
  base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGPYmBkKAAM+AXD0HlzyAAAAAElFTkSuQmCC',
  ),
);

Widget app({
  Future<http.Response> Function(http.Request)? response,
  Future<void> Function(Uri)? preparePhoto,
  String key = 'test',
}) => MainApp(
  api: CatApi(MockClient(response ?? defaultResponse), key: key),
  preparePhoto: preparePhoto ?? (_) async {},
  imageFor: (_) => pixel,
);

Future<http.Response> defaultResponse(http.Request request) async {
  if (request.url.path.endsWith('/breeds')) {
    return jsonResponse([
      {
        'id': 'catalog',
        'name': 'Порода из каталога',
        'description': 'Описание породы',
        'origin': 'Россия',
        'life_span': '12–15',
        'temperament': 'Спокойный',
        'affection_level': 5,
      },
    ]);
  }
  return jsonResponse([
    for (var i = 1; i <= 8; i++) catJson('$i', name: 'Порода $i'),
  ]);
}

Future<void> swipe(WidgetTester tester, double delta) async {
  await tester.drag(element('cat_card'), Offset(delta, 0));
  await tester.pumpAndSettle();
}

Future<void> warmPixel(WidgetTester tester) async {
  await tester.runAsync(
    () => precacheImage(pixel, tester.element(find.byType(Scaffold).first)),
  );
}

void main() {
  testWidgets('starts without a key and shows the accessible retry', (
    tester,
  ) async {
    await tester.pumpWidget(app(key: '', response: (_) async => fail('HTTP')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Проверьте ключ'), findsOneWidget);
    expect(element('retry_button'), findsOneWidget);
    expect(find.bySemanticsIdentifier('retry_button'), findsOneWidget);
    expect(find.text('Лайки: 0'), findsOneWidget);
  });

  testWidgets('short drag, both gestures, buttons, and overlapping input', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await warmPixel(tester);
    await tester.pumpAndSettle();
    expect(find.text('Порода 1'), findsOneWidget);
    for (final id in [
      'cat_card',
      'cat_breed_name',
      'like_button',
      'dislike_button',
      'like_counter',
      'breeds_tab',
    ]) {
      expect(find.bySemanticsIdentifier(id), findsOneWidget, reason: id);
    }
    await swipe(tester, 25);
    expect(find.text('Порода 1'), findsOneWidget);
    expect(find.text('Лайки: 0'), findsOneWidget);

    await tester.drag(element('cat_card'), const Offset(180, 0));
    await tester.tap(element('like_button'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('Порода 2'), findsOneWidget);
    expect(find.text('Лайки: 1'), findsOneWidget);

    await swipe(tester, -180);
    expect(find.text('Порода 3'), findsOneWidget);
    expect(find.text('Лайки: 1'), findsOneWidget);
    await tester.tap(element('dislike_button'));
    await tester.pumpAndSettle();
    expect(find.text('Порода 4'), findsOneWidget);
    expect(find.text('Лайки: 1'), findsOneWidget);
    await tester.tap(element('like_button'));
    await tester.tap(element('like_button'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.text('Порода 5'), findsOneWidget);
    expect(find.text('Лайки: 2'), findsOneWidget);

    final drag = await tester.startGesture(
      tester.getCenter(element('cat_card')),
    );
    await drag.moveBy(const Offset(38, 0));
    await tester.tap(element('like_button'));
    await drag.up();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('Порода 6'), findsNothing);
    await tester.pumpAndSettle();
    expect(find.text('Порода 6'), findsOneWidget);
    expect(find.text('Лайки: 3'), findsOneWidget);
  });

  testWidgets('details, Back, catalog and theme preserve the session', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(app());
    await tester.runAsync(
      () => precacheImage(pixel, tester.element(find.byType(Scaffold).first)),
    );
    await tester.pumpAndSettle();
    await tester.tap(element('like_button'));
    await tester.pumpAndSettle();
    await tester.tap(element('cat_card'));
    await tester.pumpAndSettle();
    expect(find.text('Порода 2'), findsOneWidget);
    expect(
      find.byWidgetPredicate((w) => w is Image && w.image == pixel),
      findsOneWidget,
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Породы'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Порода из каталога'));
    await tester.pumpAndSettle();
    expect(find.text('Описание породы'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('5 из 5'),
      100,
      scrollable: find
          .descendant(
            of: find.byType(BreedDetails),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('5 из 5'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Порода из каталога'), findsOneWidget);
    await tester.tap(find.text('Коты'));
    await tester.pumpAndSettle();
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    await tester.pumpAndSettle();
    expect(
      Theme.of(tester.element(element('cat_card'))).brightness,
      Brightness.dark,
    );
    expect(find.text('Порода 2'), findsOneWidget);
    expect(find.text('Лайки: 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('details preserve wide, square and tall photo proportions', (
    tester,
  ) async {
    for (final (width, height) in [(800, 450), (520, 520), (420, 900)]) {
      final provider = await tester.runAsync(() async {
        final recorder = ui.PictureRecorder();
        Canvas(recorder).drawColor(const Color(0xffa45034), BlendMode.src);
        final picture = recorder.endRecording();
        final image = await picture.toImage(width, height);
        final data = await image.toByteData(format: ui.ImageByteFormat.png);
        image.dispose();
        picture.dispose();
        return MemoryImage(data!.buffer.asUint8List());
      });

      await tester.pumpWidget(
        MaterialApp(
          home: BreedDetails(
            breed: const Breed(id: 'cat', name: 'Breed'),
            photo: provider!,
          ),
        ),
      );
      await tester.runAsync(
        () =>
            precacheImage(provider, tester.element(find.byType(BreedDetails))),
      );
      await tester.pumpAndSettle();
      final shown = tester.getSize(find.byType(Image));
      expect(shown.aspectRatio, closeTo(width / height, .01));
      expect(shown.height, lessThanOrEqualTo(330));
    }
  });

  testWidgets('photo failure uses retry without repeating a like', (
    tester,
  ) async {
    final secondPhoto = Completer<void>();
    var attempts = 0;
    await tester.pumpWidget(
      app(
        preparePhoto: (uri) => uri.path == '/2.png' && attempts++ == 0
            ? secondPhoto.future
            : Future.value(),
      ),
    );
    await warmPixel(tester);
    await tester.pumpAndSettle();
    await tester.tap(element('like_button'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 280));
    expect(find.text('Порода 2'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    secondPhoto.completeError(CatFailure.photo);
    await tester.pumpAndSettle();
    expect(find.text('Фото не загрузилось'), findsOneWidget);
    expect(find.byTooltip('Повторить загрузку фото'), findsOneWidget);
    expect(find.text('Лайки: 1'), findsOneWidget);
    await tester.tap(element('photo_retry'));
    await tester.pump();
    await warmPixel(tester);
    await tester.pumpAndSettle();
    expect(find.text('Порода 2'), findsOneWidget);
    expect(attempts, 2);
    expect(find.text('Лайки: 1'), findsOneWidget);
  });

  testWidgets('an offline refill drains the queue until an explicit retry', (
    tester,
  ) async {
    var requests = 0;
    var online = false;
    await tester.pumpWidget(
      app(
        response: (_) async {
          requests++;
          if (requests == 1) {
            return jsonResponse([
              catJson('a', name: 'Первая'),
              catJson('b', name: 'Вторая'),
            ]);
          }
          if (!online) throw http.ClientException('offline');
          return jsonResponse([catJson('c', name: 'После повтора')]);
        },
      ),
    );
    await warmPixel(tester);
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pumpAndSettle();
    expect(requests, 3);
    await tester.tap(element('like_button'));
    await tester.pumpAndSettle();
    expect(find.text('Вторая'), findsOneWidget);
    expect(requests, 3);
    await tester.tap(element('dislike_button'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Проверьте подключение'), findsOneWidget);
    expect(find.text('Лайки: 1'), findsOneWidget);
    expect(requests, 3);

    online = true;
    await tester.tap(element('retry_button'));
    await tester.pumpAndSettle();
    expect(find.text('После повтора'), findsOneWidget);
    expect(find.text('Лайки: 1'), findsOneWidget);
  });

  testWidgets('late preparation after the app is disposed is ignored', (
    tester,
  ) async {
    final photo = Completer<void>();
    await tester.pumpWidget(app(preparePhoto: (_) => photo.future));
    await tester.pump();
    expect(find.text('Порода 1'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    photo.complete();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('a late failed photo cannot change the next card', (
    tester,
  ) async {
    final first = Completer<void>();
    await tester.pumpWidget(
      app(
        preparePhoto: (uri) =>
            uri.path == '/1.png' ? first.future : Future.value(),
      ),
    );
    await warmPixel(tester);
    await tester.pump();
    expect(find.text('Порода 1'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(element('like_button'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 280));
    await tester.pump();
    expect(find.text('Порода 2'), findsOneWidget);
    first.completeError(CatFailure.photo);
    await tester.pumpAndSettle();
    expect(find.text('Порода 2'), findsOneWidget);
    expect(find.text('Лайки: 1'), findsOneWidget);
    expect(find.text('Фото не загрузилось'), findsNothing);
  });
}
