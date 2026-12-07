/// Supported Booru engine API types persisted in local storage.
enum BooruApiType {
  danbooru('danbooru', boorusamaId: 20),
  gelbooru('gelbooru', boorusamaId: 21),
  gelbooruV2('gelbooru_v2', boorusamaId: 23),
  moebooru('moebooru', boorusamaId: 24),
  e621('e621', boorusamaId: 25),
  zerochan('zerochan', boorusamaId: 26),
  sankaku('sankaku', boorusamaId: 27),
  shimmie2('shimmie2', boorusamaId: 29),
  unknown('unknown');

  const BooruApiType(this.storageKey, {this.boorusamaId});

  /// Stable string key persisted in SQLite.
  final String storageKey;

  /// Verified Boorusama 4.6.3 `booruId` value, if applicable.
  final int? boorusamaId;

  /// Maps a Boorusama 4.6.3 numeric `booruId` to a [BooruApiType].
  static BooruApiType fromBoorusamaId(int? id) {
    if (id == null) {
      return BooruApiType.unknown;
    }
    for (final value in BooruApiType.values) {
      if (value.boorusamaId == id) {
        return value;
      }
    }
    return BooruApiType.unknown;
  }

  /// Restores a [BooruApiType] from its persisted [storageKey].
  static BooruApiType fromStorageKey(String? key) {
    if (key == null || key.isEmpty) {
      return BooruApiType.unknown;
    }
    for (final value in BooruApiType.values) {
      if (value.storageKey == key) {
        return value;
      }
    }
    return BooruApiType.unknown;
  }
}
