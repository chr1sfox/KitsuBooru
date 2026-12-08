import 'dart:io';

import 'package:flutter/services.dart';

abstract interface class PrivacyPlatformService {
  Future<void> setFlagSecure(bool enabled);

  /// Enables native Recent Apps snapshot protection (Android 13+
  /// `setRecentsScreenshotEnabled(false)` and safe API < 33 background fallback)
  /// without necessarily blocking normal in-app screenshots when
  /// [setFlagSecure] is false.
  Future<void> setRecentsPrivacy(bool enabled);

  Future<bool> canCheckBiometrics();
  Future<bool> authenticateBiometric({
    required String title,
    String? subtitle,
    required String negativeText,
  });

  /// Returns true if the Android device has system authentication configured
  /// (device PIN, pattern, password, or biometrics).
  Future<bool> canAuthenticateDeviceCredential();

  /// Prompts the native Android system authentication flow (PIN, pattern,
  /// password, or biometrics via AndroidX BiometricPrompt + DEVICE_CREDENTIAL).
  Future<bool> authenticateDeviceCredential({
    required String title,
    String? subtitle,
  });
}

class MethodChannelPrivacyPlatformService implements PrivacyPlatformService {
  const MethodChannelPrivacyPlatformService();
  static const _channel = MethodChannel('com.kitsubooru.kitsu/privacy');
  bool get _available =>
      !Platform.environment.containsKey('FLUTTER_TEST') && Platform.isAndroid;

  Future<bool> _invoke(String method, [Map<String, Object?>? arguments]) async {
    if (!_available) return false;
    try {
      return await _channel.invokeMethod<bool>(method, arguments) ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> setFlagSecure(bool enabled) async {
    await _invoke('setFlagSecure', {'enabled': enabled});
  }

  @override
  Future<void> setRecentsPrivacy(bool enabled) async {
    await _invoke('setRecentsPrivacy', {'enabled': enabled});
  }

  @override
  Future<bool> canCheckBiometrics() => _invoke('canCheckBiometrics');

  @override
  Future<bool> authenticateBiometric({
    required String title,
    String? subtitle,
    required String negativeText,
  }) =>
      _invoke('authenticateBiometric', {
        'title': title,
        'subtitle': subtitle,
        'negativeText': negativeText,
      });

  @override
  Future<bool> canAuthenticateDeviceCredential() =>
      _invoke('canAuthenticateDeviceCredential');

  @override
  Future<bool> authenticateDeviceCredential({
    required String title,
    String? subtitle,
  }) =>
      _invoke('authenticateDeviceCredential', {
        'title': title,
        'subtitle': subtitle,
      });
}

class NoOpPrivacyPlatformService implements PrivacyPlatformService {
  const NoOpPrivacyPlatformService();

  @override
  Future<void> setFlagSecure(bool enabled) async {}

  @override
  Future<void> setRecentsPrivacy(bool enabled) async {}

  @override
  Future<bool> canCheckBiometrics() async => false;

  @override
  Future<bool> authenticateBiometric({
    required String title,
    String? subtitle,
    required String negativeText,
  }) async =>
      false;

  @override
  Future<bool> canAuthenticateDeviceCredential() async => false;

  @override
  Future<bool> authenticateDeviceCredential({
    required String title,
    String? subtitle,
  }) async =>
      false;
}
