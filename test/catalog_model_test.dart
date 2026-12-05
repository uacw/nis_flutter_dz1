import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:nis_flutter_dz1/catalog/catalog_model.dart';
import 'package:nis_flutter_dz1/data/cat_api.dart';
import 'package:nis_flutter_dz1/data/cat_repository.dart';

import 'cat_data_test.dart' show apiWith, jsonResponse;

List<Map<String, String>> breeds(int size) => [
  for (var i = 0; i < size; i++) {'id': '$i', 'name': 'Breed $i'},
];

void main() {
  test('retry keeps the current page and deduplicates by breed ID', () async {
    final requested = <String?>[];
    final model = CatalogModel(
      CatRepository(
        apiWith((request) async {
          requested.add(request.url.queryParameters['page']);
          if (requested.length == 1) return jsonResponse(breeds(20));
          if (requested.length == 2) return http.Response('', 503);
          return jsonResponse([
            ...breeds(1),
            {'id': 'new', 'name': 'New breed'},
          ]);
        }),
      ),
    );
    addTearDown(model.dispose);
    await model.load();
    await model.loadNext();
    expect(model.failure, CatFailure.unavailable);
    expect(model.breeds, hasLength(20));
    await model.loadNext();
    expect(model.breeds, hasLength(21));
    expect(model.hasMore, isFalse);
    expect(requested, ['0', '1', '1']);
  });

  test(
    'a reference photo is fetched once and a failed photo has a fallback',
    () async {
      final hits = <String>[];
      final model = CatalogModel(
        CatRepository(
          apiWith((request) async {
            hits.add(request.url.path);
            return switch (request.url.path) {
              '/v1/breeds' => jsonResponse([
                {'id': 'a', 'name': 'A', 'reference_image_id': 'real'},
                {'id': 'b', 'name': 'B', 'reference_image_id': 'missing'},
              ]),
              '/v1/images/real' => jsonResponse({
                'url': 'https://cdn.example/cat.jpg',
              }),
              _ => http.Response('', 404),
            };
          }),
        ),
      );
      addTearDown(model.dispose);
      await model.load();
      expect(hits, ['/v1/breeds']);
      final a = model.breeds.first;
      expect(await model.image(a), Uri.parse('https://cdn.example/cat.jpg'));
      expect(await model.image(a), Uri.parse('https://cdn.example/cat.jpg'));
      expect(await model.image(model.breeds.last), isNull);
      expect(hits, ['/v1/breeds', '/v1/images/real', '/v1/images/missing']);
    },
  );

  test('a late response cannot overwrite the new sort order', () async {
    final oldRequest = Completer<http.Response>();
    final model = CatalogModel(
      CatRepository(
        apiWith((request) async {
          if (request.url.queryParameters['order'] == 'ASC') {
            return oldRequest.future;
          }
          expect(request.url.queryParameters['page'], '0');
          return jsonResponse([
            {'id': 'z', 'name': 'Last breed'},
          ]);
        }),
      ),
    );
    addTearDown(model.dispose);
    final pending = model.load();
    await model.sort(BreedOrder.descending);
    oldRequest.complete(jsonResponse(breeds(20)));
    await pending;
    expect(model.breeds.single.id, 'z');
    expect(model.order, BreedOrder.descending);
    expect(model.loading, isFalse);
  });

  test(
    'sort stays transactional, can be cancelled and ignores late pages',
    () async {
      final oldPage = Completer<http.Response>();
      final cancelled = Completer<http.Response>();
      final requested = <String>[];
      var descendingRequests = 0;
      final model = CatalogModel(
        CatRepository(
          apiWith((request) async {
            final order = request.url.queryParameters['order']!;
            final page = request.url.queryParameters['page']!;
            requested.add('$order:$page');
            if (order == 'ASC' && page == '0') return jsonResponse(breeds(20));
            if (order == 'ASC') return oldPage.future;
            descendingRequests++;
            if (descendingRequests == 1) return cancelled.future;
            if (descendingRequests == 2) return http.Response('', 503);
            return jsonResponse([
              {'id': 'z', 'name': 'Z'},
            ]);
          }),
        ),
      );
      addTearDown(model.dispose);
      await model.load();
      final page = model.loadNext();
      final firstSort = model.sort(BreedOrder.descending);
      await model.sort(BreedOrder.descending);
      await Future<void>.delayed(Duration.zero);
      expect(requested, ['ASC:0', 'ASC:1', 'DESC:0']);
      expect(model.breeds, hasLength(20));
      expect(model.order, BreedOrder.ascending);
      expect(model.pendingOrder, BreedOrder.descending);
      await model.sort(BreedOrder.ascending);
      expect(model.pendingOrder, isNull);
      cancelled.complete(
        jsonResponse([
          {'id': 'old', 'name': 'Old'},
        ]),
      );
      await firstSort;
      expect(model.breeds.first.id, '0');
      await model.sort(BreedOrder.descending);
      expect(model.sortFailure, CatFailure.unavailable);
      expect(model.pendingOrder, BreedOrder.descending);
      expect(model.breeds, hasLength(20));
      await model.sort(BreedOrder.descending);
      expect(model.order, BreedOrder.descending);
      expect(model.breeds.single.id, 'z');
      expect(model.sortRevision, 1);
      oldPage.complete(
        jsonResponse([
          {'id': 'late', 'name': 'Late'},
        ]),
      );
      await page;
      expect(model.breeds.single.id, 'z');
      expect(model.loading, isFalse);
    },
  );
}
