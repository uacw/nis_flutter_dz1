import 'package:flutter/foundation.dart';

import '../data/cat.dart';
import '../data/cat_api.dart';
import '../data/cat_repository.dart';

class CatalogModel extends ChangeNotifier {
  CatalogModel(this._repository);

  final CatRepository _repository;
  List<Breed> _breeds = const [];
  BreedOrder _order = BreedOrder.ascending;
  CatFailure? _failure;
  int _page = 0;
  int _generation = 0;
  int _sortGeneration = 0;
  int _sortRevision = 0;
  BreedOrder? _pendingOrder;
  CatFailure? _sortFailure;
  bool _sorting = false;
  bool _hasMore = true;
  bool _loading = false;
  bool _disposed = false;

  List<Breed> get breeds => _breeds;
  BreedOrder get order => _order;
  CatFailure? get failure => _failure;
  bool get loading => _loading;
  bool get hasMore => _hasMore;
  BreedOrder? get pendingOrder => _pendingOrder;
  CatFailure? get sortFailure => _sortFailure;
  bool get sorting => _sorting;
  int get sortRevision => _sortRevision;

  CatRepository get repository => _repository;

  Future<Uri?> image(Breed breed) => _repository.breedImage(breed);

  Future<void> load() async {
    if (_page == 0 && _failure == null) await loadNext();
  }

  Future<void> sort(BreedOrder order) async {
    if (_disposed) return;
    if (order == _order) {
      if (_pendingOrder != null) {
        _sortGeneration++;
        _pendingOrder = null;
        _sortFailure = null;
        _sorting = false;
        notifyListeners();
      }
      return;
    }
    if (_sorting && _pendingOrder == order) return;
    final generation = ++_sortGeneration;
    _pendingOrder = order;
    _sortFailure = null;
    _sorting = true;
    notifyListeners();
    try {
      final result = await _repository.breeds(0, order);
      if (_disposed || generation != _sortGeneration) return;
      final ids = <String>{};
      final breeds = result.breeds.where((breed) => ids.add(breed.id)).toList();
      if (breeds.isEmpty) throw CatFailure.empty;
      _generation++;
      _order = order;
      _breeds = List.unmodifiable(breeds);
      _page = 1;
      _hasMore = result.hasMore;
      _loading = false;
      _failure = null;
      _pendingOrder = null;
      _sortRevision++;
    } on CatFailure catch (failure) {
      if (!_disposed && generation == _sortGeneration) _sortFailure = failure;
    } finally {
      if (!_disposed && generation == _sortGeneration) {
        _sorting = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadNext() async {
    if (_disposed || _loading || !_hasMore) return;
    final generation = _generation;
    _loading = true;
    _failure = null;
    notifyListeners();
    try {
      final result = await _repository.breeds(_page, _order);
      if (_disposed || generation != _generation) return;
      final ids = _breeds.map((breed) => breed.id).toSet();
      final additions = result.breeds.where((breed) => ids.add(breed.id));
      final updated = List<Breed>.unmodifiable([..._breeds, ...additions]);
      if (updated.isEmpty) throw CatFailure.empty;
      _breeds = updated;
      _hasMore = result.hasMore;
      _page++;
    } on CatFailure catch (failure) {
      if (!_disposed && generation == _generation) _failure = failure;
    } finally {
      if (!_disposed && generation == _generation) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
