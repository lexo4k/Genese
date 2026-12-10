/// Build-time configuration.
abstract final class AppConfig {
  /// TMDB v4 read access token (JWT).
  static const tmdbReadToken = String.fromEnvironment(
    'TMDB_API_READ_ACCESS_TOKEN',
  );

  /// TMDB v3 API key.
  static const tmdbApiKey = String.fromEnvironment('TMDB_API_KEY');

  static bool get hasV4ReadToken =>
      tmdbReadToken.isNotEmpty && tmdbReadToken.split('.').length == 3;

  static String get effectiveTmdbApiKey {
    if (tmdbApiKey.isNotEmpty) return tmdbApiKey;
    return hasV4ReadToken ? '' : tmdbReadToken;
  }

  static String get effectiveTmdbReadToken =>
      hasV4ReadToken ? tmdbReadToken : '';

  static const omdbApiKey = String.fromEnvironment('OMDB_API_KEY');
  static const theTvDbApiKey = String.fromEnvironment('THETVDB_API_KEY');
  static const streamSourcesJson = String.fromEnvironment('TELAVIVA_SOURCES');

  /// Public Supabase project URL and publishable/legacy anon key.
  /// These are intended for client use; privileged keys stay server-side.
  static const supabaseUrl = 'https://yyktbudzdjkjgcrtbeid.supabase.co';
  static const supabaseAnonKey = 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Inl5a3RidWR6ZGpramdjcnRiZWlkIiwicm9sZSI6ImFub24iLCJpYXQiOjE3NjM0ODYzMTYsImV4cCI6MjA3OTA2MjMxNn0.ptpAUdScU_WB-iJXGBx2J-ro-Au6EnueHxyTZrntrMk';

  static const mediaSourceBaseUrl = String.fromEnvironment(
    'TELAVIVA_MEDIA_SOURCE_URL',
    defaultValue: 'https://telaviva-media-source.onrender.com',
  );

  static const tmdbBaseUrl = 'https://api.themoviedb.org/3';
  static const tmdbImageBaseUrl = 'https://image.tmdb.org/t/p';

  static bool get hasTmdbCredentials =>
      effectiveTmdbReadToken.isNotEmpty || effectiveTmdbApiKey.isNotEmpty;

  static const tmdbAttribution =
      'Este produto utiliza a API do TMDB, mas não é endossado nem certificado pelo TMDB.';

  static const purposeNotice =
      'O TelaViva é um aplicativo multiplataforma de descoberta de filmes e séries, desenvolvido com Flutter para web, iOS e Android.';
}
