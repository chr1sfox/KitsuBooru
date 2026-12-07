/// Visibility level of a blacklist container.
enum BlacklistScope {
  global('global'),
  server('server'),
  profile('profile');

  const BlacklistScope(this.storageKey);

  /// Stable string key persisted in SQLite.
  final String storageKey;

  /// Restores a [BlacklistScope] from its persisted [storageKey].
  static BlacklistScope fromStorageKey(String? key) {
    for (final value in BlacklistScope.values) {
      if (value.storageKey == key) {
        return value;
      }
    }
    throw ArgumentError.value(key, 'key', 'Unknown BlacklistScope storageKey');
  }
}
