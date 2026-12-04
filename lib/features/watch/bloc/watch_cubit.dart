import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:telaviva/core/config/internet_archive_source.dart';
import 'package:telaviva/core/config/stream_source.dart';
import 'package:telaviva/core/network/api_exception.dart';
import 'package:telaviva/data/models/media_detail.dart';
import 'package:telaviva/data/models/media_type.dart';
import 'package:telaviva/data/models/season.dart';
import 'package:telaviva/data/repositories/tmdb_repository.dart';

enum WatchStatus { loading, ready, failure }

/// What the player is showing. The trailer is its own choice, not a
/// consolation prize: it stays reachable even when a source is playing.
enum PlaybackKind {
  source,
  trailer,
  nothing,
}

class WatchState extends Equatable {
  WatchState({
    this.status = WatchStatus.loading,
    this.detail,
    this.sourceIndex = 0,
    this.season,
    this.episode,
    this.error,
    this.requestedKind,
    List<StreamSource>? sources,
  }) : sources = sources ?? StreamSources.all;

  final WatchStatus status;
  final MediaDetail? detail;
  final int sourceIndex;
  final int? season;
  final int? episode;
  final String? error;
  final PlaybackKind? requestedKind;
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
  }) {
    return WatchState(
      sources: sources ?? this.sources,
      status: status ?? this.status,
      detail: detail ?? this.detail,
      sourceIndex: sourceIndex ?? this.sourceIndex,
      season: season ?? this.season,
      episode: episode ?? this.episode,
      error: error,
      requestedKind: requestedKind == null
          ? this.requestedKind
          : requestedKind(),
    );
  }

  @override
  List<Object?> get props => [
    status, detail, sourceIndex, season, episode, error, requestedKind, sources,
  ];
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
  }) : super(
         WatchState(
           season: season,
           episode: episode,
           requestedKind: trailer ? PlaybackKind.trailer : null,
           sourceIndex: _indexForPreferred(preferredSourceId),
         ),
       );

  static int _indexForPreferred(String? id) {
    if (id == null) return 0;
    final index = StreamSources.all.indexWhere((s) => s.id == id);
    return index < 0 ? 0 : index;
  }

  final TmdbRepository _repository;
  final MediaType type;
  final int id;

  Future<void> load() async {
    emit(state.copyWith(status: WatchStatus.loading));
    try {
      final detail = await _repository.detail(type, id);
      final season =
          state.season ??
          detail.seasons
              .where((s) => s.seasonNumber > 0)
              .firstOrNull
              ?.seasonNumber;

      var sources = state.sources;
      // Add a built-in, title-matched public-domain movie when the Archive
      // explicitly marks the item as Public Domain or CC0.
      if (type == MediaType.movie) {
        final archiveSource = await InternetArchiveSource.find(
          title: detail.title,
          type: type,
        );
        if (archiveSource != null &&
            !sources.any((source) => source.id == archiveSource.id)) {
          sources = [...sources, archiveSource];
        }
      }

      emit(
        state.copyWith(
          status: WatchStatus.ready,
          detail: detail,
          sources: sources,
          season: type == MediaType.tv ? (season ?? 1) : null,
          episode: type == MediaType.tv ? (state.episode ?? 1) : null,
        ),
      );
    } on ApiException catch (error) {
      emit(state.copyWith(status: WatchStatus.failure, error: error.message));
    }
  }

  void selectSource(int index) => emit(
    state.copyWith(
      sourceIndex: index,
      requestedKind: () => PlaybackKind.source,
    ),
  );

  void selectTrailer() =>
      emit(state.copyWith(requestedKind: () => PlaybackKind.trailer));

  void selectEpisode(Episode episode) => emit(
    state.copyWith(
      season: episode.seasonNumber,
      episode: episode.episodeNumber,
    ),
  );
}
