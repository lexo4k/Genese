# TelaViva Native Android TV

This build path replaces the Flutter Android shell with a native Kotlin Android TV client based on the MIT-licensed mrowser project.

- Upstream: https://github.com/m-salehi-v/mrowser
- Pinned upstream commit: `1639d3a5ddf8dd5e7cc9b7c736524ddd3ad39a52`
- License: MIT; the upstream `LICENSE` and `THIRD-PARTY-NOTICES.md` are copied into the APK assets at build time.
- Application ID: `com.telaviva.tv`
- Target device baseline: Android TV 11 / API 30; upstream minimum API 23.
- Startup: opens the existing TelaViva catalog at `https://lexo4k.github.io/Genese/public/`.
- Playback: the native Media3 handoff detects ordinary HLS, DASH and progressive media requests made by pages loaded in the WebView. MyEmbed remains the catalog's embed provider; DRM/Widevine and streams that do not expose supported media URLs cannot be handed off to Media3.

The workflow pins upstream source, applies TelaViva branding and catalog startup, runs the upstream JVM unit tests, builds the APK, checks its package/Leanback launcher/signature, installs and launches it on an Android 11 TV emulator, and only then publishes the APK.

The APK is not claimed to have been installed on a physical TCL television; the emulator test is the automated compatibility gate.
