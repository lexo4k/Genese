import 'dart:async';
import 'dart:math' as math;



import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:telaviva/core/theme/app_colors.dart';
import 'package:telaviva/core/theme/app_spacing.dart';
import 'package:telaviva/core/theme/app_typography.dart';
import 'package:telaviva/core/widgets/embed/web_embed.dart';
import 'package:telaviva/core/widgets/meta_bar.dart';
import 'package:telaviva/core/widgets/selectable_copy.dart';
import 'package:telaviva/core/widgets/state_views.dart';
import 'package:telaviva/core/widgets/wordmark.dart';
import 'package:telaviva/data/models/media_type.dart';
import 'package:telaviva/data/repositories/tmdb_repository.dart';
import 'package:telaviva/data/repositories/viewer_access_repository.dart';
import 'package:telaviva/features/details/bloc/details_cubit.dart';
import 'package:telaviva/features/details/widgets/episode_list.dart';
import 'package:telaviva/features/settings/bloc/settings_cubit.dart';
import 'package:telaviva/features/watch/bloc/watch_cubit.dart';
import 'package:telaviva/features/watchlist/bloc/continue_watching_cubit.dart';
import 'package:telaviva/shell/view/page_padding.dart';
import 'package:go_router/go_router.dart';

class WatchPage extends StatelessWidget {
  const WatchPage({
    required this.type,
    required this.id,
    this.season,
    this.episode,
    this.trailer = false,
    super.key,
  });

  final MediaType type;
  final int id;
  final int? season;
  final int? episode;

  /// Arrived via "Assistir ao trailer" rather than "Assistir".
  final bool trailer;

