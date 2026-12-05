import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nis_flutter_dz1/data/photo_cache.dart';

void main() {
  test(
    '128 cached photos reopen without downloads, including after restart',
    () async {
      final directory = await Directory.systemTemp.createTemp('cat-cache-');
      addTearDown(() => directory.delete(recursive: true));
      var requests = 0;
      const bytesPerPhoto = 256 * 1024;
      final client = MockClient((_) async {
        requests++;
        return http.Response.bytes(
          List.filled(bytesPerPhoto, requests % 256),
          200,
          headers: {'cache-control': 'public, max-age=14400'},
        );
      });
      PhotoCache cache() =>
          PhotoCache(client: client, directory: () async => directory);
      final first = cache();
      for (var i = 0; i < 128; i++) {
        await first.get(Uri.https('images.example', '/$i'));
      }
      final reopened = cache();
      for (var i = 0; i < 128; i++) {
        expect(
          await reopened.get(Uri.https('images.example', '/$i')),
          hasLength(bytesPerPhoto),
        );
      }
      expect(requests, 128);
    },
  );

  test(
    'reopening cleans interrupted writes and preserves complete photos',
    () async {
      final directory = await Directory.systemTemp.createTemp('cat-cache-');
      addTearDown(() => directory.delete(recursive: true));
      var requests = 0;
      final client = MockClient((_) async {
        requests++;
        return http.Response.bytes(
          [1, 2, 3],
          200,
          headers: {'cache-control': 'max-age=60'},
        );
      });
      PhotoCache open() =>
          PhotoCache(client: client, directory: () async => directory);
      final url = Uri.https('images.example', '/existing');
      await open().get(url);
      final stray = File('${directory.path}/${sha256.convert([10])}');
      final pendingImage = File('${stray.path}.tmp');
      final pendingIndex = File('${directory.path}/index.json.tmp');
      for (final file in [stray, pendingImage, pendingIndex]) {
        await file.writeAsBytes([4, 5]);
      }
      expect(await open().get(url), [1, 2, 3]);
      expect(requests, 1);
      for (final file in [stray, pendingImage, pendingIndex]) {
        expect(await file.exists(), isFalse);
      }
    },
  );

  test(
    'deduplicates requests and evicts least recently used by count and bytes',
    () async {
      final directory = await Directory.systemTemp.createTemp('cat-cache-');
      addTearDown(() => directory.delete(recursive: true));
      final pending = Completer<http.Response>();
      final hits = <String>[];
      final cache = PhotoCache(
        directory: () async => directory,
        maxEntries: 3,
        maxBytes: 8,
        client: MockClient((request) async {
          hits.add(request.url.path);
          if (request.url.path == '/a' &&
              hits.where((path) => path == '/a').length == 1) {
            return pending.future;
          }
          return http.Response.bytes(
            [1, 2, 3, 4],
            200,
            headers: {'cache-control': 'max-age=60'},
          );
        }),
      );
      Uri url(String path) => Uri.https('images.example', '/$path');
      final first = cache.get(url('a'));
      final duplicate = cache.get(url('a'));
      pending.complete(
        http.Response.bytes(
          [1, 2, 3, 4],
          200,
          headers: {'cache-control': 'max-age=60'},
        ),
      );
      await Future.wait([first, duplicate]);
      await cache.get(url('b'));
      await cache.get(url('a'));
      await cache.get(url('c'));
      expect(hits, ['/a', '/b', '/c']);
      await cache.get(url('b'));
      expect(hits, ['/a', '/b', '/c', '/b']);
      final files = await directory
          .list()
          .where(
            (entity) => entity is File && !entity.path.endsWith('index.json'),
          )
          .cast<File>()
          .toList();
      expect(files.length, lessThanOrEqualTo(3));
      var bytes = 0;
      for (final file in files) {
        bytes += await file.length();
      }
      expect(bytes, lessThanOrEqualTo(8));
    },
  );

  test('honors no-store and validates stale entries with ETag', () async {
    final directory = await Directory.systemTemp.createTemp('cat-cache-');
    addTearDown(() => directory.delete(recursive: true));
    var calls = 0;
    final cache = PhotoCache(
      directory: () async => directory,
      client: MockClient((request) async {
        calls++;
        if (request.url.path == '/private') {
          return http.Response.bytes(
            [1],
            200,
            headers: {'cache-control': 'no-store'},
          );
        }
        if (request.headers['if-none-match'] == '"tag"') {
          return http.Response(
            '',
            304,
            headers: {'cache-control': 'max-age=60'},
          );
        }
        return http.Response.bytes(
          [2],
          200,
          headers: {'cache-control': 'no-cache', 'etag': '"tag"'},
        );
      }),
    );
    final private = Uri.https('images.example', '/private');
    await cache.get(private);
    await cache.get(private);
    final stale = Uri.https('images.example', '/stale');
    await cache.get(stale);
    expect(await cache.get(stale), [2]);
    await cache.get(stale);
    expect(calls, 4);
  });
}
