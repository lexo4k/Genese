import 'package:shared_preferences/shared_preferences.dart';

/// The viewer's local profile and preferences. TelaViva has no accounts and no
/// backend, so none of this ever leaves the browser it was set in.
class SettingsRepository {
  SettingsRepository(this._prefs);

  static const _nameKey = 'telaviva.profile.name.v1';
  static const _accentKey = 'telaviva.profile.accent.v1';
  static const _defaultSourceKey = 'telaviva.settings.defaultSource.v1';
  static const _lastPlaybackSourceNameKey = 'telaviva.settings.lastPlaybackSourceName.v1';
  static const _lastPlaybackQualityKey = 'telaviva.settings.lastPlaybackQuality.v1';
  static const _genresKey = 'telaviva.settings.genres.v1';

  final SharedPreferences _prefs;

  String loadName() => _prefs.getString(_nameKey) ?? '';

  /// The avatar accent as an ARGB int, or null when the viewer never picked
  /// one (the cubit then falls back to its default).
  int? loadAccent() => _prefs.getInt(_accentKey);

  /// The id of the preferred playback source, or null for "no preference".
  String? loadDefaultSource() => _prefs.getString(_defaultSourceKey);

  String? loadLastPlaybackSourceName() => _prefs.getString(_lastPlaybackSourceNameKey);
  String? loadLastPlaybackQuality() => _prefs.getString(_lastPlaybackQualityKey);

  Future<void> saveName(String name) => _prefs.setString(_nameKey, name);

  Future<void> saveAccent(int accent) => _prefs.setInt(_accentKey, accent);

  Future<void> saveDefaultSource(String? id) => id == null
      ? _prefs.remove(_defaultSourceKey)
      : _prefs.setString(_defaultSourceKey, id);

  Future<void> saveLastPlaybackSource({required String name, String? quality}) async {
    await _prefs.setString(_lastPlaybackSourceNameKey, name);
    if (quality == null || quality.isEmpty) {
      await _prefs.remove(_lastPlaybackQualityKey);
    } else {
      await _prefs.setString(_lastPlaybackQualityKey, quality);
    }
  }

  /// Favourite TMDB genre ids, used to bias the "Surprise me" pick.
  List<int> loadGenres() => (_prefs.getStringList(_genresKey) ?? const [])
      .map(int.tryParse)
      .whereType<int>()
      .toList();

  Future<void> saveGenres(List<int> ids) =>
      _prefs.setStringList(_genresKey, ids.map((e) => '$e').toList());
}
