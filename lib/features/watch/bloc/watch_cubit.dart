import 'dart:async';

import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:telaviva/core/config/internet_archive_source.dart';
import 'package:telaviva/core/config/library_of_congress_source.dart';
import 'package:telaviva/core/config/nasa_video_source.dart';
import 'package:telaviva/core/config/openverse_video_source.dart';
import 'package:telaviva/core/config/peertube_video_source.dart';
import 'package:telaviva/core/config/stream_source.dart';
import 'package:telaviva/core/config/wikimedia_commons_source.dart';
import 'package:telaviva/core/network/api_exception.dart';
import 'package:telaviva/data/models/media_detail.dart';
import 'package:telaviva/data/models/media_type.dart';
import 'package:telaviva/data/models/season.dart';
import 'package:telaviva/data/repositories/tmdb_repository.dart';

enum WatchStatus { loading, ready, failure }
enum PlaybackKind { source, trailer, nothing }

typedef WatchSourceDiscovery = Future<List<StreamSource>> Function(
  String title,
  MediaType type,
  List<String> alternateTitles,
);

class WatchState extends Equatable {
  WatchState({
    this.status = WatchStatus.loading,
    this.detail,
    this.sourceIndex = 0,
    this.season,
    this.episode,
    this.error,
    this.requestedKind,
    this.sourcesExhausted = false,
    this.isDiscoveringSources = false,
    this.failedSourceIds = const {},
    List<StreamSource>? sources,
  }) : sources = sources ?? StreamSources.all;

  final WatchStatus status;
  final MediaDetail? detail;
  final int sourceIndex;
  final int? season;
  final int? episode;
  final String? error;
  final PlaybackKind? requestedKind;
  final bool sourcesExhausted;
  final bool isDiscoveringSources;
  final Set<String> failedSourceIds;
  final List<StreamSource> sources;

  StreamSource? get activeSource =>
      sources.isEmpty ? null : sources[sourceIndex % sources.length];
  bool get hasTrailer => detail?.trailer != null;

  String? get sourceUrl {
    final media = detail;
    final source = activeSource;
    if (media == null || source == null) return null;
    return media.type == MediaType.movie
        ? source.movieUrl(media.id)
        : source.episodeUrl(media.id, season ?? 1, episode ?? 1);
  }

  PlaybackKind get kind {
    if (sourcesExhausted && requestedKind != PlaybackKind.trailer) {
      return PlaybackKind.nothing;
    }
    if (requestedKind == PlaybackKind.trailer) {
      return hasTrailer ? PlaybackKind.trailer : PlaybackKind.nothing;
    }
    return sourceUrl != null ? PlaybackKind.source : PlaybackKind.nothing;
  }

  String? get playbackUrl => switch (kind) {
    PlaybackKind.source => sourceUrl,
    PlaybackKind.trailer => detail?.trailer?.embedUrl,
    PlaybackKind.nothing => null,
  };
  bool get hasNoSourceConfigured => sources.isEmpty;

  String? get episodeLabel {
    if (detail?.type != MediaType.tv || season == null || episode == null) {
      return null;
    }
    return 'S${season.toString().padLeft(2, '0')} · '
        'E${episode.toString().padLeft(2, '0')}';
  }

  WatchState copyWith({
    WatchStatus? status,
    MediaDetail? detail,
    int? sourceIndex,
    int? season,
    int? episode,
    String? error,
    PlaybackKind? Function()? requestedKind,
    List<StreamSource>? sources,
    bool? sourcesExhausted,
    bool? isDiscoveringSources,
    Set<String>? failedSourceIds,
  }) => WatchState(
    sources: sources ?? this.sources,
    status: status ?? this.status,
    detail: detail ?? this.detail,
    sourceIndex: sourceIndex ?? this.sourceIndex,
    season: season ?? this.season,
    episode: episode ?? this.episode,
    error: error,
    requestedKind: requestedKind == null ? this.requestedKind : requestedKind(),
    sourcesExhausted: sourcesExhausted ?? this.sourcesExhausted,
    isDiscoveringSources: isDiscoveringSources ?? this.isDiscoveringSources,
    failedSourceIds: failedSourceIds ?? this.failedSourceIds,
  );

