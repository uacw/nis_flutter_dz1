import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../data/cat.dart';
import '../data/cat_repository.dart';
import '../gallery/breed_gallery.dart';
import 'cat_photo.dart';

class BreedDetails extends StatelessWidget {
  const BreedDetails({
    super.key,
    required this.breed,
    required this.repository,
    this.initialPhoto,
    this.imageFor = catImage,
  });

  final Breed breed;
  final CatRepository repository;
  final BreedPhoto? initialPhoto;
  final CatImageBuilder imageFor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final traits = <(IconData, String, String)>[
      if (breed.origin case final origin?)
        (Icons.public, 'Происхождение', origin),
      if (breed.lifeSpan case final years?)
        (Icons.timelapse, 'Продолжительность жизни', _formatLifeSpan(years)),
      if (breed.temperament case final temperament?)
        (Icons.pets_outlined, 'Темперамент', temperament),
      if (breed.affection case final affection?)
        (Icons.favorite_border, 'Ласковость', '$affection из 5'),
    ];

    return Scaffold(
      appBar: AppBar(title: const Text('О породе')),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, viewport) => Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  Align(
                    child: SizedBox(
                      width: math.max(0, viewport.maxHeight - 8),
                      child: BreedGallery(
                        breed: breed,
                        repository: repository,
                        imageFor: imageFor,
                        initialPhoto: initialPhoto,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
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
          ),
        ),
      ),
    );
  }
}

String _formatLifeSpan(LifeSpan years) {
  final upper = years.max ?? years.min;
  final unit = switch ((upper % 100, upper % 10)) {
    (>= 11 && <= 14, _) => 'лет',
    (_, 1) => 'год',
    (_, >= 2 && <= 4) => 'года',
    _ => 'лет',
  };
  return years.max == null ? '${years.min} $unit' : '${years.min}–$upper $unit';
}
