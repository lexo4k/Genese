# TelaViva — TV deployment

## Targets

- **Android TV / Google TV:** the Android application declares the Leanback launcher category and a TV banner. The Android release APK is the installable package for compatible Android TV devices.
- **Amazon Fire TV:** use the Android TV APK as the initial sideload package. Fire OS model/API compatibility and playback must be validated on physical devices before public release.
- **Samsung Smart TV (Tizen):** requires a separately packaged Tizen web application (WGT), Samsung signing certificate and Samsung Seller Office submission. The Flutter APK is not installable on Tizen.
- **LG Smart TV (webOS):** requires a separately packaged webOS application (IPK), webOS SDK/CLI signing and LG Seller Lounge submission. The Flutter APK is not installable on webOS.
- **Other Smart TVs:** use the browser/PWA build only when the TV browser supports the app's JavaScript, media codecs and embedded playback requirements.

## Build artifacts

The `TelaViva TV builds` GitHub Actions workflow creates:
- `telaviva-android-tv-apk`: Android APK for Android TV / Google TV and compatible Fire TV devices.
- `telaviva-tv-web`: standalone web build for compatible TV browsers and as the web payload starting point for Tizen/webOS packaging.

Both artifacts are CI outputs, not app-store releases. They are retained for 14 days.

## Playback and remote-control acceptance tests

Before declaring a TV model supported, test on the physical device:
1. Launch from the TV home screen and navigate the catalog using only the remote D-pad, Select and Back.
2. Open a title, start playback, pause/resume, seek, change audio/subtitles and exit fullscreen.
3. Confirm the MyEmbed → BingeAPI → StreamBetter source order and test each provider's actual embed behavior on that TV browser/WebView.
4. Test sign-in, session persistence, catalog loading, error recovery and network interruption.
5. Record TV manufacturer, model, OS version and browser/WebView version.

## Store publication prerequisites

Samsung and LG packages are not generated or published by the Android workflow. Each requires platform-specific packaging, developer account access, signing credentials, store metadata and certification. No store publication or universal TV compatibility is implied by a successful build.
