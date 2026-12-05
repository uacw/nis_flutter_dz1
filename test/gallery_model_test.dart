import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:nis_flutter_dz1/data/cat.dart';
import 'package:nis_flutter_dz1/data/cat_api.dart';
import 'package:nis_flutter_dz1/data/cat_repository.dart';
import 'package:nis_flutter_dz1/gallery/gallery_model.dart';

import 'cat_data_test.dart' show apiWith;

http.Response page(List<Map<String, String>> photos, {int? count}) =>
    http.Response(
      jsonEncode(photos),
      200,
      headers: {if (count != null) 'pagination-count': '$count'},
    );

Map<String, String> photo(int id) => {
  'id': '$id',
  'url': 'https://images.example/$id.jpg',
};

Future<void> flush() => Future<void>.delayed(Duration.zero);

void main() {
  test('keeps the exact discovery seed when the breed page overlaps', () async {
    final response = Completer<http.Response>();
    final initial = BreedPhoto(
      id: '0',
      url: Uri.https('images.example', '/original.png'),
    );
    final model = GalleryModel(
      const Breed(id: 'breed', name: 'Breed'),
      CatRepository(
        apiWith((request) {
          expect(request.url.queryParameters['breed_ids'], 'breed');
          return response.future;
        }),
      ),
      initialPhoto: initial,
    );
    addTearDown(model.dispose);
    expect(model.photos.single, same(initial));
    response.complete(
      page([
        photo(0),
        {'id': 'other', 'url': initial.url.toString()},
        photo(1),
      ]),
    );
    await flush();
    expect(model.index, 0);
    expect(model.photos.first, same(initial));
    expect(model.photos.map((photo) => photo.id), ['0', '1']);
  });

  test(
    'lazy gallery pagination retries same page and deduplicates IDs and URLs',
    () async {
      final first = Completer<http.Response>();
      final second = Completer<http.Response>();
      final calls = <String>[];
      final model = GalleryModel(
        const Breed(id: 'beng', name: 'Bengal'),
        CatRepository(
          apiWith((request) async {
            final q = request.url.queryParameters;
            expect(q, {
              'breed_ids': 'beng',
              'limit': '20',
              'page': q['page'],
              'order': 'ASC',
              'has_breeds': '1',
            });
            calls.add(q['page']!);
            if (calls.length == 1) return first.future;
            if (calls.length == 2) return second.future;
            return page([photo(19), photo(20)], count: 22);
          }),
        ),
      );
      addTearDown(model.dispose);
      expect(model.loading, isTrue);
      await flush();
      expect(calls, ['0']);
      first.complete(page([for (var i = 0; i < 20; i++) photo(i)], count: 22));
      await flush();
      expect(model.photos, hasLength(20));
      expect(calls, ['0']);
      model.select(17);
      await flush();
      expect(calls, ['0', '1']);
      second.complete(http.Response('', 503));
      await flush();
      expect(model.failure, CatFailure.unavailable);
      expect(model.photos, hasLength(20));
      expect(model.index, 17);
      await model.loadNext();
      expect(calls, ['0', '1', '1']);
      expect(model.photos, hasLength(21));
      expect(model.hasMore, isFalse);
      model.select(20);
      expect(calls, hasLength(3));
    },
  );

  test('resolves reference separately and ends on an empty page', () async {
    final reference = Completer<http.Response>();
    final model = GalleryModel(
      const Breed(id: 'breed', name: 'Breed', referenceImageId: 'ref'),
      CatRepository(
        apiWith((request) async {
          if (request.url.path.endsWith('/images/ref')) return reference.future;
          return page([]);
        }),
      ),
    );
    addTearDown(model.dispose);
    await flush();
    expect(model.photos, isEmpty);
    expect(model.hasMore, isFalse);
    reference.complete(
      http.Response(
        jsonEncode({'url': 'https://images.example/reference.jpg'}),
        200,
      ),
    );
    await flush();
    expect(
      model.photos.single.url.toString(),
      'https://images.example/reference.jpg',
    );
  });
}