  @override
  List<Object?> get props =>
      [status, detail, sourceIndex, season, episode, error, requestedKind, sourcesExhausted, isDiscoveringSources, failedSourceIds, sources];
}

class WatchCubit extends Cubit<WatchState> {
  WatchCubit({
    required this._repository,
    required this.type,
    required this.id,
    int? season,
    int? episode,
    bool trailer = false,
    String? preferredSourceId,
    this.discoverExternalSources = true,
    this.sourceDiscovery,
  }) : super(WatchState(
          season: season,
          episode: episode,
          requestedKind: trailer ? PlaybackKind.trailer : null,
          sourceIndex: _indexForPreferred(preferredSourceId),
        ));

  static int _indexForPreferred(String? id) {
    if (id == null) return 0;
    final index = StreamSources.all.indexWhere((s) => s.id == id);
    return index < 0 ? 0 : index;
  }

  final Set<String> _failedSourceIds = {};
  bool _hasManualSourceSelection = false;

  final TmdbRepository _repository;
  final MediaType type;
  final int id;
  final bool discoverExternalSources;
  final WatchSourceDiscovery? sourceDiscovery;

  Future<void> load() async {
    _failedSourceIds.clear();
    _hasManualSourceSelection = false;
    emit(state.copyWith(status: WatchStatus.loading, sourcesExhausted: false, isDiscoveringSources: false, failedSourceIds: const {}));
    try {
      final detail = await _repository.detail(type, id);
      if (isClosed) return;
      final selectedSeason = state.season ??
          detail.seasons.where((s) => s.seasonNumber > 0).firstOrNull?.seasonNumber ??
          1;
      final selectedEpisode = state.episode ?? 1;
      // Never wait for the optional first-party origin before mounting the
      // configured provider. A sleeping media server used to delay MyEmbed
      // playback by up to nine seconds on every title.
      final preferredSourceId = state.activeSource?.id;
      final sources = state.sources.where((source) {
        if (source.isPromotional || source.id == 'telaviva-origin') return false;
        return type == MediaType.movie
            ? source.movieUrl(detail.id) != null
            : source.episodeUrl(detail.id, selectedSeason, selectedEpisode) != null;
      }).toList();
      var sourceIndex = sources.indexWhere(
        (source) => source.id == preferredSourceId,
      );
      if (sourceIndex < 0) sourceIndex = 0;

      // Show the title and mount the player immediately. Source discovery is
      // independent network work and must not hold the watch screen hostage.
      emit(state.copyWith(
        status: WatchStatus.ready,
        detail: detail,
        sources: sources,
        sourceIndex: sourceIndex,
        season: type == MediaType.tv ? selectedSeason : null,
        episode: type == MediaType.tv ? selectedEpisode : null,
        sourcesExhausted: false,
        isDiscoveringSources: true,
      ));

      // Keep the already-configured fallback player available immediately.
      // Partner and first-party checks may promote a confirmed source during
      // the four-second window, but a slow origin must not leave a blank stage.
      _addMyEmbedFallbackIfNeeded();

      // Discovery results are merged into the active watch state as soon as
      // each provider group finishes. A late result can recover from an
      // initial empty-origin 404 without requiring the viewer to reopen the
      // title.
      var preflightWindowOpen = true;
      unawaited(Future<void>.delayed(const Duration(seconds: 4), () {
        preflightWindowOpen = false;
      }));
      unawaited(_addFirstPartySourceIfAvailable(
        detail: detail,
        season: type == MediaType.tv ? selectedSeason : null,
        episode: type == MediaType.tv ? selectedEpisode : null,
        canAutoSelect: () => preflightWindowOpen,
      ));
      if (discoverExternalSources) {
        unawaited(_discoverForCurrentTitle(
          detail: detail,
          season: type == MediaType.tv ? selectedSeason : null,
          episode: type == MediaType.tv ? selectedEpisode : null,
          canAutoSelect: () => preflightWindowOpen,
        ));
      }
    } on Object catch (error) {
      if (isClosed) return;
      emit(state.copyWith(status: WatchStatus.failure, error: ApiException.from(error).message));
    }
  }

