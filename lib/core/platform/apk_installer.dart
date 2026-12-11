import 'package:flutter/services.dart';

/// Native Android package-installer bridge for Android TV and mobile Android.
///
/// The system installer still requires the user to confirm installation.
class ApkInstaller {
  ApkInstaller._();

  static const MethodChannel _channel = MethodChannel('com.telaviva.tv/installer');

  /// Whether Android currently allows TelaViva to request APK installations.
  static Future<bool> canInstallPackages() async {
    return await _channel.invokeMethod<bool>('canInstallPackages') ?? false;
  }

  /// Opens Android's per-app "Install unknown apps" permission screen.
  static Future<void> openInstallPermissionSettings() {
    return _channel.invokeMethod<void>('openInstallPermissionSettings');
  }

  /// Opens the native Android installer for an APK already downloaded locally.
  ///
  /// Keep the APK inside app-specific Download/ or cache/updates/ so the
  /// FileProvider can safely share it with the system installer.
  static Future<void> installApk(String absolutePath) {
    return _channel.invokeMethod<void>(
      'installApk',
      <String, Object>{'path': absolutePath},
    );
  }
}