  @override
  Widget build(BuildContext context) {
    final access = context.read<ViewerAccessRepository>();
    return AnimatedBuilder(
      animation: access,
      builder: (context, _) {
        if (!trailer && access.loading) {
          return const Scaffold(
            backgroundColor: AppColors.ink,
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (!trailer && access.active && !access.deviceAuthorized) {
          return Scaffold(
            backgroundColor: AppColors.ink,
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 430),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.devices_rounded, size: 44, color: AppColors.lamp),
                      const SizedBox(height: 18),
                      Text(
                        access.deviceLimitReached ? 'Limite de aparelhos atingido' : 'Aparelho não autorizado',
                        textAlign: TextAlign.center,
                        style: AppTypography.displayStyle(size: 25),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        access.deviceLimitReached
                            ? 'Sua conta já está usando os três aparelhos: Quarto 1, Quarto 2 e Sala de estar. Entre na sua conta e libere um aparelho que não utiliza mais.'
                            : 'Não foi possível confirmar a autorização deste aparelho. Verifique sua conexão e consulte os aparelhos vinculados à sua conta.',
                        textAlign: TextAlign.center,
                        style: AppTypography.bodyStyle(size: 14, color: AppColors.screenDim),
                      ),
                      const SizedBox(height: 22),
                      FilledButton(
                        onPressed: () => context.go('/account'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.lamp,
                          foregroundColor: AppColors.ink,
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                        ),
                        child: const Text('Gerenciar aparelhos'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        if (!trailer && !access.active) {
          return Scaffold(
            backgroundColor: AppColors.ink,
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 430),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.lock_outline_rounded, size: 42, color: AppColors.lamp),
                      const SizedBox(height: 18),
                      Text(
                        access.authenticated ? 'Seu acesso VIP expirou' : 'Entre para assistir',
                        textAlign: TextAlign.center,
                        style: AppTypography.displayStyle(size: 25),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        access.authenticated
                            ? 'Continue com mais 30 dias por R\$ 19,40.'
                            : 'Crie sua conta e comece com 7 dias grátis.',
                        textAlign: TextAlign.center,
                        style: AppTypography.bodyStyle(size: 14, color: AppColors.screenDim),
                      ),
                      const SizedBox(height: 22),
                      FilledButton(
                        onPressed: () => context.go('/account'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.lamp,
                          foregroundColor: AppColors.ink,
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                        ),
                        child: const Text('Acessar minha conta'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        final repository = context.read<TmdbRepository>();
        final resume = trailer
            ? null
            : context
                .read<ContinueWatchingCubit>()
                .state
                .entries
                .where((e) => e.type == type && e.id == id)
                .firstOrNull;
        final startSeason = season ?? resume?.season;
        final startEpisode = episode ?? resume?.episode;
        final startSourceId =
            resume?.sourceId ?? context.read<SettingsCubit>().state.defaultSourceId;

        return MultiBlocProvider(
          key: ValueKey('watch-${type.wire}-$id-$trailer'),
          providers: [
            BlocProvider(
              create: (_) {
                final cubit = WatchCubit(
                  repository: repository,
                  type: type,
                  id: id,
                  season: startSeason,
                  episode: startEpisode,
                  trailer: trailer,
                  preferredSourceId: startSourceId,
                );
                unawaited(cubit.load());
                return cubit;
              },
            ),
            BlocProvider(
              create: (_) {
                final cubit = DetailsCubit(
                  repository: repository,
                  type: type,
                  id: id,
                  initialSeason: startSeason,
                );
                unawaited(cubit.load());
                return cubit;
              },
            ),
          ],
          child: const WatchView(),
        );
      },
    );
  }
}

class WatchView extends HookWidget {
  const WatchView({super.key});

  @override
  Widget build(BuildContext context) {
    // Theater by default: the picture should not swallow the whole viewport.
    final wide = useState(false);

    // If the viewer leaves the watch page while in cinema mode, restore the
    // app's normal orientation and system bars instead of leaving Android
    // locked in landscape or immersive mode.
    useEffect(() {
      return () {
        unawaited(SystemChrome.setPreferredOrientations(DeviceOrientation.values));
        unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
      };
    }, const []);

    return Scaffold(
      backgroundColor: AppColors.ink,
      body: BlocBuilder<WatchCubit, WatchState>(
        builder: (context, state) {
          if (state.status == WatchStatus.failure) {
            return ErrorView(
              message: state.error ?? 'O TelaViva não conseguiu carregar este título.',
              onRetry: context.read<WatchCubit>().load,
            );
          }

          final detail = state.detail;
          if (detail == null) return const LoadingView();

          return Title(
            title: '${detail.titleWithYear} · TelaViva',
            color: AppColors.ink,
            child: _RecordProgress(
              state: state,
              child: _Body(state: state, wide: wide),
            ),
          );
        },
      ),
    );
  }
}

/// Notes what was opened, so the home page can offer it back. Runs on the
/// title and episode actually being played, not on every rebuild.
class _RecordProgress extends HookWidget {
  const _RecordProgress({required this.state, required this.child});

  final WatchState state;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final detail = state.detail;
    final cubit = context.read<ContinueWatchingCubit>();
    final settings = context.read<SettingsCubit>();
    final activeSource = state.activeSource;

    useEffect(() {
      if (detail != null) {
        unawaited(
          cubit.record(
            detail,
            season: state.season,
            episode: state.episode,
            sourceId: state.activeSource?.id,
          ),
        );
        if (state.kind == PlaybackKind.source && activeSource != null) {
          unawaited(settings.setLastPlaybackSource(
            name: activeSource.displayName,
            quality: activeSource.qualityNotice,
          ));
        }
      }
      return null;
    }, [detail?.id, state.season, state.episode, activeSource?.id, activeSource?.qualityNotice, state.kind]);

    return child;
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.state, required this.wide});

  final WatchState state;
  final ValueNotifier<bool> wide;

  @override
  Widget build(BuildContext context) {
    Future<void> setWideMode(bool enabled) async {
      wide.value = enabled;
      await SystemChrome.setPreferredOrientations(
        enabled
            ? const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]
            : DeviceOrientation.values,
      );
      await SystemChrome.setEnabledSystemUIMode(
        enabled ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
      );
    }

    // Keep the WebView/iframe in the same sliver and element position while
    // changing orientation. Reparenting it into a separate Stack recreated
    // the provider player, which could reset audio or return muted.
    return CustomScrollView(
      slivers: [
        SliverVisibility(
          visible: !wide.value,
          maintainState: true,
          sliver: SliverToBoxAdapter(
            child: _PlayerBar(
              state: state,
              wide: false,
              onToggleWide: () => setWideMode(true),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: _Stage(
            state: state,
            wide: wide.value,
            onExitWide: () => setWideMode(false),
          ),
        ),
        SliverVisibility(
          visible: !wide.value,
          maintainState: true,
          sliver: SliverToBoxAdapter(
            child: PagePadding(
              vertical: Insets.lg,
              child: _BelowStage(state: state),
            ),
          ),
        ),
        if (!wide.value)
          const SliverToBoxAdapter(child: SizedBox(height: Insets.xxl)),
      ],
    );
  }
}

class _PlayerBar extends StatelessWidget {
  const _PlayerBar({
    required this.state,
    required this.wide,
    required this.onToggleWide,
  });

  final WatchState state;
  final bool wide;
  final VoidCallback onToggleWide;

  @override
  Widget build(BuildContext context) {
    final detail = state.detail!;

    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.soot,
        border: Border(bottom: BorderSide(color: AppColors.ash)),
      ),
      child: SafeArea(
        bottom: false,
        child: PagePadding(
          vertical: Insets.sm,
          child: Row(
            children: [
              IconButton(
                tooltip: 'Voltar aos detalhes',
                onPressed: () => context.canPop()
                    ? context.pop()
                    : context.go('/title/${detail.type.wire}/${detail.id}'),
                icon: const Icon(Icons.arrow_back_rounded, size: 20),
                color: AppColors.screen,
              ),
              const SizedBox(width: Insets.xs),
              Expanded(
                child: SelectableCopy(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        detail.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTypography.bodyStyle(
                          size: 15,
                          weight: 600,
                          color: AppColors.emulsion,
                        ),
                      ),
                      MetaBar(
                        size: 10,
                        entries: [
                          if (state.episodeLabel != null) state.episodeLabel!,
                          detail.year,
                          if (state.kind == PlaybackKind.source && state.activeSource?.qualityNotice != null)
                            state.activeSource!.qualityNotice!,
                          switch (state.kind) {
                            PlaybackKind.source =>
                              state.activeSource?.displayName ?? 'Fonte de vídeo',
                            PlaybackKind.trailer => 'YouTube · Trailer',
                            PlaybackKind.nothing => 'Nada para reproduzir',
                          },
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: Insets.md),
              ...[
                Tooltip(
                  message: wide ? 'Modo cinema' : 'Tela ampliada',
                  child: IconButton(
                    onPressed: onToggleWide,
                    iconSize: 19,
                    color: AppColors.screen,
                    icon: Icon(
                      wide
                          ? Icons.close_fullscreen_rounded
                          : Icons.open_in_full_rounded,
                    ),
                  ),
                ),
                const SizedBox(width: Insets.xs),
              ],
              InkWell(
                onTap: () => context.go('/'),
                borderRadius: BorderRadius.circular(Radii.sm),
                child: const MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: Wordmark(size: 17),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The screen in the dark room.
///
/// Sized so the page keeps breathing around it: the picture is bounded by the
/// viewport's *height*, not just its width, so what follows the player stays
/// visible instead of being pushed off the fold. Fullscreen belongs to the
/// embedded player's own controls.
class _Stage extends StatelessWidget {
  const _Stage({
    required this.state,
    required this.wide,
    required this.onExitWide,
  });

  final WatchState state;
  final bool wide;
  final VoidCallback onExitWide;

  /// Fraction of the viewport height the picture may occupy.
  static const _theaterHeight = 0.62;
  static const _wideHeight = 0.86;

  /// Ceiling on width, so the picture stays a comfortable reading distance
  /// on very large displays.
  static const _theaterWidth = 1120.0;
  static const _wideWidth = 1760.0;

  @override
  Widget build(BuildContext context) {
    final url = state.playbackUrl;
    final viewport = MediaQuery.sizeOf(context);
    // A phone stays compact after rotation. This prevents the player subtree
    // from being reparented when its width crosses the desktop breakpoint.
    final isCompact = viewport.shortestSide < Breakpoints.compact;

    final picture = switch (state.kind) {
      PlaybackKind.nothing => _NoPlayback(state: state),
      _ when !WebEmbed.isSupported => const EmptyView(
          compact: true,
          icon: Icons.videocam_off_outlined,
          eyebrow: 'Player indisponível',
          message: 'Este dispositivo não oferece reprodução incorporada.',
        ),
      _ => WebEmbed(
          key: ValueKey('telaviva-player-${state.kind}-${state.activeSource?.id ?? 'trailer'}-$url'),
          url: url!,
          headers: state.kind == PlaybackKind.source
              ? state.activeSource?.headers ?? const {}
              : const {},
          fillScreen: wide,
          onPlaybackError: state.kind == PlaybackKind.source
              ? (_) => context.read<WatchCubit>().tryNextSource()
              : null,
          onPlaybackEvent: state.kind == PlaybackKind.source
              ? (eventType, sessionId, position, duration) {
                  final detail = state.detail;
                  if (detail == null) return;
                  final episodeSuffix = state.season != null && state.episode != null
                      ? '-s${state.season}-e${state.episode}'
                      : '';
                  unawaited(context.read<ViewerAccessRepository>().recordPlaybackEvent(
                    eventType: eventType,
                    sessionId: sessionId,
                    contentId: '${detail.id}$episodeSuffix',
                    contentTitle: detail.title,
                    mediaType: detail.type == MediaType.movie ? 'movie' : 'episode',
                    positionSeconds: position.inSeconds,
                    durationSeconds: duration.inSeconds,
                  ));
                  _WatchNextPublisher.publish(
                    type: detail.type,
                    id: detail.id,
                    title: detail.title,
                    posterUri: detail.poster() ?? '',
                    season: state.season,
                    episode: state.episode,
                    position: position,
                    duration: duration,
                  );
                }
              : null,
        ),
    };

    // Identical ancestry in portrait and landscape keeps the decoder mounted.
    return LayoutBuilder(
      builder: (context, constraints) {
        final landscape = viewport.width > viewport.height;
        final cinematic = wide || landscape;
        final availableWidth = math.max(0.0, constraints.maxWidth);
        final maxWidth = wide
            ? availableWidth
            : isCompact
                ? availableWidth
                : math.min(availableWidth - Insets.xxl * 2, _theaterWidth);
        final maxHeight = wide
            ? viewport.height
            : isCompact
                ? viewport.height * (cinematic ? 0.94 : _theaterHeight)
                : viewport.height * _theaterHeight;
        var width = maxWidth;
        var height = wide
            ? (constraints.maxHeight.isFinite ? constraints.maxHeight : viewport.height)
            : width * 9 / 16;
        if (!wide && height > maxHeight) {
          height = maxHeight;
          width = height * 16 / 9;
        }

        return Container(
          width: double.infinity,
          height: wide ? viewport.height : null,
          color: Colors.black,
          padding: EdgeInsets.symmetric(
            vertical: wide || (isCompact && landscape) ? 0 : Insets.lg,
          ),
          child: Center(
            child: AnimatedContainer(
              duration: Motion.base,
              curve: Curves.easeOutCubic,
              width: wide ? availableWidth : width,
              height: height,
              decoration: BoxDecoration(
                borderRadius: cinematic ? BorderRadius.zero : BorderRadius.circular(Radii.md),
                border: cinematic ? null : Border.all(color: AppColors.ash),
                boxShadow: cinematic
                    ? null
                    : [
                        BoxShadow(
                          color: AppColors.lampGlow(0.06),
                          blurRadius: 60,
                          spreadRadius: 4,
                        ),
                      ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  picture,
                  if (wide)
                    Positioned(
                      top: 12,
                      right: 12,
                      child: SafeArea(
                        child: Material(
                          color: Colors.black54,
                          shape: const CircleBorder(),
                          child: IconButton(
                            tooltip: 'Sair da tela cheia',
                            onPressed: onExitWide,
                            icon: const Icon(Icons.close_fullscreen_rounded),
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _NoPlayback extends StatelessWidget {
  const _NoPlayback({required this.state});

  final WatchState state;

  @override
  Widget build(BuildContext context) {
    if (state.isDiscoveringSources) {
      return const ColoredBox(
        color: Colors.black,
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                ),
                SizedBox(height: 14),
                Text(
                  'Procurando uma fonte de vídeo compatível…',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                ),
                SizedBox(height: 6),
                Text(
                  'Verificando fontes autorizadas e versões com áudio em português.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (state.hasNoSourceConfigured) {
      return EmptyView(
        compact: true,
        icon: Icons.movie_outlined,
        eyebrow: 'Fonte de reprodução não encontrada',
        message: 'Este título está no catálogo informativo, mas ainda não tem '
            'uma fonte de vídeo autorizada e compatível vinculada. O TelaViva '
            'não deve apresentar isso como filme pronto para assistir.',
        action: state.hasTrailer
            ? OutlinedButton.icon(
                onPressed: context.read<WatchCubit>().selectTrailer,
                icon: const Icon(Icons.movie_creation_outlined, size: 18),
                label: const Text('Assistir ao trailer'),
              )
            : null,
      );
    }

    return EmptyView(
      compact: true,
      icon: Icons.videocam_off_outlined,
      eyebrow: state.sourcesExhausted ? 'Todas as fontes falharam' : 'Vídeo indisponível',
      message: state.sourcesExhausted
          ? 'O TelaViva testou todas as fontes encontradas para este título e nenhuma iniciou a reprodução.'
          : 'Não há vídeo autorizado disponível para reprodução interna.',
      action: state.hasTrailer
          ? OutlinedButton.icon(
              onPressed: context.read<WatchCubit>().selectTrailer,
              icon: const Icon(Icons.movie_creation_outlined, size: 18),
              label: const Text('Assistir ao trailer'),
            )
          : null,
    );
  }
}

class _BelowStage extends StatelessWidget {
  const _BelowStage({required this.state});

  final WatchState state;

  @override
  Widget build(BuildContext context) {
    final detail = state.detail!;

    // Only worth a switcher when there is more than one thing to switch to.
    final hasChoice = state.sources.isNotEmpty || state.hasTrailer;

    final selectedUrl = state.playbackUrl;
    final isExternalPlayer = state.kind == PlaybackKind.source &&
        selectedUrl != null &&
        WebEmbed.classify(selectedUrl) == PlaybackAddressKind.providerPage;
    final hasNextSource = state.sources.length > 1 &&
        state.sources.any((source) => source.id != state.activeSource?.id);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (state.kind == PlaybackKind.source &&
            state.activeSource?.qualityNotice == 'CAM — gravação de cinema') ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(Insets.sm),
            margin: const EdgeInsets.only(bottom: Insets.sm),
            decoration: BoxDecoration(
              color: const Color(0xFF2A1B0A),
              borderRadius: BorderRadius.circular(Radii.sm),
              border: Border.all(color: const Color(0xFF8A5B21)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.warning_amber_rounded, color: Color(0xFFFFC36B), size: 19),
                const SizedBox(width: Insets.sm),
                Expanded(
                  child: Text(
                    'Qualidade CAM: esta fonte parece ser uma gravação de cinema. Imagem e áudio podem estar abaixo da qualidade oficial.',
                    style: AppTypography.bodyStyle(size: 12.5, color: AppColors.screen),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (isExternalPlayer) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(Insets.sm),
            decoration: BoxDecoration(
              color: AppColors.soot,
              borderRadius: BorderRadius.circular(Radii.sm),
              border: Border.all(color: AppColors.ash),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PLAYER TELAVIVA',
                  style: AppTypography.bodyStyle(
                    size: 10,
                    weight: 700,
                    color: AppColors.screenDim,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'A reprodução acontece nesta tela. Se o vídeo não iniciar, tente outra fonte abaixo.',
                  style: AppTypography.bodyStyle(
                    size: 12,
                    weight: 500,
                    color: AppColors.screen,
                  ),
                ),
                if (hasNextSource) ...[
                  const SizedBox(height: Insets.xs),
                  OutlinedButton.icon(
                    onPressed: context.read<WatchCubit>().tryNextSource,
                    icon: const Icon(Icons.skip_next_rounded, size: 18),
                    label: const Text('Não iniciou? Tentar próxima fonte'),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: Insets.sm),
        ],
        if (hasChoice) ...[
          const Eyebrow('Opções de reprodução'),
          const SizedBox(height: Insets.xs),
          _PlaybackSwitcher(state: state),
          const SizedBox(height: Insets.xs),
          _DefaultSourceHint(state: state),
          const SizedBox(height: Insets.sm),
        ],
        if (state.hasNoSourceConfigured) const _TrailerNotice(),
        if (detail.type == MediaType.tv) ...[
          const SizedBox(height: Insets.lg),
          _EpisodePicker(state: state),
        ],
      ],
    );
  }
}

/// Every playback source, plus the trailer as a peer rather than a fallback.
class _PlaybackSwitcher extends StatelessWidget {
  const _PlaybackSwitcher({required this.state});

  final WatchState state;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<WatchCubit>();
    final onSource = state.kind == PlaybackKind.source;
    final defaultSourceId = context
        .watch<SettingsCubit>()
        .state
        .defaultSourceId;

    return Wrap(
      spacing: Insets.xs,
      runSpacing: Insets.xs,
      children: [
        for (var i = 0; i < state.sources.length; i++)
          _PlaybackChip(
            label: state.sources[i].displayName,
            icon: Icons.play_arrow_rounded,
            selected: onSource && i == state.sourceIndex,
            isDefault: state.sources[i].id == defaultSourceId,
            status: state.failedSourceIds.contains(state.sources[i].id)
                ? 'Falhou'
                : (onSource && i == state.sourceIndex ? 'Ativa' : null),
            onTap: () => cubit.selectSource(i),
          ),
        if (state.hasTrailer)
          _PlaybackChip(
            label: 'Trailer',
            icon: Icons.movie_creation_outlined,
            selected: state.kind == PlaybackKind.trailer,
            onTap: cubit.selectTrailer,
          ),
      ],
    );
  }
}

class _PlaybackChip extends StatelessWidget {
  const _PlaybackChip({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.isDefault = false,
    this.status,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  /// Marks the viewer's chosen default source, which every title starts on.
  final bool isDefault;
  final String? status;

  @override
  Widget build(BuildContext context) {
    final foreground = selected ? AppColors.ink : AppColors.screen;

    return Semantics(
      button: true,
      selected: selected,
      label: isDefault ? '$label, fonte padrão' : label,
      child: Tooltip(
        message: isDefault ? 'Sua fonte padrão' : label,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Material(
            color: Colors.transparent,
            borderRadius: BorderRadius.circular(Radii.sm),
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(Radii.sm),
              focusColor: Colors.white12,
              child: AnimatedContainer(
                duration: Motion.fast,
              padding: const EdgeInsets.symmetric(
                horizontal: Insets.sm,
                vertical: 8,
              ),
              decoration: BoxDecoration(
                color: selected ? AppColors.lamp : AppColors.soot,
                borderRadius: BorderRadius.circular(Radii.sm),
                border: Border.all(
                  color: selected ? AppColors.lamp : AppColors.ash,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: 16,
                    color: selected ? AppColors.ink : AppColors.screenDim,
                  ),
                  const SizedBox(width: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 180),
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTypography.bodyStyle(
                        size: 13,
                        weight: 600,
                        color: foreground,
                      ),
                    ),
                  ),
                  if (status != null) ...[
                    const SizedBox(width: 7),
                    Text(
                      status!,
                      style: AppTypography.bodyStyle(
                        size: 10,
                        weight: 500,
                        color: selected ? AppColors.ink : AppColors.screenDim,
                      ),
                    ),
                  ],
                  if (isDefault) ...[
                    const SizedBox(width: 5),
                    Icon(Icons.star_rounded, size: 14, color: foreground),
                  ],
                ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Tells the viewer which source is their saved default (the one every title
/// starts on) — shown only when they have set one that this build still offers.
class _DefaultSourceHint extends StatelessWidget {
  const _DefaultSourceHint({required this.state});

  final WatchState state;

  @override
  Widget build(BuildContext context) {
    final defaultId = context.watch<SettingsCubit>().state.defaultSourceId;
    if (defaultId == null) return const SizedBox.shrink();

    final source = state.sources.where((s) => s.id == defaultId).firstOrNull;
    if (source == null) return const SizedBox.shrink();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.star_rounded, size: 14, color: AppColors.lamp),
        const SizedBox(width: 6),
        Expanded(
          child: Text.rich(
            TextSpan(
              style: AppTypography.bodyStyle(
                size: 12,
                color: AppColors.screenDim,
              ),
              children: [
                TextSpan(
                  text: source.displayName,
                  style: AppTypography.bodyStyle(size: 12, weight: 600),
                ),
                const TextSpan(
                  text:
                      ' é sua fonte padrão — todos os títulos começam por ela. '
                      'Altere essa opção em Perfil e configurações.',
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// A quiet reminder that any ads belong to the third-party player, not to
/// TelaViva, which never serves them.
/// Explains, once, why the trailer is playing instead of the feature.
class _TrailerNotice extends StatelessWidget {
  const _TrailerNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(Insets.md),
      decoration: BoxDecoration(
        color: AppColors.soot,
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: AppColors.ash),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: 18,
            color: AppColors.lamp,
          ),
          const SizedBox(width: Insets.sm),
          Expanded(
            child: SelectableCopy(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Reproduzindo o trailer oficial',
                    style: AppTypography.bodyStyle(
                      size: 14,
                      weight: 600,
                      color: AppColors.emulsion,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'O filme ou episódio completo só aparece quando uma fonte autorizada '
                    'estiver integrada ao player do TelaViva.',
                    style: AppTypography.bodyStyle(size: 13.5),
                  ),
                  const SizedBox(height: Insets.xs),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EpisodePicker extends StatelessWidget {
  const _EpisodePicker({required this.state});

  final WatchState state;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<DetailsCubit, DetailsState>(
      builder: (context, details) {
        final detail = details.detail;
        if (detail == null || detail.seasons.isEmpty) {
          return const SizedBox.shrink();
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Episódios',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: Insets.md),
            SeasonPicker(
              seasons: detail.seasons,
              selected: details.selectedSeason,
              onSelect: context.read<DetailsCubit>().selectSeason,
            ),
            const SizedBox(height: Insets.md),
            EpisodeList(
              episodes: details.episodes,
              isLoading: details.isLoadingEpisodes,
              onPlay: context.read<WatchCubit>().selectEpisode,
              // Mark the playing episode, but only while its own season is
              // the one being browsed.
              playingEpisodeNumber: details.selectedSeason == state.season
                  ? state.episode
                  : null,
            ),
          ],
        );
      },
    );
  }
}


/// Publishes genuine in-progress playback to Android TV's system Play Next
/// row. The native side ignores phone builds and devices without the provider.
class _WatchNextPublisher {
  static const _channel = MethodChannel('com.telaviva.tv/watch_next');
  static final Map<String, DateTime> _lastPublished = {};

  static void publish({
    required MediaType type,
    required int id,
    required String title,
    required String posterUri,
    required int? season,
    required int? episode,
    required Duration position,
    required Duration duration,
  }) {
    if (defaultTargetPlatform != TargetPlatform.android ||
        position < const Duration(seconds: 60) ||
        duration <= position + const Duration(seconds: 30) ||
        duration <= Duration.zero ||
        posterUri.isEmpty) {
      return;
    }
    final suffix = type == MediaType.tv && season != null && episode != null
        ? ':s$season:e$episode'
        : '';
    final contentId = '${type.wire}:$id$suffix';
    final now = DateTime.now();
    final previous = _lastPublished[contentId];
    if (previous != null && now.difference(previous) < const Duration(seconds: 30)) {
      return;
    }
    _lastPublished[contentId] = now;
    final route = type == MediaType.tv && season != null && episode != null
        ? 'telaviva://app/watch/${type.wire}/$id?season=$season&episode=$episode'
        : 'telaviva://app/watch/${type.wire}/$id';
    unawaited(
      _channel.invokeMethod<void>('upsert', {
        'contentId': contentId,
        'title': title,
        'posterUri': posterUri,
        'intentUri': route,
        'positionMillis': position.inMilliseconds,
        'durationMillis': duration.inMilliseconds,
        'isEpisode': type == MediaType.tv,
      }).catchError((Object _) {}),
    );
  }
}
