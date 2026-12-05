import 'package:material_ui/material_ui.dart';

import '../data/cat.dart';
import '../data/cat_repository.dart';
import '../discovery/discovery_view.dart' show CatImageBuilder;
import '../gallery/breed_gallery.dart';
import 'cat_photo.dart';

class BreedDetails extends StatelessWidget {
  const BreedDetails({
    super.key,
    required this.breed,
    this.photo,
    this.repository,
    this.imageFor = catImage,
  });

  final Breed breed;
  final ImageProvider<Object>? photo;
  final CatRepository? repository;
  final CatImageBuilder imageFor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final image = photo;
    final traits = <(IconData, String, String)>[
      if (breed.origin case final origin?)
        (Icons.public, 'Происхождение', origin),
      if (breed.lifeSpan case final years?)
        (Icons.timelapse, 'Продолжительность жизни', '$years лет'),
      if (breed.temperament case final temperament?)
        (Icons.pets_outlined, 'Темперамент', temperament),
      if (breed.affection case final affection?)
        (Icons.favorite_border, 'Ласковость', '$affection из 5'),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('О породе')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            if (repository case final repository?) ...[
              BreedGallery(
                breed: breed,
                repository: repository,
                imageFor: imageFor,
              ),
              const SizedBox(height: 24),
            ] else if (image != null) ...[
              Align(
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * .55,
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: CatPhoto(provider: image, fit: BoxFit.contain),
                  ),
                ),
              ),
              const SizedBox(height: 24),
            ],
            Text(breed.name, style: theme.textTheme.headlineMedium),
            const SizedBox(height: 12),
            Text(
              breed.description ?? 'Описание недоступно',
              style: theme.textTheme.bodyLarge,
            ),
            const SizedBox(height: 24),
            Text('Характеристики', style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            if (traits.isEmpty) const Text('Характеристики недоступны'),
            for (final (icon, label, value) in traits)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(icon, color: theme.colorScheme.primary),
                title: Text(label),
                subtitle: Text(value),
              ),
          ],
        ),
      ),
    );
  }
}
