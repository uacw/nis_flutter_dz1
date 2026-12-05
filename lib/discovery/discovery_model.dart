import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/cat.dart';
import '../data/cat_api.dart';
import '../data/cat_repository.dart';

enum CardPhase { loading, ready, leaving, failed }

enum CardDecision { dislike, like }

enum PhotoPhase { loading, ready, failed }

typedef PreparePhoto = Future<void> Function(Uri photo);

class DiscoveryModel extends ChangeNotifier {
  DiscoveryModel(this._repository, this._preparePhoto);

  final CatRepository _repository;
  final PreparePhoto _preparePhoto;
  final _photos = <Uri, Future<CatFailure?>>{};

  CardPhase _phase = CardPhase.loading;
  Cat? _cat;
  CatFailure? _failure;
  CatFailure? _refillFailure;
  int _likes = 0;
  int _presentation = 0;
  bool _disposed = false;
  bool _loading = false;
  PhotoPhase _photoPhase = PhotoPhase.loading;
  int _photoAttempt = 0;

  CardPhase get phase => _phase;
  Cat? get cat => _cat;
  CatFailure? get failure => _failure;
  int get likes => _likes;
  int get presentation => _presentation;
  PhotoPhase get photoPhase => _photoPhase;
  CatRepository get repository => _repository;

  Future<void> load() async {
    if (_disposed ||
        _loading ||
        (_phase != CardPhase.loading && _phase != CardPhase.failed)) {
      return;
    }
    final isRetry = _phase == CardPhase.failed;
    _loading = true;
    _phase = CardPhase.loading;
    _failure = null;
    notifyListeners();

    try {
      if (_repository.available == 0) {
        final refillFailure = _refillFailure;
        if (!isRetry && refillFailure != null) throw refillFailure;
        _refillFailure = null;
        await _repository.refill(currentId: _cat?.id);
      }
      if (_disposed) return;
      final candidate = _repository.takeCat();
      if (candidate == null) throw CatFailure.empty;
      _cat = candidate;
      _presentation++;
      _phase = CardPhase.ready;
      _photoPhase = PhotoPhase.loading;
      unawaited(_watchPhoto(candidate.photo, _presentation));
      _prepareUpcoming();
      _refillInBackground();
    } on CatFailure catch (failure) {
      if (_disposed) return;
      _failure = failure;
      _phase = CardPhase.failed;
    } finally {
      _loading = false;
      if (!_disposed) notifyListeners();
    }
  }

  bool decide(int presentation, CardDecision decision) {
    if (_phase != CardPhase.ready || _presentation != presentation) {
      return false;
    }
    if (decision == CardDecision.like) _likes++;
    _phase = CardPhase.leaving;
    notifyListeners();
    return true;
  }

  Future<void> finishDecision(int presentation) async {
    if (_phase != CardPhase.leaving || _presentation != presentation) return;
    _phase = CardPhase.loading;
    await load();
  }

  void photoUnavailable(int presentation) {
    if (_disposed ||
        _phase != CardPhase.ready ||
        _presentation != presentation) {
      return;
    }
    _photoAttempt++;
    _photos.remove(_cat?.photo);
    _photoPhase = PhotoPhase.failed;
    notifyListeners();
  }

  void retryPhoto(int presentation) {
    final cat = _cat;
    if (_disposed ||
        _phase != CardPhase.ready ||
        _presentation != presentation ||
        cat == null) {
      return;
    }
    _photos.remove(cat.photo);
    _photoPhase = PhotoPhase.loading;
    notifyListeners();
    unawaited(_watchPhoto(cat.photo, presentation));
  }

  Future<void> _watchPhoto(Uri uri, int presentation) async {
    final attempt = ++_photoAttempt;
    final failure = await _photo(uri);
    if (_disposed ||
        presentation != _presentation ||
        attempt != _photoAttempt ||
        _cat?.photo != uri) {
      return;
    }
    if (failure != null) _photos.remove(uri);
    _photoPhase = failure == null ? PhotoPhase.ready : PhotoPhase.failed;
    notifyListeners();
  }

  void _refillInBackground() {
    if (_repository.available > 3 || _refillFailure != null) return;
    unawaited(_refill());
  }

  Future<void> _refill() async {
    try {
      await _repository.refill(currentId: _cat?.id, background: true);
    } on CatFailure catch (failure) {
      _refillFailure = failure;
      return;
    }
    _refillFailure = null;
    if (!_disposed) _prepareUpcoming();
  }

  void _prepareUpcoming() {
    final upcoming = _repository.upcoming.map((cat) => cat.photo).toSet();
    _photos.removeWhere(
      (uri, _) => uri != _cat?.photo && !upcoming.contains(uri),
    );
    for (final uri in upcoming) {
      _photo(uri);
    }
  }

  Future<CatFailure?> _photo(Uri uri) => _photos.putIfAbsent(uri, () async {
    try {
      await _preparePhoto(uri);
      return null;
    } catch (_) {
      return CatFailure.photo;
    }
  });

  @override
  void dispose() {
    _disposed = true;
    _photos.clear();
    super.dispose();
  }
}
