import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import 'kitsu_backup_crypto.dart';

const localLockSettingKeys = {
  'appLockEnabled',
  'biometricUnlockEnabled',
  'pinRecoveryEnabled',
  'appLockTimeoutSeconds',
};

/// Device-local lock data and grants have no meaning on another installation.
String portableSettingsJson(String value) {
  dynamic clean(dynamic node) {
    if (node is Map) {
      return {
        for (final entry in node.entries)
          if (!localLockSettingKeys.contains(entry.key) &&
              entry.key != 'customDownloadTreeUri' &&
              !const {'pin', 'pinhash', 'pinsalt', 'pinrecord', 'pinstoragekey'}
                  .contains(entry.key.toString().toLowerCase()) &&
              !entry.key.toString().toLowerCase().contains('lockout'))
            entry.key.toString(): clean(entry.value),
      };
    }
    if (node is List) return node.map(clean).toList();
    return node;
  }

  try {
    return jsonEncode(clean(jsonDecode(value)));
  } on FormatException {
    // Never pass through malformed settings which might contain local secrets.
    return '{}';
  }
}

String restorePortableCacheSettings(String imported, String local) {
  final restored = jsonDecode(portableSettingsJson(imported));
  final current = jsonDecode(local);
  return jsonEncode({
    if (restored is Map) ...Map<String, dynamic>.from(restored),
    if (current is Map)
      for (final key in localLockSettingKeys)
        if (current.containsKey(key)) key: current[key],
  });
}

bool isBackupZip(Uint8List bytes) =>
    bytes.length >= 4 &&
    bytes[0] == 0x50 &&
    bytes[1] == 0x4b &&
    ((bytes[2] == 3 && bytes[3] == 4) || (bytes[2] == 5 && bytes[3] == 6));

/// Inspect every directory entry before any decompression (including symlinks
/// and duplicate names). Strict library decoding also limits actual output to
/// declared sizes, so a lying size cannot bypass the aggregate budget.
Archive decodeBackupZip(Uint8List bytes) {
  checkBackupFileSize(bytes.length);
  try {
    final directory = ZipDirectory();
    var total = 0, count = 0;
    for (final header
        in directory.headers(InputMemoryStream(bytes), verify: true)) {
      count++;
      total += header.uncompressedSize;
      if (count > maxBackupZipEntries ||
          total > maxBackupPayloadBytes ||
          header.uncompressedSize < 0) {
        throw const KitsuBackupException(BackupErrorCode.fileTooLarge);
      }
      final file = header.file!;
      // Both headers must describe an ordinary stored/deflated ZIP entry. Other
      // codecs can request large dictionaries before producing their first byte.
      if ((header.compressionMethod != 0 && header.compressionMethod != 8) ||
          (file.compressionMethod != CompressionType.none &&
              file.compressionMethod != CompressionType.deflate) ||
          header.generalPurposeBitFlag & 1 != 0 ||
          file.flags & 1 != 0 ||
          file.uncompressedSize != header.uncompressedSize) {
        throw const KitsuBackupException(BackupErrorCode.invalidBackup);
      }
    }
    if (directory.filePosition < 0) {
      throw const KitsuBackupException(BackupErrorCode.invalidBackup);
    }
    final archive =
        ZipDecoder().decodeBytes(bytes, verify: true, throwOnError: true);
    // Materialize all content under the checked size budget, before JSON or DB.
    for (final file in archive.files) {
      if (file.isFile && file.content.length != file.size) {
        throw const KitsuBackupException(BackupErrorCode.fileTooLarge);
      }
    }
    return archive;
  } on KitsuBackupException {
    rethrow;
  } on ArchiveException catch (error) {
    if (error.toString().contains('size') ||
        error.toString().contains('limit') ||
        error.toString().contains('larger')) {
      throw const KitsuBackupException(BackupErrorCode.fileTooLarge);
    }
    throw const KitsuBackupException(BackupErrorCode.invalidBackup);
  } catch (_) {
    throw const KitsuBackupException(BackupErrorCode.invalidBackup);
  }
}
