/// Authentication method used by a profile when communicating with a server.
enum AuthType {
  anonymous('anonymous'),
  apiKey('api_key'),
  passHash('pass_hash'),
  basic('basic'),
  oauth('oauth'),
  cookie('cookie');

  const AuthType(this.storageKey);

  /// Stable string key persisted in SQLite.
  final String storageKey;

  /// Restores an [AuthType] from its persisted [storageKey].
  static AuthType fromStorageKey(String? key) {
    if (key == null || key.isEmpty) {
      return AuthType.anonymous;
    }
    for (final value in AuthType.values) {
      if (value.storageKey == key) {
        return value;
      }
    }
    return AuthType.anonymous;
  }
}
