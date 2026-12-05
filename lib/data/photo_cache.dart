import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// A shared, size- and count-limited cache of original image bytes.
class PhotoCache {
  PhotoCache({
    http.Client? client,
    Future<Directory> Function()? directory,
    this.maxEntries = 200,
    this.maxBytes = 256 * 1024 * 1024,
    this.timeout = const Duration(seconds: 10),
  }) : _client = client ?? http.Client(),
       _directory = directory ?? _defaultDirectory;

  static Future<Directory> _defaultDirectory() async =>
      Directory('${(await getTemporaryDirectory()).path}/cat_photos');

  final http.Client _client;
  final Future<Directory> Function() _directory;
  final int maxEntries;
  final int maxBytes;
  final Duration timeout;
  static final _imageFile = RegExp(r'^[a-f0-9]{64}$');
  final _inFlight = <Uri, Future<Uint8List>>{};
  Future<void> _tail = Future.value();
  Map<String, dynamic>? _index;
  Directory? _dir;
  int _lastUsed = 0;

  int _touch() {
    final now = DateTime.now().microsecondsSinceEpoch;
    _lastUsed = now > _lastUsed ? now : _lastUsed + 1;
    return _lastUsed;
  }

  Future<T> _locked<T>(Future<T> Function() action) {
    final done = Completer<T>();
    _tail = _tail.then((_) async {
      try {
        done.complete(await action());
      } catch (error, stack) {
        done.completeError(error, stack);
      }
    });
    return done.future;
  }

  Future<void> _init() async {
    if (_index != null) return;
    final dir = await _directory();
    await dir.create(recursive: true);
    _dir = dir;
    Map<String, dynamic> manifest = {};
    try {
      final decoded = jsonDecode(
        await File('${dir.path}/index.json').readAsString(),
      );
      if (decoded is Map<String, dynamic>) manifest = decoded;
    } on FileSystemException {
      // The first use or storage cleanup can leave an empty directory.
    } on FormatException {
      // Rebuild the cache if a previous index is unreadable.
    }
    final entries = <String, dynamic>{};
    await for (final file in dir.list(followLinks: false)) {
      if (file is! File) continue;
      final name = file.uri.pathSegments.last;
      if (name == 'index.json.tmp' ||
          (name.endsWith('.tmp') &&
              _imageFile.hasMatch(name.substring(0, name.length - 4)))) {
        await file.delete();
      } else if (_imageFile.hasMatch(name)) {
        final entry = manifest[name];
        if (entry is Map<String, dynamic> &&
            entry['used'] is int &&
            entry['expires'] is int &&
            entry['size'] == await file.length()) {
          entries[name] = entry;
        } else {
          await file.delete();
        }
      }
    }
    _index = entries;
    await _trim();
  }

  String _key(Uri uri) =>
      sha256.convert(utf8.encode(uri.toString())).toString();
  File _file(String key) => File('${_dir!.path}/$key');
  Future<void> _save() async {
    final indexPath = '${_dir!.path}/index.json';
    final temp = File('$indexPath.tmp');
    await temp.writeAsString(jsonEncode(_index), flush: true);
    await temp.rename(indexPath);
  }

  Future<Uint8List> get(Uri uri) => _inFlight.putIfAbsent(uri, () {
    final future = _load(uri);
    future.whenComplete(() => _inFlight.remove(uri)).ignore();
    return future;
  });

  Future<Uint8List> _load(Uri uri) async {
    final key = _key(uri);
    Uint8List? cached;
    Map<String, dynamic>? metadata;
    try {
      await _locked(() async {
        await _init();
        final entry = _index![key];
        if (entry is! Map<String, dynamic>) return;
        try {
          cached = await _file(key).readAsBytes();
          metadata = Map<String, dynamic>.from(entry);
          entry['used'] = _touch();
          await _save();
        } on FileSystemException {
          _index!.remove(key);
        }
      });
    } on Object {
      // Storage is optional: still fetch the image when the cache is unavailable.
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    if (cached != null && (metadata?['expires'] as int? ?? 0) > now) {
      return cached!;
    }

    final headers = <String, String>{};
    if (cached != null) {
      if (metadata?['etag'] case final String etag) {
        headers['if-none-match'] = etag;
      }
      if (metadata?['modified'] case final String modified) {
        headers['if-modified-since'] = modified;
      }
    }
    final abort = Completer<void>();
    final request =
        http.AbortableRequest('GET', uri, abortTrigger: abort.future)
          ..followRedirects = false
          ..headers.addAll(headers);
    final response = await _client
        .send(request)
        .then(http.Response.fromStream)
        .timeout(
          timeout,
          onTimeout: () {
            abort.complete();
            throw TimeoutException('Image request timed out', timeout);
          },
        );
    if (response.statusCode == 304 && cached != null) {
      await _store(key, cached!, response.headers, previous: metadata);
      return cached!;
    }
    if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
      throw HttpException('Image request failed', uri: uri);
    }
    final bytes = response.bodyBytes;
    await _store(key, bytes, response.headers);
    return bytes;
  }

