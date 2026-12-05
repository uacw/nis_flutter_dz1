import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/cat_api.dart';
import '../data/photo_cache.dart';

typedef CatImageBuilder = ImageProvider<Object> Function(Uri uri);

ImageProvider<Object> catImage(Uri uri) => _sizedPhoto(uri, 960);

ImageProvider<Object> thumbnailImage(Uri uri, CatImageBuilder imageFor) =>
    imageFor == catImage ? _sizedPhoto(uri, 420) : imageFor(uri);

ImageProvider<Object> fullPhotoImage(Uri uri, CatImageBuilder imageFor) =>
    imageFor == catImage ? _sizedPhoto(uri, 2560) : imageFor(uri);

ImageProvider<Object> _sizedPhoto(Uri uri, int dimension) => ResizeImage(
  CachedPhotoImage(uri),
  width: dimension,
  height: dimension,
  policy: ResizeImagePolicy.fit,
);

Future<void> prepareCatPhoto(Uri uri) async {
  final stream = catImage(uri).resolve(ImageConfiguration.empty);
  final ready = Completer<void>();
  final listener = ImageStreamListener(
    (info, _) {
      info.dispose();
      if (!ready.isCompleted) ready.complete();
    },
    onError: (_, _) {
      if (!ready.isCompleted) ready.completeError(CatFailure.photo);
    },
  );
  stream.addListener(listener);
  try {
    await ready.future.timeout(
      const Duration(seconds: 10),
      onTimeout: () => throw CatFailure.photo,
    );
  } finally {
    stream.removeListener(listener);
  }
}

/// Shared image loading, failure and retry presentation for all photo surfaces.
class CatPhoto extends StatefulWidget {
  const CatPhoto({
    super.key,
    required this.provider,
    required this.fit,
    this.onError,
    this.onRetry,
    this.waiting = false,
    this.failed = false,
    this.placeholder,
  });

  final ImageProvider<Object> provider;
  final BoxFit fit;
  final VoidCallback? onError;
  final VoidCallback? onRetry;
  final bool waiting;
  final bool failed;
  final ImageProvider<Object>? placeholder;

  @override
  State<CatPhoto> createState() => _CatPhotoState();
}

class _CatPhotoState extends State<CatPhoto> {
  static const _loading = Center(
    child: CircularProgressIndicator(semanticsLabel: 'Загружаем фото'),
  );
  int _attempt = 0;
  bool _retrying = false;
  int _generation = 0;

  @override
  void didUpdateWidget(CatPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.provider != widget.provider) {
      _generation++;
      _retrying = false;
    }
  }

  Future<void> _retry() async {
    if (_retrying) return;
    final generation = _generation;
    final provider = widget.provider;
    final retry = widget.onRetry;
    setState(() => _retrying = true);
    await provider.evict();
    final original = provider is ResizeImage
        ? provider.imageProvider
        : provider;
    if (original is CachedPhotoImage) {
      await (original.cache ?? sharedPhotoCache).invalidate(original.uri);
    }
    if (!mounted || generation != _generation) return;
    setState(() {
      _attempt++;
      _retrying = false;
    });
    retry?.call();
  }

  Widget _failure() => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          identifier: 'retry_button',
          child: IconButton.filledTonal(
            key: const ValueKey('photo_retry'),
            tooltip: 'Повторить загрузку фото',
            onPressed: _retry,
            icon: const Icon(Icons.refresh),
          ),
        ),
        const Text('Фото не загрузилось', textAlign: TextAlign.center),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (widget.waiting || _retrying) {
      return _loading;
    }
    if (widget.failed) return _failure();
    return Image(
      key: ValueKey(_attempt),
      image: widget.provider,
      fit: widget.fit,
      excludeFromSemantics: true,
      frameBuilder: (context, child, frame, synchronous) {
        if (synchronous) return child;
        return Stack(
          fit: StackFit.passthrough,
          alignment: Alignment.center,
          children: [
            if (frame == null)
              if (widget.placeholder case final thumbnail?)
                Image(
                  image: thumbnail,
                  fit: widget.fit,
                  excludeFromSemantics: true,
                  frameBuilder: (_, child, frame, _) =>
                      frame == null ? _loading : child,
                  errorBuilder: (_, _, _) => _loading,
                )
              else
                _loading,
            AnimatedOpacity(
              opacity: frame == null ? 0 : 1,
              duration: const Duration(milliseconds: 180),
              child: child,
            ),
          ],
        );
      },
      errorBuilder: (context, _, _) {
        final callback = widget.onError;
        if (callback != null) {
          final generation = _generation;
          final attempt = _attempt;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && generation == _generation && attempt == _attempt) {
              callback();
            }
          });
        }
        return _failure();
      },
    );
  }
}
