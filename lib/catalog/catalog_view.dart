import 'package:material_ui/material_ui.dart';

import '../ui/breed_details.dart';
import '../ui/load_status.dart';
import 'catalog_model.dart';

class CatalogView extends StatelessWidget {
  const CatalogView({super.key, required this.model});

  final CatalogModel model;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: model,
      builder: (context, _) {
        final breeds = model.breeds;
        if (breeds == null) {
          return LoadStatus(
            failure: model.failure,
            onRetry: model.load,
            loadingLabel: 'Загружаем породы…',
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          itemCount: breeds.length,
          separatorBuilder: (context, _) =>
              const Divider(height: 1, indent: 58),
          itemBuilder: (context, index) {
            final breed = breeds[index];
            return ListTile(
              leading: const Icon(Icons.pets_outlined),
              title: Text(breed.name),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => BreedDetails(breed: breed),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
