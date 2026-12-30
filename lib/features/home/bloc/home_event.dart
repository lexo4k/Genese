part of 'home_bloc.dart';

sealed class HomeEvent extends Equatable {
  const HomeEvent();

  @override
  List<Object?> get props => [];
}

/// Load every rail on the home page. Also used to retry after a failure.
final class HomeRequested extends HomeEvent {
  const HomeRequested();
}

/// Move the spotlight to the next trending title.
final class HomeSpotlightAdvanced extends HomeEvent {
  const HomeSpotlightAdvanced();
}

 
/// Results from optional catalogs, applied after the main home feed is ready.
final class HomeSupplementaryCatalogsLoaded extends HomeEvent {
  const HomeSupplementaryCatalogsLoaded({
    required this.requestGeneration,
    required this.publicDomainItems,
    required this.partnerItems,
  });

  final int requestGeneration;
  final List<MediaItem> publicDomainItems;
  final List<MediaItem> partnerItems;

  @override
  List<Object?> get props => [
        requestGeneration,
        publicDomainItems,
        partnerItems,
      ];
}

 
/// Secondary TMDB rails loaded after the primary home feed is visible.
final class HomeSecondaryRailsLoaded extends HomeEvent {
  const HomeSecondaryRailsLoaded({
    required this.requestGeneration,
    required this.rails,
  });

  final int requestGeneration;
  final List<HomeRail> rails;

  @override
  List<Object?> get props => [requestGeneration, rails];
}