  Future<void> _store(
    String key,
    Uint8List bytes,
    Map<String, String> headers, {
    Map<String, dynamic>? previous,
  }) async {
    try {
      await _locked(() async {
        await _init();
        final control =
            (headers['cache-control'] ?? previous?['control'] as String? ?? '')
                .toLowerCase();
        if (control.split(',').any((part) => part.trim() == 'no-store') ||
            bytes.length > maxBytes ||
            maxEntries <= 0) {
          _index!.remove(key);
          if (await _file(key).exists()) await _file(key).delete();
          await _save();
          return;
        }
        final now = DateTime.now();
        final age = int.tryParse(headers['age'] ?? '') ?? 0;
        final match = RegExp(r'(?:^|,)\s*max-age\s*=\s*"?(\d+)')
            .firstMatch(control);
        DateTime? expires;
        if (control.split(',').any((part) => part.trim() == 'no-cache')) {
          expires = now;
        } else if (match != null) {
          expires = now.add(
            Duration(seconds: (int.parse(match[1]!) - age).clamp(0, 1 << 31)),
          );
        } else if (headers['expires'] case final String value) {
          try {
            expires = HttpDate.parse(value);
          } on FormatException {
            /* stale */
          }
        } else if (previous != null && headers['cache-control'] == null) {
          expires = DateTime.fromMillisecondsSinceEpoch(
            previous['expires'] as int? ?? 0,
          );
        } else {
          // Heuristic freshness for servers that omit explicit cache headers.
          expires = now.add(const Duration(days: 7));
        }
        final destination = _file(key).path;
        final temp = File('$destination.tmp');
        await temp.writeAsBytes(bytes, flush: true);
        await temp.rename(destination);
        _index![key] = {
          'size': bytes.length,
          'used': _touch(),
          'expires': expires?.millisecondsSinceEpoch ?? 0,
          'control': control,
          if (headers['etag'] ?? previous?['etag'] case final String etag)
            'etag': etag,
          if (headers['last-modified'] ?? previous?['modified']
              case final String modified)
            'modified': modified,
        };
        await _trim();
        await _save();
      });
    } on Object {
      // Cache write failures must not prevent displaying downloaded bytes.
    }
  }

  Future<void> _trim() async {
    final entries = _index!;
    var total = entries.values.fold<int>(
      0,
      (sum, item) => sum + ((item as Map)['size'] as int),
    );
    if (entries.length <= maxEntries && total <= maxBytes) return;
    final oldestFirst = entries.entries.toList()
      ..sort(
        (a, b) => ((a.value as Map)['used'] as int).compareTo(
          (b.value as Map)['used'] as int,
        ),
      );
    for (final entry in oldestFirst) {
      if (entries.length <= maxEntries && total <= maxBytes) break;
      final file = _file(entry.key);
      if (await file.exists()) await file.delete();
      total -= (entry.value as Map)['size'] as int;
      entries.remove(entry.key);
    }
  }

  Future<void> invalidate(Uri uri) async {
    try {
      await _locked(() async {
        await _init();
        final key = _key(uri);
        _index!.remove(key);
        if (await _file(key).exists()) await _file(key).delete();
        await _save();
      });
    } on Object {
      /* The next request can still go to the network. */
    }
  }
}

final sharedPhotoCache = PhotoCache();

class CachedPhotoImage extends ImageProvider<CachedPhotoImage> {
  const CachedPhotoImage(this.uri, {this.cache});
  final Uri uri;
  final PhotoCache? cache;

  @override
  Future<CachedPhotoImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    CachedPhotoImage key,
    ImageDecoderCallback decode,
  ) => MultiFrameImageStreamCompleter(
    codec: _decode(decode),
    scale: 1,
    debugLabel: uri.toString(),
  );

  Future<ui.Codec> _decode(ImageDecoderCallback decode) async {
    try {
      final bytes = await (cache ?? sharedPhotoCache).get(uri);
      return await decode(await ui.ImmutableBuffer.fromUint8List(bytes));
    } catch (_) {
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(this));
      rethrow;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is CachedPhotoImage && other.uri == uri && other.cache == cache;
  @override
  int get hashCode => Object.hash(uri, cache);
}
