import 'package:flutter/foundation.dart';

/// Immutable secret credential bundle for a profile.
///
/// Stored **exclusively** in `SecureCredentialStore` (never in SQLite or logs).
@immutable
class ProfileCredentials {
  const ProfileCredentials({
    this.login,
    this.apiKey,
    this.passHash,
    this.password,
    this.cookie,
    this.oauthAccessToken,
    this.oauthRefreshToken,
    this.proxyUsername,
    this.proxyPassword,
  });

  factory ProfileCredentials.fromJson(Map<String, dynamic> json) {
    String? readString(String key) {
      final raw = json[key];
      if (raw is! String) return null;
      return raw.isEmpty ? null : raw;
    }

    return ProfileCredentials(
      login: readString('login'),
      apiKey: readString('apiKey'),
      passHash: readString('passHash'),
      password: readString('password'),
      cookie: readString('cookie'),
      oauthAccessToken: readString('oauthAccessToken'),
      oauthRefreshToken: readString('oauthRefreshToken'),
      proxyUsername: readString('proxyUsername'),
      proxyPassword: readString('proxyPassword'),
    );
  }

  final String? login;
  final String? apiKey;
  final String? passHash;
  final String? password;
  final String? cookie;
  final String? oauthAccessToken;
  final String? oauthRefreshToken;
  final String? proxyUsername;
  final String? proxyPassword;

  static bool _isPresent(String? value) => value != null && value.isNotEmpty;

  /// Whether all credential fields are null or empty.
  bool get isEmpty =>
      !_isPresent(login) &&
      !_isPresent(apiKey) &&
      !_isPresent(passHash) &&
      !_isPresent(password) &&
      !_isPresent(cookie) &&
      !_isPresent(oauthAccessToken) &&
      !_isPresent(oauthRefreshToken) &&
      !_isPresent(proxyUsername) &&
      !_isPresent(proxyPassword);

  /// Whether at least one credential field is non-empty.
  bool get isNotEmpty => !isEmpty;

  /// Serializes only non-empty fields to a JSON-compatible map.
  Map<String, dynamic> toJson() {
    final map = <String, dynamic>{};
    if (_isPresent(login)) map['login'] = login;
    if (_isPresent(apiKey)) map['apiKey'] = apiKey;
    if (_isPresent(passHash)) map['passHash'] = passHash;
    if (_isPresent(password)) map['password'] = password;
    if (_isPresent(cookie)) map['cookie'] = cookie;
    if (_isPresent(oauthAccessToken)) {
      map['oauthAccessToken'] = oauthAccessToken;
    }
    if (_isPresent(oauthRefreshToken)) {
      map['oauthRefreshToken'] = oauthRefreshToken;
    }
    if (_isPresent(proxyUsername)) map['proxyUsername'] = proxyUsername;
    if (_isPresent(proxyPassword)) map['proxyPassword'] = proxyPassword;
    return map;
  }

  ProfileCredentials copyWith({
    String? login,
    String? apiKey,
    String? passHash,
    String? password,
    String? cookie,
    String? oauthAccessToken,
    String? oauthRefreshToken,
    String? proxyUsername,
    String? proxyPassword,
  }) {
    return ProfileCredentials(
      login: login ?? this.login,
      apiKey: apiKey ?? this.apiKey,
      passHash: passHash ?? this.passHash,
      password: password ?? this.password,
      cookie: cookie ?? this.cookie,
      oauthAccessToken: oauthAccessToken ?? this.oauthAccessToken,
      oauthRefreshToken: oauthRefreshToken ?? this.oauthRefreshToken,
      proxyUsername: proxyUsername ?? this.proxyUsername,
      proxyPassword: proxyPassword ?? this.proxyPassword,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ProfileCredentials &&
        other.login == login &&
        other.apiKey == apiKey &&
        other.passHash == passHash &&
        other.password == password &&
        other.cookie == cookie &&
        other.oauthAccessToken == oauthAccessToken &&
        other.oauthRefreshToken == oauthRefreshToken &&
        other.proxyUsername == proxyUsername &&
        other.proxyPassword == proxyPassword;
  }

  @override
  int get hashCode => Object.hash(
        login,
        apiKey,
        passHash,
        password,
        cookie,
        oauthAccessToken,
        oauthRefreshToken,
        proxyUsername,
        proxyPassword,
      );

  /// Safe string representation that NEVER leaks any credential values.
  @override
  String toString() {
    if (isEmpty) {
      return 'ProfileCredentials(empty)';
    }
    final presentFields = <String>[
      if (_isPresent(login)) 'login: <redacted>',
      if (_isPresent(apiKey)) 'apiKey: <redacted>',
      if (_isPresent(passHash)) 'passHash: <redacted>',
      if (_isPresent(password)) 'password: <redacted>',
      if (_isPresent(cookie)) 'cookie: <redacted>',
      if (_isPresent(oauthAccessToken)) 'oauthAccessToken: <redacted>',
      if (_isPresent(oauthRefreshToken)) 'oauthRefreshToken: <redacted>',
      if (_isPresent(proxyUsername)) 'proxyUsername: <redacted>',
      if (_isPresent(proxyPassword)) 'proxyPassword: <redacted>',
    ];
    return 'ProfileCredentials(${presentFields.join(', ')})';
  }
}
