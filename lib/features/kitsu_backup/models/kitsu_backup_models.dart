import 'dart:typed_data';

/// Versioned portable representation of a Kitsu installation.
class KitsuBackupManifest {
  const KitsuBackupManifest({
    required this.createdAt,
    required this.includesCredentials,
    required this.counts,
    this.appVersion = '1.0.0-rc.2',
    this.schemaVersion = 1,
  });

  final DateTime createdAt;
  final bool includesCredentials;
  final Map<String, int> counts;
  final String appVersion;
  final int schemaVersion;

  Map<String, Object?> toJson() => {
        'format': 'kitsu_backup',
        'schemaVersion': schemaVersion,
        'appVersion': appVersion,
        'createdAt': createdAt.toUtc().toIso8601String(),
        'includesCredentials': includesCredentials,
        'counts': counts,
      };

  factory KitsuBackupManifest.fromJson(Map<String, dynamic> json) {
    if (json['format'] != 'kitsu_backup' || json['schemaVersion'] != 1) {
      throw const FormatException('Unsupported Kitsu backup format.');
    }
    final rawCounts = json['counts'];
    if (rawCounts is! Map) {
      throw const FormatException('Invalid backup counts.');
    }
    return KitsuBackupManifest(
      createdAt: DateTime.parse(json['createdAt'] as String),
      includesCredentials: json['includesCredentials'] == true,
      counts:
          rawCounts.map((key, value) => MapEntry(key.toString(), value as int)),
      appVersion: json['appVersion'] as String? ?? '0.1.0',
    );
  }
}

class KitsuBackupData {
  const KitsuBackupData({
    required this.manifest,
    required this.servers,
    required this.profiles,
    required this.bookmarks,
    required this.folders,
    required this.folderItems,
    required this.blacklists,
    required this.blacklistRules,
    required this.settings,
    required this.credentials,
  });

  final KitsuBackupManifest manifest;
  final List<Map<String, dynamic>> servers;
  final List<Map<String, dynamic>> profiles;
  final List<Map<String, dynamic>> bookmarks;
  final List<Map<String, dynamic>> folders;
  final List<Map<String, dynamic>> folderItems;
  final List<Map<String, dynamic>> blacklists;
  final List<Map<String, dynamic>> blacklistRules;
  final Map<String, dynamic> settings;
  final Map<String, Map<String, dynamic>> credentials;
}

class KitsuBackupPreview {
  const KitsuBackupPreview(this.manifest);
  final KitsuBackupManifest manifest;
  int get servers => manifest.counts['servers'] ?? 0;
  int get profiles => manifest.counts['profiles'] ?? 0;
  int get bookmarks => manifest.counts['bookmarks'] ?? 0;
  int get folders => manifest.counts['folders'] ?? 0;
  int get blacklists => manifest.counts['blacklists'] ?? 0;
  int get blacklistRules => manifest.counts['blacklistRules'] ?? 0;
  bool get includesCredentials => manifest.includesCredentials;
}

class KitsuBackupArchive {
  const KitsuBackupArchive({required this.bytes, required this.fileName});
  final Uint8List bytes;
  final String fileName;
}

class KitsuBackupImportResult {
  const KitsuBackupImportResult({
    required this.servers,
    required this.profiles,
    required this.bookmarks,
    required this.folders,
    required this.blacklists,
    required this.blacklistRules,
    required this.credentials,
  });
  final int servers;
  final int profiles;
  final int bookmarks;
  final int folders;
  final int blacklists;
  final int blacklistRules;
  final int credentials;
}
