import 'package:flutter/material.dart';
import 'package:telaviva/data/models/media_filter.dart';
import 'package:telaviva/data/models/media_type.dart';
import 'package:telaviva/features/account/view/viewer_account_page.dart';
import 'package:telaviva/features/account/view/viewer_password_reset_page.dart';
import 'package:telaviva/features/account/view/viewer_admin_page.dart';
import 'package:telaviva/features/adult/view/reserved_area_page.dart';
import 'package:telaviva/features/browse/view/browse_page.dart';
import 'package:telaviva/features/details/view/details_page.dart';
import 'package:telaviva/features/home/view/home_page.dart';
import 'package:telaviva/features/live/view/live_page.dart';
import 'package:telaviva/features/providers/view/vod_platforms_page.dart';
import 'package:telaviva/features/search/view/search_page.dart';
import 'package:telaviva/features/watch/view/watch_page.dart';
import 'package:telaviva/features/watch/view/player_preview_page.dart';
import 'package:telaviva/features/watchlist/view/watchlist_page.dart';
import 'package:telaviva/features/watchlist/view/watch_history_page.dart';
import 'package:telaviva/shell/view/app_shell.dart';
import 'package:telaviva/shell/view/not_found_page.dart';
import 'package:go_router/go_router.dart';

/// URL-first routing, because TelaViva is a web app before it is anything
/// else: every title has an address you can paste to someone.
GoRouter createRouter() {
  // Titles open with `push`, so the page underneath stays mounted and Back
  // returns to it exactly as it was — scroll position, loaded rows and all.
  // Every route here is deep-linkable, so the address bar can safely show
  // the pushed page.
  GoRouter.optionURLReflectsImperativeAPIs = true;
  return GoRouter(
    initialLocation: '/',
    errorBuilder: (context, state) => const NotFoundPage(),
    routes: [
      ShellRoute(
        builder: (context, state, child) => AppShell(child: child),
        routes: [
          GoRoute(
            path: '/',
            pageBuilder: (context, state) => _catalogReveal(state, const HomePage()),
          ),
          GoRoute(
            path: '/account',
            pageBuilder: (context, state) => _fade(state, const ViewerAccountPage()),
          ),
          GoRoute(
            path: '/area-reservada',
            pageBuilder: (context, state) => _fade(state, const ReservedAreaPage()),
          ),
          GoRoute(
            path: '/platforms',
            pageBuilder: (context, state) =>
                _fade(state, const VodPlatformsPage()),
          ),
          GoRoute(
            path: '/live',
            pageBuilder: (context, state) => _fade(state, const LivePage()),
          ),
          GoRoute(
            path: '/movies',
            pageBuilder: (context, state) => _catalogReveal(
              state,
              BrowsePage(
                type: MediaType.movie,
                filter: MediaFilter.fromParams(state.uri.queryParameters),
                castId: _intParam(state.uri.queryParameters['cast']),
                castName: state.uri.queryParameters['name'],
              ),
            ),
          ),
          GoRoute(
            path: '/series',
            pageBuilder: (context, state) => _catalogReveal(
              state,
              BrowsePage(
                type: MediaType.tv,
                filter: MediaFilter.fromParams(state.uri.queryParameters),
              ),
            ),
          ),
          GoRoute(
            path: '/search',
            pageBuilder: (context, state) => _fade(
              state,
              SearchPage(initialQuery: state.uri.queryParameters['q'] ?? ''),
            ),
          ),
          GoRoute(
            path: '/history',
            pageBuilder: (context, state) =>
                _fade(state, const WatchHistoryPage()),
          ),
          GoRoute(
            path: '/list',
            pageBuilder: (context, state) =>
                _fade(state, const WatchlistPage()),
          ),
          GoRoute(
            path: '/title/:type/:id',
            pageBuilder: (context, state) {
              final id = _intParam(state.pathParameters['id']);
              final type = _mediaTypeParam(state.pathParameters['type']);
              if (id == null || type == null) {
                return _fade(state, const NotFoundPage());
              }
              return _fade(
                state,
                DetailsPage(
                  type: type,
                  id: id,
                ),
              );
            },
          ),
        ],
      ),
      // Dedicated recovery screen: Supabase recovery emails redirect here.
      GoRoute(
        path: '/redefinir-senha',
        pageBuilder: (context, state) =>
            _fade(state, const ViewerPasswordResetPage()),
      ),
      // The VIP administration URL is separate and is never included in viewer navigation.
      GoRoute(
        path: '/admin/vip',
        pageBuilder: (context, state) => _fade(state, const ViewerAdminPage()),
      ),
      GoRoute(
        path: '/player-preview',
        pageBuilder: (context, state) =>
            _fade(state, const PlayerPreviewPage()),
      ),
      // The player takes the whole window — no shell chrome over the picture.
      GoRoute(
        path: '/watch/:type/:id',
        pageBuilder: (context, state) {
          final id = _intParam(state.pathParameters['id']);
          final type = _mediaTypeParam(state.pathParameters['type']);
          if (id == null || type == null) {
            return _fade(state, const NotFoundPage());
          }
          return _fade(
            state,
            WatchPage(
              type: type,
              id: id,
              season: _intParam(state.uri.queryParameters['s']),
              episode: _intParam(state.uri.queryParameters['e']),
              trailer: state.uri.queryParameters['trailer'] == '1',
            ),
          );
        },
      ),
    ],
  );
}

int? _intParam(String? raw) => raw == null ? null : int.tryParse(raw);

MediaType? _mediaTypeParam(String? raw) => switch (raw) {
  'movie' => MediaType.movie,
  'tv' => MediaType.tv,
  _ => null,
};

/// Fast, unobtrusive route change: no overlay, flash, particle effect or
/// intermediate black-hole graphic. The next catalog screen appears at once.
CustomTransitionPage<void> _catalogReveal(
  GoRouterState state,
  Widget child,
) {
  return CustomTransitionPage(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 90),
    reverseTransitionDuration: const Duration(milliseconds: 70),
    transitionsBuilder: (context, animation, secondaryAnimation, child) =>
        FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Curves.linear),
      child: child,
    ),
  );
}

CustomTransitionPage<void> _fade(GoRouterState state, Widget child) {
  return CustomTransitionPage(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 90),
    reverseTransitionDuration: const Duration(milliseconds: 70),
    transitionsBuilder: (context, animation, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Curves.linear),
      child: child,
    ),
  );
}
