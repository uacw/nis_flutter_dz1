import 'package:material_ui/material_ui.dart';

import '../data/cat.dart';
import '../data/cat_api.dart';
import '../discovery/discovery_view.dart' show CatImageBuilder;
import '../ui/breed_details.dart';
import '../ui/cat_photo.dart';
import '../ui/load_status.dart';
import 'catalog_model.dart';

class CatalogView extends StatefulWidget {
  const CatalogView({super.key, required this.model, this.imageFor = catImage});

  final CatalogModel model;
  final CatImageBuilder imageFor;

  @override
  State<CatalogView> createState() => _CatalogViewState();
}

class _CatalogViewState extends State<CatalogView> {
  final _scroll = ScrollController();
  late int _sortRevision;

  @override
  void initState() {
    super.initState();
    _sortRevision = widget.model.sortRevision;
    widget.model.addListener(_catalogChanged);
    _scroll.addListener(_nearEnd);
  }

  void _catalogChanged() {
    if (_sortRevision != widget.model.sortRevision) {
      _sortRevision = widget.model.sortRevision;
      if (_scroll.hasClients) _scroll.jumpTo(0);
    }
  }

  void _nearEnd() {
    final model = widget.model;
    if (model.failure == null && _scroll.position.extentAfter < 320) {
      model.loadNext();
    }
  }

  @override
  void dispose() {
    widget.model.removeListener(_catalogChanged);
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final model = widget.model;
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) {
        if (model.breeds.isEmpty) {
          return LoadStatus(
            failure: model.failure,
            onRetry: model.loadNext,
            loadingLabel: 'Загружаем породы…',
          );
        }
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Align(
                alignment: Alignment.centerRight,
                child: Semantics(
                  label: 'Сортировка пород',
                  child: Wrap(
                    spacing: 8,
                    children: [
                      for (final order in BreedOrder.values)
                        ChoiceChip(
                          label: Text(order.label),
                          selected: model.order == order,
                          showCheckmark: false,
                          onSelected: (_) => model.sort(order),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            if (model.pendingOrder case final target?)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (model.sorting)
                      Text('Загружаем ${target.label}…')
                    else if (model.sortFailure case final error?) ...[
                      Flexible(child: Text(error.message)),
                      TextButton(
                        onPressed: () => model.sort(target),
                        child: const Text('Повторить'),
                      ),
                    ],
                  ],
                ),
              ),
            Expanded(
              child: CustomScrollView(
                controller: _scroll,
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    sliver: SliverGrid.builder(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 2,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        mainAxisExtent:
                            145 + MediaQuery.textScalerOf(context).scale(25),
                      ),
                      itemCount: model.breeds.length,
                      itemBuilder: (context, index) {
                        final breed = model.breeds[index];
                        return _BreedTile(
                          key: ValueKey(breed.id),
                          breed: breed,
                          model: model,
                          imageFor: widget.imageFor,
                        );
                      },
                    ),
                  ),
                  if (model.hasMore)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: model.loading
                            ? const Center(child: CircularProgressIndicator())
                            : Column(
                                children: [
                                  if (model.failure case final error?)
                                    Text(
                                      error.message,
                                      textAlign: TextAlign.center,
                                    ),
                                  TextButton(
                                    onPressed: model.loadNext,
                                    child: Text(
                                      model.failure == null
                                          ? 'Загрузить ещё'
                                          : 'Повторить',
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _BreedTile extends StatefulWidget {
  const _BreedTile({
    super.key,
    required this.breed,
    required this.model,
    required this.imageFor,
  });

  final Breed breed;
  final CatalogModel model;
  final CatImageBuilder imageFor;

  @override
  State<_BreedTile> createState() => _BreedTileState();
}

class _BreedTileState extends State<_BreedTile> {
  late final _photo = widget.model.image(widget.breed);

  @override
  Widget build(BuildContext context) {
    final breed = widget.breed;
    final theme = Theme.of(context);
    return FutureBuilder<Uri?>(
      future: _photo,
      builder: (context, snapshot) {
        final uri = snapshot.data;
        const placeholder = Center(
          child: Icon(Icons.image_not_supported_outlined),
        );
        return Card(
          margin: EdgeInsets.zero,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => BreedDetails(
                  breed: breed,
                  repository: widget.model.repository,
                  imageFor: widget.imageFor,
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ColoredBox(
                    color: theme.colorScheme.surfaceContainerHighest,
                    child: uri == null
                        ? placeholder
                        : Image(
                            image: ResizeImage.resizeIfNeeded(
                              420,
                              null,
                              widget.imageFor(uri),
                            ),
                            fit: BoxFit.cover,
                            excludeFromSemantics: true,
                            errorBuilder: (_, _, _) => placeholder,
                          ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Text(
                    breed.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
