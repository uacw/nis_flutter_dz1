typedef LifeSpan = ({int min, int? max});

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
  final LifeSpan? lifeSpan;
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
    final description = _text(value['description']);
    final tail = description == null
        ? null
        : _shiftedTraitTail.firstMatch(description);
    return Breed(
      id: id,
      name: name,
      image: image is Map ? imageUrl(image['url']) : null,
      referenceImageId: _text(value['reference_image_id']),
      description: tail == null
          ? description
          : description!.substring(0, tail.start + 1),
      origin: _text(value['origin']),
      lifeSpan: tail == null ? _parseLifeSpan(value['life_span']) : null,
      temperament: tail == null ? _text(value['temperament']) : null,
      affection: affection is int && affection >= 1 && affection <= 5
          ? affection
          : null,
    );
  }
}

const _rangeNumber = r'\d+(?:\.\d+)?';
const _csvRange = '$_rangeNumber\\s*[-–]\\s*$_rangeNumber';
final _shiftedTraitTail = RegExp(
  r'[.!?]\s*,\s*'
  '(?:$_csvRange\\s*,\\s*){8}(?:$_csvRange|Unknown)\$',
);
final _lifeSpanPattern = RegExp(r'^(\d+)(?:\s*[-–]\s*(\d+))?$');

LifeSpan? _parseLifeSpan(Object? value) {
  if (value is int) return value > 0 ? (min: value, max: null) : null;
  final match = _lifeSpanPattern.firstMatch(_text(value) ?? '');
  if (match == null) return null;
  final min = int.tryParse(match[1]!);
  if (min == null || min <= 0) return null;
  final upper = match[2];
  if (upper == null) return (min: min, max: null);
  final max = int.tryParse(upper);
  return max != null && max > min ? (min: min, max: max) : null;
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
