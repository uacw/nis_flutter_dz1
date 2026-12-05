import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'cat.dart';

enum CatFailure implements Exception {
  access('Проверьте ключ TheCatAPI в настройках сборки.'),
  configuration('Проверьте HTTPS-адрес TheCatAPI в настройках сборки.'),
  network('Проверьте подключение к интернету и попробуйте снова.'),
  timeout('Ответ занял слишком долго. Попробуйте снова.'),
  unavailable('Сервис временно недоступен. Попробуйте снова.'),
  request('Сервис не смог выполнить запрос. Попробуйте снова.'),
  empty('Сервис не вернул подходящих данных. Попробуйте снова.'),
  invalid('Сервис вернул неожиданные данные. Попробуйте снова.'),
  photo('Фотография не загрузилась. Попробуйте снова.');

  const CatFailure(this.message);

  final String message;

  bool get isTemporary => switch (this) {
    network || timeout || unavailable => true,
    _ => false,
  };
}

enum BreedOrder {
  ascending('ASC', 'A–Z'),
  descending('DESC', 'Z–A');

  const BreedOrder(this.parameter, this.label);
  final String parameter;
  final String label;
}

typedef BreedPage = ({List<Breed> breeds, bool hasMore});
typedef PhotoPage = ({List<BreedPhoto> photos, bool hasMore});

class CatApi {
  CatApi(
    this._client, {
    String baseUrl = const String.fromEnvironment(
      'CAT_API_BASE_URL',
      defaultValue: 'https://api.thecatapi.com/v1',
    ),
    String key = const String.fromEnvironment('CAT_API_KEY'),
    this.timeout = const Duration(seconds: 10),
  }) : _base = Uri.tryParse(baseUrl.trim()),
       _key = key.trim();

  final http.Client _client;
  final Uri? _base;
  final String _key;
  final Duration timeout;

  Future<List<Cat>> cats() async {
    final data = await _get(
      'images/search',
      query: {'has_breeds': '1', 'limit': '10', 'order': 'RANDOM'},
    );
    if (data is! List) throw CatFailure.invalid;
    final cats = data.map(Cat.parse).nonNulls.toList(growable: false);
    if (cats.isNotEmpty) return cats;

    final hasPhotosWithoutBreed = data.any(
      (item) =>
          item is Map &&
          imageUrl(item['url']) != null &&
          (item['breeds'] == null ||
              (item['breeds'] is List && (item['breeds'] as List).isEmpty)),
    );
    if (hasPhotosWithoutBreed) await _get('breeds', query: {'limit': '1'});
    throw CatFailure.empty;
  }

  Future<BreedPage> breeds(int page, BreedOrder order) async {
    const size = 20;
    final data = await _get(
      'breeds',
      query: {'limit': '$size', 'page': '$page', 'order': order.parameter},
    );
    if (data is! List) throw CatFailure.invalid;
    return (
      breeds: data.map(Breed.parse).nonNulls.toList(growable: false),
      hasMore: data.length == size,
    );
  }

  Future<Uri?> breedImage(String id) async {
    final data = await _get('images/${Uri.encodeComponent(id)}');
    return data is Map ? imageUrl(data['url']) : null;
  }

  Future<PhotoPage> breedPhotos(String breedId, int page) async {
    const size = 20;
    final response = await _request(
      'images/search',
      query: {
        'breed_ids': breedId,
        'limit': '$size',
        'page': '$page',
        'order': 'ASC',
        'has_breeds': '1',
      },
    );
    final data = _decode(response);
    if (data is! List) throw CatFailure.invalid;
    final count = int.tryParse(response.headers['pagination-count'] ?? '');
    return (
      photos: data.map(BreedPhoto.parse).nonNulls.toList(growable: false),
      hasMore: count == null
          ? data.length == size
          : data.isNotEmpty && (page * size + data.length < count),
    );
  }

  Future<Object?> _get(String path, {Map<String, String>? query}) async {
    return _decode(await _request(path, query: query));
  }

  Future<http.Response> _request(
    String path, {
    Map<String, String>? query,
  }) async {
    final base = _base;
    if (base == null ||
        base.scheme != 'https' ||
        base.host.isEmpty ||
        base.userInfo.isNotEmpty ||
        base.hasQuery ||
        base.hasFragment) {
      throw CatFailure.configuration;
    }
    if (_key.isEmpty) throw CatFailure.access;

    final uri = base.replace(
      path: '${base.path.replaceFirst(RegExp(r'/+$'), '')}/$path',
      queryParameters: query,
    );
    final abort = Completer<void>();
    final request =
        http.AbortableRequest('GET', uri, abortTrigger: abort.future)
          ..followRedirects = false
          ..headers['x-api-key'] = _key;
    final http.Response response;
    try {
      response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(timeout);
    } on TimeoutException {
      abort.complete();
      throw CatFailure.timeout;
    } on http.ClientException {
      throw CatFailure.network;
    }

    switch (response.statusCode) {
      case 401 || 403:
        throw CatFailure.access;
      case >= 500:
        throw CatFailure.unavailable;
      case < 200 || >= 300:
        throw CatFailure.request;
    }

    return response;
  }

  Object? _decode(http.Response response) {
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw CatFailure.invalid;
    }
  }
}
