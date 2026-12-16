import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:telaviva/core/router/app_router.dart';
import 'package:telaviva/core/theme/app_theme.dart';
import 'package:telaviva/data/repositories/settings_repository.dart';
import 'package:telaviva/data/repositories/tmdb_repository.dart';
import 'package:telaviva/data/repositories/viewer_access_repository.dart';
import 'package:telaviva/data/repositories/watch_progress_repository.dart';
import 'package:telaviva/data/repositories/watched_repository.dart';
import 'package:telaviva/data/repositories/watchlist_repository.dart';
import 'package:telaviva/features/settings/bloc/settings_cubit.dart';
import 'package:telaviva/features/watchlist/bloc/continue_watching_cubit.dart';
import 'package:telaviva/features/watchlist/bloc/watched_cubit.dart';
import 'package:telaviva/features/watchlist/bloc/watchlist_cubit.dart';
import 'package:telaviva/l10n/l10n.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

class App extends StatefulWidget {
  const App({required this.preferences, super.key});

  final SharedPreferences preferences;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  final GoRouter _router = createRouter();
  final _tmdbRepository = TmdbRepository();
  late final ViewerAccessRepository _viewerAccess;

  @override
  void initState() {
    super.initState();
    _viewerAccess = ViewerAccessRepository(widget.preferences);
    unawaited(_initializeViewerAccess());
  }

  Future<void> _initializeViewerAccess() async {
    await _viewerAccess.initialize();
    if (mounted && _viewerAccess.passwordRecoveryPending) {
      _router.go('/redefinir-senha');
    }
  }

  @override
  void dispose() {
    _viewerAccess.dispose();
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepositoryProvider.value(
      value: _viewerAccess,
      child: RepositoryProvider.value(
        value: _tmdbRepository,
        child: MultiBlocProvider(
          providers: [
            BlocProvider(
              create: (_) => WatchlistCubit(
                repository: WatchlistRepository(widget.preferences),
              ),
            ),
            BlocProvider(
              create: (_) => ContinueWatchingCubit(
                repository: WatchProgressRepository(widget.preferences),
              ),
            ),
            BlocProvider(
              create: (_) => SettingsCubit(
                repository: SettingsRepository(widget.preferences),
              ),
            ),
            BlocProvider(
              create: (_) => WatchedCubit(
                repository: WatchedRepository(widget.preferences),
              ),
            ),
          ],
          child: MaterialApp.router(
            title: 'TelaViva',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.dark,
            routerConfig: _router,
            builder: (context, child) => ColoredBox(
              color: const Color(0xFF080809),
              child: FocusTraversalGroup(
                policy: ReadingOrderTraversalPolicy(),
                child: child ?? const SizedBox.expand(),
              ),
            ),
            locale: const Locale('pt', 'BR'),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            themeMode: ThemeMode.dark,
            darkTheme: AppTheme.dark,
          ),
        ),
      ),
    );
  }
}
