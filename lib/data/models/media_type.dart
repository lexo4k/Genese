enum MediaType {
  movie('movie', 'Filme'),
  tv('tv', 'Série'),
  person('person', 'Pessoa');

  const MediaType(this.wire, this.label);

  final String wire;
  final String label;

  static MediaType fromWire(String? value) => switch (value) {
    'tv' => MediaType.tv,
    'person' => MediaType.person,
    _ => MediaType.movie,
  };
}
