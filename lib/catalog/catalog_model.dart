import 'package:flutter/foundation.dart';

import '../data/cat.dart';
import '../data/cat_api.dart';
import '../data/cat_repository.dart';

class CatalogModel extends ChangeNotifier {
  CatalogModel(this._repository);

  final CatRepository _repository;
  List<Breed>? _breeds;
  CatFailure? _failure;
  bool _loading = false;
  bool _disposed = false;

  List<Breed>? get breeds => _breeds;
  CatFailure? get failure => _failure;

  Future<void> load() async {
    if (_disposed || _loading || _breeds != null) return;
    _loading = true;
    _failure = null;
    notifyListeners();
    try {
      _breeds = await _repository.breeds();
    } on CatFailure catch (failure) {
      _failure = failure;
    } finally {
      _loading = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
