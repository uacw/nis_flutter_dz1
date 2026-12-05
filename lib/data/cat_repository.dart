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
  final _breedImages = <String, Future<Uri?>>{};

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

  Future<BreedPage> breeds(int page, BreedOrder order) =>
      _api.breeds(page, order);

  Future<PhotoPage> breedPhotos(String breedId, int page) =>
      _api.breedPhotos(breedId, page);

  Future<Uri?> breedImage(Breed breed) async {
    if (breed.image case final uri?) return uri;
    final id = breed.referenceImageId;
    if (id == null) return null;
    return _breedImages.putIfAbsent(id, () async {
      try {
        return await _api.breedImage(id);
      } on CatFailure {
        return null;
      }
    });
  }
}
