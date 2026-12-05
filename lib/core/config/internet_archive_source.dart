import 'package:dio/dio.dart';
import 'package:telaviva/core/config/stream_source.dart';
import 'package:telaviva/core/config/open_rights_license_policy.dart';
import 'package:telaviva/data/models/media_type.dart';

/// Discovers exact-title Internet Archive video items whose published metadata
/// declares CC0 1.0 or a Public Domain Mark. This includes individual TV
/// episodes; an episode is never reused as an entire series. Rights metadata
/// is uploader supplied and remains subject to item-level review.
class InternetArchiveSource {
  InternetArchiveSource._();

  static final Dio _dio = Dio(
    BaseOptions(
      baseUrl: 'https://archive.org',
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 12),
      headers: const {'accept': 'application/json'},
    ),
  );

  static Future<StreamSource?> find({
    required String title,
    required MediaType type,
  }) async {
    final all = await findAll(title: title, type: type);
    return all.firstOrNull;
  }

  /// Returns up to five independently playable matches. HTML embed pages are
  /// deliberately not returned as media sources: the native player needs a
  /// real media file URL, not an archive web page.
  static Future<List<StreamSource>> findAll({
    required String title,
    required MediaType type,
    List<String> alternateTitles = const [],
    int limit = 5,
  }) async {
    if (title.trim().isEmpty || limit < 1) return const [];

    final titleVariants = <String>{
      title.trim(),
      ...alternateTitles.map((value) => value.trim()).where((value) => value.isNotEmpty),
    }.where((value) => value.isNotEmpty).toList(growable: false);
    if (titleVariants.isEmpty) return const [];

    final wantedVariants = titleVariants.map(_normalize).toSet();
    final sources = <StreamSource>[];
    final seen = <String>{};

    // TMDB localizes the visible title. Archive.org commonly indexes the
    // original-language title, so query both instead of silently missing
    // otherwise playable films such as translated Brazilian releases.
    final queries = <String>[];
    for (final variant in titleVariants) {
      final safeTitle = _escape(variant);
      final wanted = _normalize(variant);
      final words = wanted.split(' ').where((word) => word.length > 1).toList();
      queries.add(
        'mediatype:movies AND title:"$safeTitle" AND '
        '(licenseurl:*publicdomain* OR licenseurl:*zero*)',
      );
      if (words.length > 1) {
        queries.add(
          'mediatype:movies AND ' +
          words.map((word) => 'title:$word').join(' AND ') +
          ' AND (licenseurl:*publicdomain* OR licenseurl:*zero*)',
        );
      }
    }

    for (final query in queries) {
      if (sources.length >= limit) break;
      try {
        final response = await _dio.get<Map<String, dynamic>>(
          '/advancedsearch.php',
          queryParameters: {
            'q': query,
            'fl[]': ['identifier', 'title', 'licenseurl', 'language'],
            'rows': 100,
            'sort[]': 'downloads desc',
            'page': 1,
            'output': 'json',
          },
        );
        final responseData = response.data?['response'];
        final docs = responseData is Map ? responseData['docs'] : null;
        if (docs is! List) continue;

        // Catalog language is a ranking hint, not proof of audio tracks.
        final rankedDocs = docs.whereType<Map<String, dynamic>>().toList()
          ..sort((a, b) => languageMetadataPriority(b['language'])
              .compareTo(languageMetadataPriority(a['language'])));

        for (final raw in rankedDocs) {
          if (sources.length >= limit) break;
          final identifier = raw['identifier'] as String? ?? '';
          final candidateTitle = raw['title'] as String? ?? '';
          final license = raw['licenseurl'];
          final permitted =
              OpenRightsLicensePolicy.isPublicDomainOrCc0(license);
          if (identifier.isEmpty ||
              !_matchesAnyTitle(candidateTitle, wantedVariants) ||
              isPromotionalAsset(candidateTitle) ||
              !permitted ||
              !seen.add(identifier)) {
            continue;
          }

          // Resolve a real media file, never an HTML item/embed page.
          final playableUrl = await _directVideoUrl(identifier);
          if (playableUrl == null) continue;

          final language = _languageLabel(raw['language']);
          sources.add(StreamSource(
            id: 'internet-archive-$identifier',
            name: 'Internet Archive · '
                '${candidateTitle.isEmpty ? identifier : candidateTitle}'
                '${language == null ? '' : ' · Idioma do registro: $language'}',
            movieTemplate: type == MediaType.movie ? playableUrl : '',
            tvTemplate: type == MediaType.tv ? playableUrl : '',
          ));
        }
      } on DioException {
        // Try the next query if this request is rate-limited or unavailable.
        continue;
      } on FormatException {
        continue;
      }
    }
    return sources;
  }

  static Future<String?> _directVideoUrl(String identifier) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/metadata/$identifier',
      );
      final files = response.data?['files'];
      if (files is! List) return null;

      final candidates = files.whereType<Map<String, dynamic>>().where((file) {
        final name = file['name']?.toString().toLowerCase() ?? '';
        final format = file['format']?.toString().toLowerCase() ?? '';
        final isVideoFile = const [
          '.mp4', '.m4v', '.webm', '.ogv', '.mov', '.mkv', '.avi', '.mpeg', '.mpg',
        ].any(name.endsWith);
        return isVideoFile &&
            !isPromotionalAsset(name) &&
            !isPromotionalAsset(format) &&
            !name.contains('thumb') &&
            !format.contains('thumbnail');
      }).toList();

      if (candidates.isEmpty) return null;
      // Prefer formats with broad browser support before considering size.
      // On Android, MediaKit can still decode the other formats when needed.
      int preference(Map<String, dynamic> file) {
        final name = file['name']?.toString().toLowerCase() ?? '';
        if (name.endsWith('.mp4') || name.endsWith('.m4v')) return 0;
        if (name.endsWith('.webm')) return 1;
        if (name.endsWith('.mov') || name.endsWith('.ogv')) return 2;
        return 3;
      }

      candidates.sort((a, b) {
        final byFormat = preference(a).compareTo(preference(b));
        if (byFormat != 0) return byFormat;
        final aSize = int.tryParse(a['size']?.toString() ?? '') ?? 0;
        final bSize = int.tryParse(b['size']?.toString() ?? '') ?? 0;
        return bSize.compareTo(aSize);
      });
      final filename = candidates.first['name']?.toString();
      if (filename == null || filename.isEmpty) return null;
      return Uri.https('archive.org', '/download/$identifier/$filename')
          .toString();
    } on DioException {
      return null;
    } on FormatException {
      return null;
    }
  }

  /// Reject promotional material so the feature film or full episode
  /// remains the only kind of asset offered by this adapter.
  static bool isPromotionalAsset(String value) => RegExp(
        r'(?:^|[\s._-])(trailer|teaser|promo|promotional|featurette|behind[ _-]?the[ _-]?scenes|interview|clip|preview|sample|excerpt)(?:$|[\\s._-])',
        caseSensitive: false,
      ).hasMatch(value);

  static String _escape(String value) =>
      value.trim().replaceAll(r'\\', ' ').replaceAll('"', r'\"');

  static bool _matchesAnyTitle(String candidate, Set<String> wantedTitles) {
    final normalized = _normalize(candidate);
    final withoutYear = normalized.replaceFirst(RegExp(r'\s+\d{4}$'), '');
    return wantedTitles.any((wanted) {
      if (normalized == wanted || withoutYear == wanted) return true;

      // Archive titles often append the release year and a transfer label,
      // e.g. "Night of the Living Dead (1968) - restored". Accept only a
      // year immediately after the exact requested title to avoid loose
      // substring matches against unrelated films.
      if (!normalized.startsWith('$wanted ')) return false;
      final suffix = normalized.substring(wanted.length + 1);
      if (RegExp(r'^\d{4}(?: |$)').hasMatch(suffix)) return true;

      // TV archive items often append the episode name after a precise
      // SxxExx identifier. Only allow this relaxed suffix for aliases that
      // contain that full identifier; ordinary movie title matching stays
      // strict.
      final isEpisodeAlias =
          RegExp(r'\bs\d{1,2}e\d{1,2}\b').hasMatch(wanted);
      return isEpisodeAlias && suffix.isNotEmpty;
    });
  }

  /// Item-level IA metadata only; actual audio tracks are detected by the player.
  static int languageMetadataPriority(Object? raw) {
    final value = (raw is List ? raw.whereType<String>().join(',') : raw?.toString() ?? '')
        .toLowerCase().replaceAll('_', '-');
    if (value.contains('pt-br') || value.contains('brazilian portuguese') ||
        value.contains('português brasileiro') || value.contains('portugues brasileiro')) return 300;
    if (value == 'pt' || value == 'por' || value.contains('portuguese') ||
        value.contains('português') || value.contains('portugues')) return 200;
    return 0;
  }

  static String? _languageLabel(Object? raw) {
    final value = raw is List
        ? raw.whereType<String>().join(', ')
        : raw?.toString() ?? '';
    final language = value.split(',').first.trim().toLowerCase();
    if (language.isEmpty) return null;
    const labels = <String, String>{
      'pt': 'Português',
      'por': 'Português',
      'pt-br': 'Português (Brasil)',
      'pt_br': 'Português (Brasil)',
      'portuguese': 'Português',
      'brazilian portuguese': 'Português (Brasil)',
      'en': 'Inglês',
      'eng': 'Inglês',
      'english': 'Inglês',
      'es': 'Espanhol',
      'spa': 'Espanhol',
      'spanish': 'Espanhol',
      'fr': 'Francês',
      'fra': 'Francês',
      'french': 'Francês',
      'de': 'Alemão',
      'deu': 'Alemão',
      'german': 'Alemão',
      'it': 'Italiano',
      'ita': 'Italiano',
      'ja': 'Japonês',
      'jpn': 'Japonês',
      'ru': 'Russo',
      'rus': 'Russo',
    };
    return labels[language] ?? value;
  }

  static String _normalize(String value) {
    var normalized = value.toLowerCase();
    const replacements = {
      'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a',
      'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e',
      'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i',
      'ó': 'o', 'ò': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o',
      'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u',
      'ç': 'c', 'ñ': 'n',
    };
    for (final entry in replacements.entries) {
      normalized = normalized.replaceAll(entry.key, entry.value);
    }
    return normalized.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
  }
}
