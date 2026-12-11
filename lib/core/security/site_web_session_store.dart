import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/services.dart';

/// A manually obtained browser session. Never serialize into app backups or DB.
class SiteWebSession {
  const SiteWebSession({required this.cookie, required this.userAgent});
  final String cookie;
  final String userAgent;

  bool get isValid =>
      userAgent.trim().isNotEmpty &&
      !cookie.contains(RegExp(r'[\r\n\x00]')) &&
      !userAgent.contains(RegExp(r'[\r\n\x00]'));

  @override
  String toString() => 'SiteWebSession(<redacted>)';
}

/// Injectable independently of profile credentials; clearAll touches only this
/// store's keys, never PIN, backup keys, or profile credentials.
class SiteWebSessionStore {
  SiteWebSessionStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
                aOptions:
                    AndroidOptions(storageNamespace: 'kitsu_web_sessions'));

  final FlutterSecureStorage _storage;
  Future<String?>? _defaultUserAgent;
  static const keyPrefix = 'kitsu_web_session_v1_';

  /// The OS browser identity is public and cached in memory, never in the DB.
  Future<String?> getDefaultUserAgent({
    MethodChannel channel =
        const MethodChannel('com.kitsubooru.kitsu/site_verification'),
  }) =>
      _defaultUserAgent ??= _readDefaultUserAgent(channel);

  Future<String?> _readDefaultUserAgent(MethodChannel channel) async {
    try {
      final agent = await channel.invokeMethod<String>('getDefaultUserAgent');
      return agent != null &&
              SiteWebSession(cookie: '', userAgent: agent).isValid
          ? agent
          : null;
    } catch (_) {
      // Non-Android platforms or an unavailable WebView keep the app UA.
      return null;
    }
  }

  static String normalizeHost(String host) {
    var value = host.trim().toLowerCase();
    if (value.endsWith('.')) value = value.substring(0, value.length - 1);
    final uri = Uri.tryParse('https://$value');
    if (value.isEmpty ||
        !RegExp(r'^[a-z0-9.-]+$').hasMatch(value) ||
        value.contains('..') ||
        uri?.host != value ||
        uri!.userInfo.isNotEmpty ||
        uri.hasPort ||
        uri.path.isNotEmpty) {
      throw ArgumentError('Invalid site host');
    }
    return value;
  }

  Future<SiteWebSession?> readSession(String host) async {
    final key = '$keyPrefix${normalizeHost(host)}';
    try {
      final raw = await _storage.read(key: key);
      if (raw == null) return null;
      final data = jsonDecode(raw);
      if (data is! Map ||
          data['cookie'] is! String ||
          data['userAgent'] is! String) return null;
      final session = SiteWebSession(
          cookie: data['cookie'] as String,
          userAgent: data['userAgent'] as String);
      return session.isValid ? session : null;
    } on FormatException {
      return null;
    } catch (_) {
      throw StateError('Unable to read site session');
    }
  }

  Future<void> saveSession(String host, SiteWebSession session) async {
    final key = '$keyPrefix${normalizeHost(host)}';
    if (!session.isValid) throw ArgumentError('Invalid site session');
    try {
      await _storage.write(
          key: key,
          value: jsonEncode({
            'cookie': session.cookie,
            'userAgent': session.userAgent,
          }));
    } catch (_) {
      throw StateError('Unable to save site session');
    }
  }

  Future<void> deleteSession(String host) async {
    final key = '$keyPrefix${normalizeHost(host)}';
    try {
      await _storage.delete(key: key);
    } catch (_) {
      throw StateError('Unable to delete site session');
    }
  }

  Future<void> clearAll() async {
    try {
      final values = await _storage.readAll();
      for (final key in values.keys.where((key) => key.startsWith(keyPrefix))) {
        await _storage.delete(key: key);
      }
    } catch (_) {
      throw StateError('Unable to clear site sessions');
    }
  }
}
