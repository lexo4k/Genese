# TelaViva

TelaViva is a cross-platform movie and series discovery app based on the MIT-licensed Freeplix Flutter project. It uses TMDB for metadata and artwork and does not bundle copyrighted films or unauthorized streams.

Features: home spotlight and trending rails; movie/series catalogue; advanced filters; multi-search; detail pages with cast, crew, seasons and episodes; recommendations; watchlist; watched history; continue watching; upcoming episodes; profile settings; random discovery; shareable deep links; configurable playback sources; responsive web, Android and iOS UI.

Setup: install Flutter 3.44.8; copy .env.example to .env; set either TMDB_API_READ_ACCESS_TOKEN (v4 JWT) or TMDB_API_KEY (v3 key). TelaViva also detects a v3 key accidentally stored in the v4 secret. Configure only licensed playback sources in TELAVIVA_SOURCES; run flutter pub get and flutter run. Build web with flutter build web --release --base-href "/Genese/" or Android with flutter build apk --release.

Upstream: https://github.com/iamnabink/Freeplix. Its MIT license and copyright notice are retained in LICENSE. See THIRD_PARTY_NOTICES.md. TMDB attribution: This product uses the TMDB API but is not endorsed or certified by TMDB.
