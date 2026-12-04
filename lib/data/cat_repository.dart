import 'dart:collection';

import 'cat.dart';
import 'cat_api.dart';

class CatRepository {
  CatRepository(
    this._api, {
    this.retryDelay = const Duration(milliseconds: 500),
  });

  final CatApi _api;
  final Duration retryDelay;
  final _queue = Queue<Cat>();
  Future<void>? _refill;
  Future<List<Breed>>? _catalog;

  int get available => _queue.length;
  Iterable<Cat> get upcoming => _queue.take(2);

  Cat? takeCat() => _queue.isEmpty ? null : _queue.removeFirst();

  Future<void> refill({String? currentId, bool background = false}) =>
      _refill ??= _loadCats(currentId, background).whenComplete(() {
        _refill = null;
      });

  Future<void> _loadCats(String? currentId, bool background) async {
    final ids = {?currentId, ..._queue.map((cat) => cat.id)};
    final batch = await _requestCats(background);
    _queue.addAll(batch.where((cat) => ids.add(cat.id)));
    if (_queue.isEmpty) throw CatFailure.empty;
  }

  Future<List<Cat>> _requestCats(bool background) async {
    try {
      return await _api.cats();
    } on CatFailure catch (failure) {
      if (!background || !failure.isTemporary || _queue.isEmpty) rethrow;
      await Future<void>.delayed(retryDelay);
      return _api.cats();
    }
  }

  Future<List<Breed>> breeds() => _catalog ??= _loadBreeds();

  Future<List<Breed>> _loadBreeds() async {
    try {
      final byId = {for (final breed in await _api.breeds()) breed.id: breed};
      final breeds = byId.values.toList()
        ..sort((a, b) {
          final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
          return byName == 0 ? a.id.compareTo(b.id) : byName;
        });
      return List.unmodifiable(breeds);
    } on CatFailure {
      _catalog = null;
      rethrow;
    }
  }
}