  Future<void> _addFirstPartySourceIfAvailable({
    required MediaDetail detail,
    int? season,
    int? episode,
    bool Function()? canAutoSelect,
  }) async {
    bool isCurrentTitle() =>
        !isClosed &&
        state.detail?.id == detail.id &&
        state.detail?.type == type &&
        state.season == season &&
        state.episode == episode;

    Future<bool> checkFirstPartyAsset() async {
      try {
        return await _repository.hasPlayableFirstPartyAsset(
          type: type,
          tmdbId: detail.id,
          season: season,
          episode: episode,
        );
      } on Object {
        return false;
      }
    }

    // Start the first-party availability check independently. A sleeping
    // origin must not hold back already-authorized partner sources.
    final firstPartyFuture = checkFirstPartyAsset();
    try {
      final partnerResults = await Future.wait([
        _repository.partnerPlaybackSources(
          type: type,
          tmdbId: detail.id,
          season: season,
          episode: episode,
        ),
        _repository.streamBetterAudioSources(
          type: type,
          tmdbId: detail.id,
          season: season,
          episode: episode,
        ),
      ]);
      if (!isCurrentTitle()) return;

      final partnerSources = partnerResults[0] as List<StreamSource>;
      final audioSources = partnerResults[1] as List<StreamSource>;
      final sources = [...state.sources];
      sources.addAll(partnerSources.where(
        (candidate) => !sources.any((item) => item.id == candidate.id),
      ));
      sources.addAll(audioSources.where(
        (candidate) => !sources.any((item) => item.id == candidate.id),
      ));

      if (sources.length > state.sources.length) {
        final current = state.activeSource;
        final dubbedIndex = sources.indexWhere(
          (item) => item.id == 'streambetter-audio-dublado',
        );
        final partnerIndex = sources.indexWhere(
          (item) => item.id.startsWith('partner-'),
        );
        // Discovery may add better candidates, but must never interrupt a
        // source that is already selected and playing. Automatic promotion is
        // allowed only before a source exists or after the current one failed.
        final shouldSelect = !_hasManualSourceSelection &&
            (canAutoSelect?.call() ?? true) &&
            (state.sourcesExhausted ||
                current == null ||
                _failedSourceIds.contains(current.id));
        final preferredIndex =
            dubbedIndex >= 0 ? dubbedIndex : partnerIndex;
        final retainedIndex = current == null
            ? state.sourceIndex
            : sources.indexWhere((item) => item.id == current.id);
        emit(state.copyWith(
          sources: sources,
          sourceIndex: shouldSelect && preferredIndex >= 0
              ? preferredIndex
              : (retainedIndex >= 0 ? retainedIndex : state.sourceIndex),
          sourcesExhausted: false,
        ));
      }

      // Once partner choices are available, the first-party check can finish
      // independently. If it is verified, promote it unless the viewer has
      // explicitly chosen another player.
      final available = await firstPartyFuture;
      if (!isCurrentTitle()) return;
      if (!available) {
        _addMyEmbedFallbackIfNeeded();
        return;
      }
      final originSource = StreamSources.all
          .where((source) => source.id == 'telaviva-origin')
          .firstOrNull;
      if (originSource == null ||
          state.sources.any((item) => item.id == originSource.id)) {
        return;
      }
      final current = state.activeSource;
      final merged = [originSource, ...state.sources];
      final retainedIndex = current == null
          ? state.sourceIndex
          : merged.indexWhere((item) => item.id == current.id);
      // A verified origin is a candidate, not a reason to interrupt a
      // healthy partner/embed session. Promote it only when there is no
      // current source or the current source has actually failed.
      final shouldSelectOrigin = !_hasManualSourceSelection &&
          (canAutoSelect?.call() ?? true) &&
          (current == null ||
              _failedSourceIds.contains(current.id) ||
              state.sourcesExhausted);
      emit(state.copyWith(
        sources: merged,
        sourceIndex: shouldSelectOrigin
            ? 0
            : (retainedIndex >= 0 ? retainedIndex : state.sourceIndex),
        sourcesExhausted: false,
      ));
    } on Object {
      // A partner API outage must not suppress the configured fallback.
      // The first-party probe already converts transport failures to false.
      final available = await firstPartyFuture;
      if (!available && isCurrentTitle()) {
        _addMyEmbedFallbackIfNeeded();
      }
    }
  }

