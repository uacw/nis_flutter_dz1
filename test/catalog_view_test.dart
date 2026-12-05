import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:nis_flutter_dz1/catalog/catalog_model.dart';
import 'package:nis_flutter_dz1/catalog/catalog_view.dart';
import 'package:nis_flutter_dz1/data/cat_repository.dart';

import 'cat_data_test.dart' show apiWith, jsonResponse;

void main() {
  for (final (width, scale) in [(400.0, 1.0), (320.0, 1.5)]) {
    testWidgets('sort keeps the grid fixed at width $width and scale $scale', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 680);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final sorts = <Completer<http.Response>>[];
      final model = CatalogModel(
        CatRepository(
          apiWith((request) async {
            final q = request.url.queryParameters;
            if (q['order'] == 'DESC') {
              final response = Completer<http.Response>();
              sorts.add(response);
              return response.future;
            }
            final start = int.parse(q['page']!) * 20;
            return jsonResponse([
              for (var i = start; i < start + 20; i++)
                {'id': '$i', 'name': 'Breed $i'},
            ]);
          }),
        ),
      );
      addTearDown(model.dispose);
      await model.load();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: CatalogView(model: model)),
        ),
      );
      await tester.pumpAndSettle();
      final grid = find.byType(CustomScrollView);
      final scroll = tester.widget<CustomScrollView>(grid).controller!;
      final gridTop = tester.getTopLeft(grid).dy;
      await tester.drag(grid, const Offset(0, -420));
      await tester.pumpAndSettle();
      final position = scroll.offset;
      expect(position, greaterThan(0));
      final descending = find.widgetWithText(ChoiceChip, 'Z–A');
      final retry = find.byTooltip('Повторить сортировку Z–A');

      void expectPreservedGrid() {
        expect(tester.getTopLeft(grid).dy, gridTop);
        expect(scroll.offset, position);
        expect(model.breeds.first.name, 'Breed 0');
        expect(tester.takeException(), isNull);
      }

      Future<void> expectLoading() async {
        await tester.pump();
        final loading = find.bySemanticsLabel('Загружаем Z–A');
        expect(loading, findsOneWidget);
        expect(
          tester.getTopRight(loading).dx,
          lessThanOrEqualTo(tester.getTopLeft(find.text('A–Z')).dx),
        );
        expectPreservedGrid();
      }

      await tester.tap(descending);
      await expectLoading();
      await tester.pump(const Duration(seconds: 10));
      expect(find.text('Таймаут'), findsOneWidget);
      expect(retry.hitTestable(), findsOneWidget);
      expectPreservedGrid();
      sorts[0].complete(http.Response('', 503));

      await tester.tap(retry);
      await expectLoading();
      sorts[1].complete(http.Response('', 503));
      await tester.pumpAndSettle();
      expect(find.text('Сбой'), findsOneWidget);
      expectPreservedGrid();

      await tester.tap(retry);
      await expectLoading();
      await tester.tap(descending);
      await expectLoading();
      expect(sorts, hasLength(3));
      await tester.tap(find.widgetWithText(ChoiceChip, 'A–Z'));
      sorts[2].complete(
        jsonResponse([
          {'id': 'late', 'name': 'Late'},
        ]),
      );
      await tester.pumpAndSettle();
      expect(retry, findsNothing);
      expectPreservedGrid();

      await tester.tap(descending);
      await expectLoading();
      sorts[3].complete(
        jsonResponse([
          {'id': 'z', 'name': 'Z'},
        ]),
      );
      await tester.pumpAndSettle();
      expect(scroll.offset, 0);
      expect(tester.getTopLeft(grid).dy, gridTop);
      expect(find.text('Z'), findsOneWidget);
    });
  }
}
