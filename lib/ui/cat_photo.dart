import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../data/cat_api.dart';

ImageProvider<Object> catImage(Uri uri) =>
    ResizeImage.resizeIfNeeded(960, null, NetworkImage(uri.toString()));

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

class CatPhoto extends StatelessWidget {
  const CatPhoto({
    super.key,
    required this.provider,
    required this.fit,
    this.onError,
  });

  final ImageProvider<Object> provider;
  final BoxFit fit;
  final VoidCallback? onError;

  @override
  Widget build(BuildContext context) {
    return Image(
      image: provider,
      fit: fit,
      excludeFromSemantics: true,
      errorBuilder: (context, _, _) {
        final callback = onError;
        if (callback != null) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) callback();
          });
        }
        return const Center(child: Text('Фото недоступно'));
      },
    );
  }
}
