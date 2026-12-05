import 'package:material_ui/material_ui.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/photo_view_gallery.dart';

import '../data/cat.dart';
import '../data/cat_repository.dart';
import '../ui/cat_photo.dart';
import 'gallery_model.dart';

class BreedGallery extends StatefulWidget {
  const BreedGallery({
    super.key,
    required this.breed,
    required this.repository,
    required this.imageFor,
    this.initialPhoto,
  });
  final Breed breed;
  final CatRepository repository;
  final CatImageBuilder imageFor;
  final BreedPhoto? initialPhoto;

  @override
  State<BreedGallery> createState() => _BreedGalleryState();
}

class _BreedGalleryState extends State<BreedGallery> {
  late final GalleryModel _model;
  final _pages = PageController();

  @override
  void initState() {
    super.initState();
    _model = GalleryModel(
      widget.breed,
      widget.repository,
      initialPhoto: widget.initialPhoto,
    );
  }

  @override
  void dispose() {
    _pages.dispose();
    _model.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    if (_model.photos.isEmpty) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            _FullscreenGallery(model: _model, imageFor: widget.imageFor),
      ),
    );
    if (mounted && _pages.hasClients) _pages.jumpToPage(_model.index);
  }

  void _move(int page) {
    _pages.animateToPage(
      page,
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _model,
    builder: (context, _) {
      final photos = _model.photos;
      return AspectRatio(
        key: const ValueKey('breed_gallery'),
        aspectRatio: 1,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: ColoredBox(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (photos.isEmpty)
                  _EmptyGalleryStatus(model: _model)
                else ...[
                  PageView.builder(
                    key: const ValueKey('gallery_pages'),
                    controller: _pages,
                    itemCount: photos.length,
                    allowImplicitScrolling: true,
                    onPageChanged: _model.select,
                    itemBuilder: (context, index) => GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: _open,
                      child: CatPhoto(
                        key: ValueKey(photos[index].url),
                        provider: widget.imageFor(photos[index].url),
                        fit: BoxFit.cover,
                        placeholder:
                            widget.breed.image == photos[index].url ||
                                widget.breed.referenceImageId ==
                                    photos[index].id
                            ? thumbnailImage(photos[index].url, widget.imageFor)
                            : null,
                      ),
                    ),
                  ),
                  if (_model.index > 0)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: IconButton.filledTonal(
                        key: const ValueKey('gallery_previous'),
                        tooltip: 'Предыдущее фото',
                        onPressed: () => _move(_model.index - 1),
                        icon: const Icon(Icons.chevron_left),
                      ),
                    ),
                  if (_model.index < photos.length - 1 ||
                      _model.loading ||
                      _model.failure != null)
                    Align(
                      alignment: Alignment.centerRight,
                      child: _model.index < photos.length - 1
                          ? IconButton.filledTonal(
                              key: const ValueKey('gallery_next'),
                              tooltip: 'Следующее фото',
                              onPressed: () => _move(_model.index + 1),
                              icon: const Icon(Icons.chevron_right),
                            )
                          : _GalleryPageStatus(model: _model),
                    ),
                ],
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _EmptyGalleryStatus extends StatelessWidget {
  const _EmptyGalleryStatus({required this.model});
  final GalleryModel model;

  @override
  Widget build(BuildContext context) {
    if (model.loading || (model.resolvingReference && model.failure == null)) {
      return const Center(
        child: CircularProgressIndicator(
          semanticsLabel: 'Загружаем список фото',
        ),
      );
    }
    if (model.failure case final failure?) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(failure.message, textAlign: TextAlign.center),
            _GalleryPageStatus(model: model),
          ],
        ),
      );
    }
    return const Center(child: Text('В каталоге нет фото'));
  }
}

class _GalleryPageStatus extends StatelessWidget {
  const _GalleryPageStatus({required this.model});
  final GalleryModel model;

  @override
  Widget build(BuildContext context) {
    if (model.loading) {
      final colors = Theme.of(context).colorScheme;
      return SizedBox.square(
        dimension: 48,
        child: Center(
          child: CircleAvatar(
            backgroundColor: colors.secondaryContainer,
            foregroundColor: colors.onSecondaryContainer,
            child: const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                semanticsLabel: 'Загружаем ещё фото',
              ),
            ),
          ),
        ),
      );
    }
    return Semantics(
      identifier: 'retry_button',
      child: IconButton.filledTonal(
        tooltip: 'Повторить загрузку списка фото',
        onPressed: model.loadNext,
        icon: const Icon(Icons.refresh),
      ),
    );
  }
}

class _FullscreenGallery extends StatefulWidget {
  const _FullscreenGallery({required this.model, required this.imageFor});
  final GalleryModel model;
  final CatImageBuilder imageFor;

  @override
  State<_FullscreenGallery> createState() => _FullscreenGalleryState();
}

class _FullscreenGalleryState extends State<_FullscreenGallery> {
  late final _pages = PageController(initialPage: widget.model.index);

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Colors.black,
    appBar: AppBar(
      backgroundColor: Colors.black,
      foregroundColor: Colors.white,
    ),
    body: SafeArea(
      child: ListenableBuilder(
        listenable: widget.model,
        builder: (context, _) => LayoutBuilder(
          builder: (context, constraints) {
            final photos = widget.model.photos;
            return Stack(
              children: [
                PhotoViewGallery.builder(
                  key: const ValueKey('fullscreen_gallery'),
                  pageController: _pages,
                  itemCount: photos.length,
                  allowImplicitScrolling: true,
                  onPageChanged: widget.model.select,
                  backgroundDecoration: const BoxDecoration(
                    color: Colors.black,
                  ),
                  builder: (context, index) =>
                      PhotoViewGalleryPageOptions.customChild(
                        childSize: Size(
                          constraints.maxWidth,
                          constraints.maxHeight,
                        ),
                        minScale: PhotoViewComputedScale.contained,
                        maxScale: PhotoViewComputedScale.contained * 4,
                        child: CatPhoto(
                          key: ValueKey(photos[index].url),
                          provider: fullPhotoImage(
                            photos[index].url,
                            widget.imageFor,
                          ),
                          fit: BoxFit.contain,
                        ),
                      ),
                ),
                if (widget.model.index == photos.length - 1 &&
                    (widget.model.failure != null || widget.model.loading))
                  Align(
                    alignment: Alignment.bottomCenter,
                    child: _GalleryPageStatus(model: widget.model),
                  ),
              ],
            );
          },
        ),
      ),
    ),
  );
}
