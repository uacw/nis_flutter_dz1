import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/cat.dart';
import '../data/cat_api.dart';
import '../data/cat_repository.dart';

class GalleryModel extends ChangeNotifier {
  GalleryModel(this.breed, this._repository, {BreedPhoto? initialPhoto}) {
    if (initialPhoto != null) _photos.add(initialPhoto);
    final image = breed.image;
    if (image != null) {
      _addReference(breed.referenceImageId ?? '', image);
    }
    unawaited(_reference());
    unawaited(loadNext());
  }

  final Breed breed;
  final CatRepository _repository;
  final List<BreedPhoto> _photos = [];
  int _page = 0;
  int _index = 0;
  bool _hasMore = true;
  bool _loading = false;
  bool _resolvingReference = false;
  bool _disposed = false;
  CatFailure? _failure;

  List<BreedPhoto> get photos => List.unmodifiable(_photos);
  int get index => _index;
  bool get hasMore => _hasMore;
  bool get loading => _loading;
  bool get resolvingReference => _resolvingReference;
  CatFailure? get failure => _failure;

  Future<void> _reference() async {
    final id = breed.referenceImageId;
    if (breed.image != null || id == null || _photos.any((p) => p.id == id)) {
      return;
    }
    _resolvingReference = true;
    final uri = await _repository.breedImage(breed);
    if (_disposed) return;
    _resolvingReference = false;
    if (uri != null) _addReference(id, uri);
    notifyListeners();
  }

  void _addReference(String id, Uri uri) {
    if (_photos.any((photo) => photo.url == uri || photo.id == id)) return;
    _photos.add(BreedPhoto(id: id, url: uri));
  }

  void select(int index) {
    if (_disposed || index < 0 || index >= _photos.length) return;
    _index = index;
    notifyListeners();
    if (_failure == null && _index >= _photos.length - 3) unawaited(loadNext());
  }

  Future<void> loadNext() async {
    if (_disposed || _loading || !_hasMore) return;
    _loading = true;
    _failure = null;
    notifyListeners();
    try {
      final page = await _repository.breedPhotos(breed.id, _page);
      if (_disposed) return;
      final ids = _photos
          .map((photo) => photo.id)
          .where((id) => id.isNotEmpty)
          .toSet();
      final urls = _photos.map((photo) => photo.url).toSet();
      for (final photo in page.photos) {
        if (ids.contains(photo.id) || urls.contains(photo.url)) continue;
        ids.add(photo.id);
        urls.add(photo.url);
        _photos.add(photo);
      }
      _page++;
      _hasMore = page.hasMore;
    } on CatFailure catch (failure) {
      if (!_disposed) _failure = failure;
    } finally {
      if (!_disposed) {
        _loading = false;
        notifyListeners();
        if (_failure == null && _hasMore && _index >= _photos.length - 3) {
          unawaited(loadNext());
        }
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
