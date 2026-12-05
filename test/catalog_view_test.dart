import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:nis_flutter_dz1/catalog/catalog_model.dart';
import 'package:nis_flutter_dz1/catalog/catalog_view.dart';
import 'package:nis_flutter_dz1/data/cat_repository.dart';

import 'cat_data_test.dart' show apiWith, jsonResponse;

void main() {
  testWidgets('sort failure retains scroll; successful retry resets it', (
    tester,
  ) async {
    final firstSort = Completer<http.Response>();
    final retry = Completer<http.Response>();
    var sorts = 0;
    final model = CatalogModel(
      CatRepository(
        apiWith((request) async {
          final q = request.url.queryParameters;
          if (q['order'] == 'DESC') {
            return ++sorts == 1 ? firstSort.future : retry.future;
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
    final scroll = tester.widget<CustomScrollView>(
      find.byType(CustomScrollView),
    );
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -420));
    await tester.pumpAndSettle();
    final position = scroll.controller!.offset;
    expect(position, greaterThan(0));
    await tester.tap(find.text('Z–A'));
    await tester.pump();
    expect(find.text('Загружаем Z–A…'), findsOneWidget);
    expect(scroll.controller!.offset, position);
    expect(model.breeds.first.name, 'Breed 0');
    firstSort.complete(http.Response('', 503));
    await tester.pumpAndSettle();
    expect(scroll.controller!.offset, position);
    await tester.tap(find.text('Повторить').first);
    await tester.pump();
    retry.complete(
      jsonResponse([
        {'id': 'z', 'name': 'Z'},
      ]),
    );
    await tester.pumpAndSettle();
    expect(scroll.controller!.offset, 0);
    expect(find.text('Z'), findsOneWidget);
  });
}
