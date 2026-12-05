class Breed {
  const Breed({
    required this.id,
    required this.name,
    this.description,
    this.origin,
    this.lifeSpan,
    this.temperament,
    this.affection,
    this.image,
    this.referenceImageId,
  });

  final String id;
  final String name;
  final String? description;
  final String? origin;
  final String? lifeSpan;
  final String? temperament;
  final int? affection;
  final Uri? image;
  final String? referenceImageId;

  static Breed? parse(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    final id = _text(value['id']);
    final name = _text(value['name']);
    if (id == null || name == null) return null;
    final affection = value['affection_level'];
    final image = value['image'];
    return Breed(
      id: id,
      name: name,
      image: image is Map ? imageUrl(image['url']) : null,
      referenceImageId: _text(value['reference_image_id']),
      description: _text(value['description']),
      origin: _text(value['origin']),
      lifeSpan: _text(value['life_span']),
      temperament: _text(value['temperament']),
      affection: affection is int && affection >= 1 && affection <= 5
          ? affection
          : null,
    );
  }
}

class Cat {
  const Cat({required this.id, required this.photo, required this.breed});

  final String id;
  final Uri photo;
  final Breed breed;

  static Cat? parse(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    final id = _text(value['id']);
    final photo = imageUrl(value['url']);
    final breeds = value['breeds'];
    if (id == null || photo == null || breeds is! List) {
      return null;
    }

    for (final candidate in breeds) {
      final breed = Breed.parse(candidate);
      if (breed != null) return Cat(id: id, photo: photo, breed: breed);
    }
    return null;
  }
}

class BreedPhoto {
  const BreedPhoto({required this.id, required this.url});

  final String id;
  final Uri url;

  static BreedPhoto? parse(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    final id = _text(value['id']);
    final url = imageUrl(value['url']);
    return id == null || url == null ? null : BreedPhoto(id: id, url: url);
  }
}

String? _text(Object? value) {
  if (value is! String) return null;
  final text = value.trim();
  return text.isEmpty ? null : text;
}

Uri? imageUrl(Object? value) {
  final uri = Uri.tryParse(_text(value) ?? '');
  return uri != null &&
          uri.scheme == 'https' &&
          uri.host.isNotEmpty &&
          uri.userInfo.isEmpty
      ? uri
      : null;
}
