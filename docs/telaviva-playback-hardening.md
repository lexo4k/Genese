# TelaViva playback hardening

This change set improves the reliability of the existing playback paths without replacing the configured providers.

## Browser playback
- Keep the iframe eager-loaded while the player is visible.
- Delegate autoplay, encrypted media, picture-in-picture, and fullscreen to the player frame.
- Do not force anonymous CORS mode on every progressive video URL; that can reject otherwise playable MP4/WebM files from hosts that do not expose CORS headers.
- Keep HLS.js/DASH.js for browser formats that need Media Source Extensions and preserve the native browser HLS path where available.
- Use the Fullscreen API when available, then WebKit's native video fullscreen, then an in-frame fullscreen layout fallback.

## Android and iOS embedded playback
- Keep Android WebView media playback configured for provider pages.
- Configure WKWebView for inline media playback and the app's user-initiated playback flow.
- Keep provider frames on an HTTPS TelaViva base origin and request a standards-based referrer policy.
- Keep iframe permissions explicit for fullscreen, autoplay, encrypted media, and picture-in-picture.

## Source recovery
- Extensionless HTTP media URLs first use the media engine appropriate to the current platform.
- If that attempt fails, TelaViva now switches to the provider's embedded page instead of stopping merely because an error callback exists.
- Native media startup gets a longer timeout to avoid abandoning slower connections too early.

## Limits that no player can override
A player cannot repair a provider-side outage, expired URL/token, missing codec, DRM restriction, geo-block, server-side iframe/referrer rejection, or a provider that disables embedding. HLS.js also needs the media host to permit the browser's cross-origin manifest/segment requests. These cases require a working/authorized source or a provider-side fix; no client-side code can guarantee every title will play.