  void _addMyEmbedFallbackIfNeeded() {
    // Keep deterministic/unit-test and restricted playback modes free of
    // third-party pages. Production discovery mode may append MyEmbed only
    // after the verified first-party and partner checks have completed.
    if (!discoverExternalSources || isClosed ||
        state.sources.any((source) => source.id == 'myembed')) {
      return;
    }
    final fallback = StreamSource(
      id: 'myembed',
      name: 'TelaViva Player',
      movieTemplate: 'https://myembed.biz/filme/{tmdbId}',
      tvTemplate: 'https://myembed.biz/serie/{tmdbId}/{season}/{episode}',
    );
    final hasUrl = type == MediaType.movie
        ? fallback.movieUrl(id) != null
        : fallback.episodeUrl(id, state.season ?? 1, state.episode ?? 1) != null;
    if (!hasUrl) return;
    final currentId = state.activeSource?.id;
    final merged = [...state.sources, fallback];
    final retainedIndex = currentId == null
        ? merged.length - 1
        : merged.indexWhere((source) => source.id == currentId);
    emit(state.copyWith(
      sources: merged,
      sourceIndex: retainedIndex < 0 ? merged.length - 1 : retainedIndex,
      sourcesExhausted: false,
    ));
  }

  Future<void> _discoverForCurrentTitle({
    required MediaDetail detail,
    int? season,
    int? episode,
    bool Function()? canAutoSelect,
  }) async {
    final aliases = <String>[detail.originalTitle, ...detail.alternateTitles];
    var searchTitle = detail.title;
    if (type == MediaType.tv && season != null && episode != null) {
      final episodes = await _safeEpisodes(season);
      if (isClosed ||
          state.detail?.id != detail.id ||
          state.season != season ||
          state.episode != episode) {
        return;
      }
      final selected = episodes
          .where((item) => item.episodeNumber == episode)
          .firstOrNull;
      final episodeCode =
          'S${season.toString().padLeft(2, '0')}'
          'E${episode.toString().padLeft(2, '0')}';
      searchTitle = selected?.name ?? '${detail.title} $episodeCode';
      aliases.addAll([
        '${detail.title} $episodeCode',
        if (detail.originalTitle != detail.title)
          '${detail.originalTitle} $episodeCode',
        ...detail.alternateTitles.map((title) => '$title $episodeCode'),
      ]);
    }

    final discovered = sourceDiscovery == null
        ? await _discoverSources(
            title: searchTitle,
            type: type,
            alternateTitles: aliases,
          )
        : await sourceDiscovery!(searchTitle, type, aliases);
    if (isClosed ||
        state.detail?.id != detail.id ||
        state.detail?.type != type ||
        state.season != season ||
        state.episode != episode) {
      return;
    }
    if (discovered.isEmpty) {
      emit(state.copyWith(isDiscoveringSources: false));
      return;
    }

    final merged = _mergeSources(discovered, state.sources);
    final current = state.activeSource;
    // A late direct-media match must replace the legacy embed fallback.
    // Never override a source the viewer explicitly selected.
    // Late discovery must not replace a source the viewer is already using.
    // Keep new candidates for explicit selection or recovery after a failure.
    final shouldPreferDiscovered = !_hasManualSourceSelection &&
        (canAutoSelect?.call() ?? true) &&
        (current == null || _failedSourceIds.contains(current.id));
    final discoveredIndex = merged.indexWhere(
      (source) => source.id == discovered.first.id,
    );
    final currentIndex = current == null
        ? -1
        : merged.indexWhere((source) => source.id == current.id);
    emit(state.copyWith(
      sources: merged,
      sourceIndex: shouldPreferDiscovered && discoveredIndex >= 0
          ? discoveredIndex
          : (currentIndex >= 0 ? currentIndex : 0),
      sourcesExhausted: false,
      isDiscoveringSources: false,
    ));
  }

