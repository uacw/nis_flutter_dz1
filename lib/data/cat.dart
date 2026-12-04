class Breed {
  const Breed({
    required this.id,
    required this.name,
    this.description,
    this.origin,
    this.lifeSpan,
    this.temperament,
    this.affection,
  });

  final String id;
  final String name;
  final String? description;
  final String? origin;
  final String? lifeSpan;
  final String? temperament;
  final int? affection;

  static Breed? parse(Object? value) {
    if (value is! Map<String, dynamic>) return null;
    final id = _text(value['id']);
    final name = _text(value['name']);
    if (id == null || name == null) return null;
    final affection = value['affection_level'];
    return Breed(
      id: id,
      name: name,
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
    final photo = Uri.tryParse(_text(value['url']) ?? '');
    final breeds = value['breeds'];
    if (id == null ||
        photo == null ||
        photo.scheme != 'https' ||
        photo.host.isEmpty ||
        breeds is! List) {
      return null;
    }

    for (final candidate in breeds) {
      final breed = Breed.parse(candidate);
      if (breed != null) return Cat(id: id, photo: photo, breed: breed);
    }
    return null;
  }
}

String? _text(Object? value) {
  if (value is! String) return null;
  final text = value.trim();
  return text.isEmpty ? null : text;
}
