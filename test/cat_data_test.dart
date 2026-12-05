import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nis_flutter_dz1/data/cat.dart';
import 'package:nis_flutter_dz1/data/cat_api.dart';
import 'package:nis_flutter_dz1/data/cat_repository.dart';

Map<String, Object> catJson(String id, {String? name}) => {
  'id': id,
  'url': 'https://images.example/$id.png',
  if (name != null)
    'breeds': [
      {'id': 'breed-$id', 'name': name},
    ],
};

http.Response jsonResponse(Object payload) =>
    http.Response.bytes(utf8.encode(jsonEncode(payload)), 200);

CatApi apiWith(Future<http.Response> Function(http.Request) handler) => CatApi(
  MockClient(handler),
  baseUrl: 'https://mock.example/v1/',
  key: 'test',
);

void main() {
  test('only strips a complete shifted CSV tail after the description', () {
    const fixtures = {
      'Caracat': '16-22,41-56,14-20,36-51,20-30,9.1-13.6,15-25,6.8-11.3,15-20',
      'Kellas Cat': '14-18,36-46,12-16,30-41,8-15,3.6-6.8,6-12,2.7-5.4,Unknown',
    };
    for (final MapEntry(key: name, value: tail) in fixtures.entries) {
      final record = {
        'id': 'breed',
        'name': name,
        'description': 'The breed weighs 9.1 kg.,$tail',
        'origin': 'Europe',
        'life_span': '1',
        'temperament': 'Brush 1 or 2 times per week.',
        'affection_level': 4,
      };
      final breed = Breed.parse(record)!;
      expect(breed.description, 'The breed weighs 9.1 kg.');
      expect(breed.lifeSpan, isNull);
      expect(breed.temperament, isNull);
      expect(breed.origin, 'Europe');
      expect(breed.affection, 4);

      for (final description in [
        'The breed weighs 9.1 kg and was documented in 1984.',
        'The breed weighs 9.1 kg. 3-4,9-12',
        'Known numeric ranges for this breed are $tail',
      ]) {
        final ordinary = Breed.parse({...record, 'description': description})!;
        expect(ordinary.description, description);
        expect(ordinary.lifeSpan, (min: 1, max: null));
        expect(ordinary.temperament, record['temperament']);
      }
    }
  });

  test('preserves prefix and parses partial and valid cats', () async {
    final api = apiWith((request) async {
      expect(request.url.path, '/v1/images/search');
      expect(request.url.queryParameters, {
        'has_breeds': '1',
        'limit': '10',
        'order': 'RANDOM',
      });
      expect(request.headers['x-api-key'], 'test');
      expect(request.followRedirects, isFalse);
      return jsonResponse([
        catJson('a', name: 'A'),
        catJson('invalid'),
        {'id': 'invalid-url', 'url': 'http://example.com/foo'},
      ]);
    });
    final result = await api.cats();
    expect(result.single.id, 'a');
    expect(result.single.breed.name, 'A');
    expect(result.single.breed.description, isNull);
  });

  test(
    'forbids unsecured config and gives an actionable missing key error',
    () async {
      final client = MockClient((_) async => fail('Unexpected request'));
      await expectLater(
        CatApi(client, key: '').cats(),
        throwsA(CatFailure.access),
      );
      await expectLater(
        CatApi(client, key: 'test', baseUrl: 'http://mock.example/v1').cats(),
        throwsA(CatFailure.configuration),
      );
    },
  );

  test(
    'distinguishes empty, invalid, forbidden and unavailable responses',
    () async {
      for (final (body, status, failure) in [
        ('[]', 200, CatFailure.empty),
        ('[{"url":"https://example.com/foo"}]', 200, CatFailure.empty),
        ('{"not":"an array"}', 200, CatFailure.invalid),
        ('{', 200, CatFailure.invalid),
        ('', 403, CatFailure.access),
        ('', 503, CatFailure.unavailable),
        ('', 301, CatFailure.request),
      ]) {
        final api = apiWith((_) async => http.Response(body, status));
        await expectLater(api.cats(), throwsA(failure));
      }
    },
  );

  test('HTTP wait has a deadline', () async {
    final delayed = Completer<http.Response>();
    final api = CatApi(
      MockClient((_) => delayed.future),
      key: 'test',
      timeout: const Duration(milliseconds: 5),
    );
    await expectLater(api.cats(), throwsA(CatFailure.timeout));
    delayed.complete(jsonResponse([catJson('a', name: 'A')]));
  });

  test(
    'shares in-flight refill, filters duplicate IDs and drains offline',
    () async {
      final refill = Completer<http.Response>();
      var requests = 0;
      final repository = CatRepository(
        apiWith((_) async {
          requests++;
          if (requests == 1) {
            return jsonResponse([
              catJson('a', name: 'A'),
              catJson('b', name: 'B'),
            ]);
          }
          if (requests == 2) return refill.future;
          throw http.ClientException('offline');
        }),
        retryDelay: Duration.zero,
      );
      await repository.refill();
      expect(repository.takeCat()?.id, 'a');
      final pending = repository.refill(currentId: 'a', background: true);
      expect(repository.refill(currentId: 'a'), same(pending));
      expect(repository.takeCat()?.id, 'b');
      refill.complete(
        jsonResponse([
          catJson('a', name: 'A'),
          catJson('b', name: 'B'),
          catJson('c', name: 'C'),
        ]),
      );
      await pending;
      await expectLater(repository.refill(), throwsA(CatFailure.network));
      expect(repository.takeCat()?.id, 'c');
      expect(repository.takeCat(), isNull);
      await expectLater(repository.refill(), throwsA(CatFailure.network));
      expect(requests, 4);
    },
  );

  test('one background retry while there are still cards', () async {
    var requests = 0;
    final repository = CatRepository(
      apiWith((_) async {
        requests++;
        return requests == 2
            ? http.Response('', 503)
            : jsonResponse([catJson('$requests', name: 'Cat')]);
      }),
      retryDelay: Duration.zero,
    );
    await repository.refill();
    await repository.refill(background: true);
    expect(requests, 3);
    expect(repository.available, 2);
  });

  test(
    'catalog requests a server-sorted page and keeps optional fields',
    () async {
      final api = apiWith((request) async {
        expect(request.url.path, '/v1/breeds');
        expect(request.url.queryParameters, {
          'page': '1',
          'limit': '20',
          'order': 'DESC',
        });
        return jsonResponse([
          {
            'id': 'b',
            'name': 'Birman',
            'affection_level': 4,
            'image': {'url': 'https://cdn.example/b.jpg'},
          },
          {'id': 'a', 'name': 'Abyssinian', 'affection_level': null},
        ]);
      });
      final page = await api.breeds(1, BreedOrder.descending);
      expect(page.breeds.map((breed) => breed.name), ['Birman', 'Abyssinian']);
      expect(page.breeds.first.affection, 4);
      expect(page.breeds.first.image, Uri.parse('https://cdn.example/b.jpg'));
      expect(page.hasMore, isFalse);
    },
  );

  test(
    'images without breeds verifies authorization, valid key stays empty',
    () async {
      for (final status in [200, 403]) {
        final api = apiWith((request) async {
          if (request.url.path.endsWith('/breeds')) {
            expect(request.url.queryParameters['limit'], '1');
            return http.Response('[]', status);
          }
          return jsonResponse([catJson('without-breed')]);
        });
        await expectLater(
          api.cats(),
          throwsA(status == 403 ? CatFailure.access : CatFailure.empty),
        );
      }
    },
  );
}