  Future<T> _ignoreSourceFailure<T>(
    Future<T> Function() request,
    T fallback,
  ) async {
    try {
      return await request().timeout(const Duration(seconds: 14));
    } on Object {
      return fallback;
    }
  }

  Future<List<StreamSource>> _discoverSources({
    required String title,
    required MediaType type,
    List<String> alternateTitles = const [],
  }) async {
    // Public archives may contain independently licensed TV episodes as
    // well as films. Wikimedia and LOC are film-only adapters; Internet
    // Archive is queried for the exact episode title when watching a series.
    // A single offline or rate-limited archive must never prevent other
    // eligible providers from returning a playable source.
    final results = await Future.wait<Object?>([
      if (type == MediaType.movie) ...[
        _ignoreSourceFailure<StreamSource?>(
          () => WikimediaCommonsSource.find(
            title: title,
            type: type,
            alternateTitles: alternateTitles,
          ),
          null,
        ),
        _ignoreSourceFailure<StreamSource?>(
          () => LibraryOfCongressSource.find(title: title, type: type),
          null,
        ),
        _ignoreSourceFailure<StreamSource?>(
          () => NasaVideoSource.find(title: title, type: type),
          null,
        ),
      ],
      _ignoreSourceFailure<List<StreamSource>>(
        () => OpenverseVideoSource.findAll(
          title: title,
          type: type,
          alternateTitles: alternateTitles,
        ),
        const [],
      ),
      _ignoreSourceFailure<List<StreamSource>>(
        () => PeerTubeVideoSource.findAll(
          title: title,
          type: type,
          alternateTitles: alternateTitles,
        ),
        const [],
      ),
      _ignoreSourceFailure<List<StreamSource>>(
        () => InternetArchiveSource.findAll(
          title: title,
          type: type,
          alternateTitles: alternateTitles,
        ),
        const [],
      ),
    ]);
    final offset = type == MediaType.movie ? 3 : 0;
    return [
      if (type == MediaType.movie && results[0] is StreamSource)
        results[0]! as StreamSource,
      if (type == MediaType.movie && results[1] is StreamSource)
        results[1]! as StreamSource,
      if (type == MediaType.movie && results[2] is StreamSource)
        results[2]! as StreamSource,
      if (results[offset] is List<StreamSource>)
        ...results[offset]! as List<StreamSource>,
      if (results[offset + 1] is List<StreamSource>)
        ...results[offset + 1]! as List<StreamSource>,
      if (results[offset + 2] is List<StreamSource>)
        ...results[offset + 2]! as List<StreamSource>,
    ];
  }

  List<StreamSource> _mergeSources(
    List<StreamSource> current,
    List<StreamSource> discovered,
  ) {
    final ids = current.map((source) => source.id).toSet();
    return [...current, ...discovered.where((source) => ids.add(source.id))];
  }

  Future<List<Episode>> _safeEpisodes(int season) async {
    try {
      return await _repository.episodes(id, season);
    } on Object {
      return const [];
    }
  }

  void selectSource(int index) {
    _hasManualSourceSelection = true;
    _failedSourceIds.clear();
    emit(state.copyWith(
      sourceIndex: index,
      requestedKind: () => PlaybackKind.source,
      sourcesExhausted: false,
      failedSourceIds: const {},
    ));
  }

  /// Automatically advances to the next not-yet-failed source after a player
  /// error. Each candidate is attempted at most once per title/episode.
  void tryNextSource() {
    final current = state.activeSource;
    if (current != null) _failedSourceIds.add(current.id);
    final nextIndex = state.sources.indexWhere(
      (source) => !_failedSourceIds.contains(source.id),
    );
    if (nextIndex >= 0) {
      emit(state.copyWith(
        sourceIndex: nextIndex,
        requestedKind: () => PlaybackKind.source,
        sourcesExhausted: false,
        failedSourceIds: Set<String>.unmodifiable(_failedSourceIds),
      ));
    } else {
      // Do not leave the failed source mounted after every candidate failed.
      emit(state.copyWith(sourcesExhausted: true, failedSourceIds: Set<String>.unmodifiable(_failedSourceIds)));
    }
  }

