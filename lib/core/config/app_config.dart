/// Build-time configuration.
abstract final class AppConfig {
  /// TMDB v4 read access token (JWT).
  static const tmdbReadToken = String.fromEnvironment(
    'TMDB_API_READ_ACCESS_TOKEN',
  );

  /// TMDB v3 API key.
  static const tmdbApiKey = String.fromEnvironment('TMDB_API_KEY');

  /// A v4 read token is a JWT with three dot-separated sections. If a user
  /// pasted a v3 API key into the read-token secret, route it as api_key
  /// instead of incorrectly sending it as a Bearer token.
  static bool get hasV4ReadToken =>
      tmdbReadToken.isNotEmpty && tmdbReadToken.split('.').length == 3;

  static String get effectiveTmdbApiKey {
    if (tmdbApiKey.isNotEmpty) return tmdbApiKey;
    return hasV4ReadToken ? '' : tmdbReadToken;
  }

  static String get effectiveTmdbReadToken =>
      hasV4ReadToken ? tmdbReadToken : '';

  /// Optional metadata provider credentials. TVmaze is public and needs no key.
  static const omdbApiKey = String.fromEnvironment('OMDB_API_KEY');
  static const theTvDbApiKey = String.fromEnvironment('THETVDB_API_KEY');

  /// JSON array describing licensed playback sources supplied at build time.
  static const streamSourcesJson = String.fromEnvironment('TELAVIVA_SOURCES');

  /// Public base URL of the self-hosted TelaViva media origin.
  static const mediaSourceBaseUrl = String.fromEnvironment('TELAVIVA_MEDIA_SOURCE_URL');

  static const tmdbBaseUrl = 'https://api.themoviedb.org/3';
  static const tmdbImageBaseUrl = 'https://image.tmdb.org/t/p';

  static bool get hasTmdbCredentials =>
      effectiveTmdbReadToken.isNotEmpty || effectiveTmdbApiKey.isNotEmpty;

  static const repositoryUrl = 'https://github.com/lexo4k/Genese';
  static const authorUrl = 'https://github.com/iamnabink';
  static const authorName = 'Nabraj Khadka';
  static const authorHandle = 'iamnabink';

  static const inspiredByName = 'Nimisha Bohara';
  static const inspiredByUrl =
      'https://www.linkedin.com/in/ar-nimisha-bohara-5a13731a5/';

  static const tmdbAttribution =
      'This product uses the TMDB API but is not endorsed or certified by TMDB.';

  static const purposeNotice =
      'O TelaViva é um aplicativo multiplataforma de descoberta de filmes e séries, desenvolvido com Flutter para web, iOS e Android.';
}
