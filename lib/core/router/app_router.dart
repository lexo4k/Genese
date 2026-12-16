import 'dart:math' as math;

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

/// A short inward-rotating black-hole reveal used when entering catalog pages.
CustomTransitionPage<void> _catalogReveal(
  GoRouterState state,
  Widget child,
) {
  return CustomTransitionPage(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 900),
    reverseTransitionDuration: const Duration(milliseconds: 620),
    transitionsBuilder: (context, animation, secondaryAnimation, child) {
      final progress = CurvedAnimation(
        parent: animation,
        curve: Curves.easeInOutCubic,
      );
      return AnimatedBuilder(
        animation: progress,
        child: child,
        builder: (context, page) {
          final value = progress.value;
          final reveal = ((value - 0.22) / 0.78).clamp(0.0, 1.0).toDouble();
          return Stack(
            fit: StackFit.expand,
            children: [
              Opacity(
                opacity: reveal,
                child: Transform.scale(
                  scale: 0.965 + 0.035 * value,
                  child: page,
                ),
              ),
              if (value < 0.995)
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _BlackHoleRevealPainter(value),
                    ),
                  ),
                ),
            ],
          );
        },
      );
    },
  );
}

class _BlackHoleRevealPainter extends CustomPainter {
  const _BlackHoleRevealPainter(this.progress);

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = Offset.zero & size;
    final fade = (1 - progress).clamp(0.0, 1.0).toDouble();
    canvas.drawRect(
      bounds,
      Paint()..color = const Color(0xFF020204).withValues(alpha: fade * 0.92),
    );

    final center = Offset(size.width * 0.5, size.height * 0.48);
    final dimension = math.max(size.width, size.height).toDouble();
    final radius = dimension * (0.43 * fade + 0.018);
    final ringRect = Rect.fromCenter(
      center: center,
      width: radius * 2.25,
      height: radius * 0.62,
    );

    canvas.drawCircle(
      center,
      radius * 0.39,
      Paint()
        ..color = const Color(0xFF000000).withValues(alpha: fade)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12),
    );

    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-0.25 + progress * math.pi * 2.4);
    canvas.translate(-center.dx, -center.dy);
    canvas.drawOval(
      ringRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..shader = SweepGradient(
          colors: [
            Colors.transparent,
            const Color(0xFF4DBBFF).withValues(alpha: fade * 0.9),
            const Color(0xFFFFFFFF).withValues(alpha: fade * 0.92),
            const Color(0xFFE50920).withValues(alpha: fade * 0.95),
            Colors.transparent,
          ],
          stops: const [0, 0.28, 0.48, 0.72, 1],
          transform: GradientRotation(progress * math.pi * 4),
        ).createShader(ringRect)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2),
    );

    final streakPaint = Paint()
      ..strokeWidth = 1.2
      ..color = const Color(0xFFBFE9FF).withValues(alpha: fade * 0.34);
    for (var i = 0; i < 18; i++) {
      final angle = i * math.pi / 9 + progress * math.pi * 3.2;
      final inner = radius * 0.55;
      final outer = radius * (0.78 + (i.isEven ? 0.16 : 0.08));
      canvas.drawLine(
        Offset(center.dx + math.cos(angle) * outer, center.dy + math.sin(angle) * outer),
        Offset(center.dx + math.cos(angle) * inner, center.dy + math.sin(angle) * inner),
        streakPaint,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BlackHoleRevealPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

CustomTransitionPage<void> _fade(GoRouterState state, Widget child) {
  return CustomTransitionPage(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 200),
    reverseTransitionDuration: const Duration(milliseconds: 140),
    transitionsBuilder: (context, animation, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
      child: child,
    ),
  );
}