  void selectTrailer() =>
      emit(state.copyWith(requestedKind: () => PlaybackKind.trailer));

  Future<void> selectEpisode(Episode episode) async {
    final detail = state.detail;
    final previousSourceId = state.activeSource?.id;
    if (isClosed || state.detail?.id != detail?.id) return;
    // Switch the episode immediately. Availability checks for the optional
    // origin happen in the background so a sleeping server cannot stall the
    // episode selector.
    final retainedSources = state.sources
        .where((source) =>
            source.id != 'telaviva-origin' &&
            !source.id.startsWith('internet-archive-') &&
            !source.id.startsWith('wikimedia-commons-') &&
            !source.id.startsWith('loc-national-screening-room-') &&
            !source.id.startsWith('nasa-video-') &&
            !source.id.startsWith('openverse-video-') &&
            !source.id.startsWith('peertube-'))
        .toList();
    final retainedIndex = retainedSources.indexWhere(
      (source) => source.id == previousSourceId,
    );
    _failedSourceIds.clear();
    _hasManualSourceSelection = false;
    emit(state.copyWith(
      season: episode.seasonNumber,
      episode: episode.episodeNumber,
      sources: retainedSources,
      sourceIndex: retainedIndex < 0 ? 0 : retainedIndex,
      sourcesExhausted: false,
      isDiscoveringSources: detail != null && type == MediaType.tv,
    ));
    if (detail == null || type != MediaType.tv) return;
    _addMyEmbedFallbackIfNeeded();
    var preflightWindowOpen = true;
    unawaited(Future<void>.delayed(const Duration(seconds: 4), () {
      preflightWindowOpen = false;
    }));
    unawaited(_addFirstPartySourceIfAvailable(
      detail: detail,
      season: episode.seasonNumber,
      episode: episode.episodeNumber,
      canAutoSelect: () => preflightWindowOpen,
    ));
    final episodeCode =
        'S${episode.seasonNumber.toString().padLeft(2, '0')}'
        'E${episode.episodeNumber.toString().padLeft(2, '0')}';
    final discovered = await _discoverSources(
      title: episode.name,
      type: MediaType.tv,
      alternateTitles: [
        '${detail.title} $episodeCode',
        if (detail.originalTitle != detail.title)
          '${detail.originalTitle} $episodeCode',
        ...detail.alternateTitles.map((title) => '$title $episodeCode'),
      ],
    );
    // Ignore late results from an episode the viewer has already left.
    if (isClosed ||
        state.detail?.id != detail.id ||
        state.season != episode.seasonNumber ||
        state.episode != episode.episodeNumber) {
      return;
    }
    if (discovered.isEmpty) {
      emit(state.copyWith(isDiscoveringSources: false));
      return;
    }
    final merged = _mergeSources(state.sources, discovered);
    final current = state.activeSource;
    final nextSource = discovered.first;
    final index = merged.indexWhere((source) => source.id == nextSource.id);
    final shouldAutoSelect = preflightWindowOpen &&
        !_hasManualSourceSelection &&
        (current == null ||
            current.id == 'myembed' ||
            _failedSourceIds.contains(current.id));
    final mergedRetainedIndex = current == null
        ? state.sourceIndex
        : merged.indexWhere((source) => source.id == current.id);
    emit(state.copyWith(
      sources: merged,
      sourceIndex: shouldAutoSelect && index >= 0
          ? index
          : (mergedRetainedIndex >= 0 ? mergedRetainedIndex : state.sourceIndex),
      requestedKind: shouldAutoSelect && index >= 0
          ? () => PlaybackKind.source
          : null,
      isDiscoveringSources: false,
    ));
  }
}
