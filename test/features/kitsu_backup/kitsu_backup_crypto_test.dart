import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/features/kitsu_backup/service/kitsu_backup_crypto.dart';
import 'package:kitsu/features/kitsu_backup/service/kitsu_backup_safety.dart';

const fastCrypto = KitsuBackupCrypto(
    params: Argon2idParams(memoryKiB: 1024, iterations: 1, parallelism: 1));
const password = 'Synthetic-password-42';
Matcher backupFailure(BackupErrorCode code) =>
    isA<KitsuBackupException>().having((error) => error.code, 'code', code);

Uint8List rewriteHeader(
    Uint8List bytes, void Function(Map<String, dynamic>) change) {
  final length = ByteData.sublistView(bytes, 8, 12).getUint32(0);
  final header = jsonDecode(utf8.decode(bytes.sublist(12, 12 + length)))
      as Map<String, dynamic>;
  change(header);
  final encoded = utf8.encode(jsonEncode(header));
  final output = Uint8List(12 + encoded.length + bytes.length - 12 - length)
    ..setAll(0, bytes.sublist(0, 8));
  ByteData.sublistView(output, 8, 12).setUint32(0, encoded.length);
  output.setAll(12, encoded);
  output.setAll(12 + encoded.length, bytes.sublist(12 + length));
  return output;
}

void main() {
  final payload = Uint8List.fromList(utf8.encode('synthetic archive bytes'));

  test('default header uses OWASP baseline and strict content magic', () async {
    final encrypted =
        await const KitsuBackupCrypto().encrypt(payload, password);
    final length = ByteData.sublistView(encrypted, 8, 12).getUint32(0);
    final header =
        jsonDecode(utf8.decode(encrypted.sublist(12, 12 + length))) as Map;
    expect(header, containsPair('v', 1));
    expect(header, containsPair('kdf', 'argon2id'));
    expect(header, containsPair('m', 19456));
    expect(header, containsPair('t', 2));
    expect(header, containsPair('p', 1));
    expect(header, containsPair('cipher', 'aes-256-gcm'));
    expect(base64Decode(header['salt'] as String), hasLength(16));
    expect(base64Decode(header['nonce'] as String), hasLength(12));
    expect(isEncryptedKitsuBackup(encrypted), isTrue);
    expect(isEncryptedKitsuBackup(Uint8List(7)), isFalse);
    for (var i = 0; i < 8; i++) {
      final changed = Uint8List.fromList(encrypted)..[i] ^= 1;
      expect(isEncryptedKitsuBackup(changed), isFalse);
    }
    expect(
        await const KitsuBackupCrypto().decrypt(encrypted, password), payload);
  });

  test('every archive uses independent salt and nonce', () async {
    final first = await fastCrypto.encrypt(payload, password);
    final second = await fastCrypto.encrypt(payload, password);
    Map header(Uint8List bytes) => jsonDecode(utf8.decode(bytes.sublist(
        12, 12 + ByteData.sublistView(bytes, 8, 12).getUint32(0)))) as Map;
    expect(header(first)['salt'], isNot(header(second)['salt']));
    expect(header(first)['nonce'], isNot(header(second)['nonce']));
    expect(first, isNot(second));
  });

  test('wrong password can be retried with the correct password', () async {
    final bytes = await fastCrypto.encrypt(payload, password);
    await expectLater(fastCrypto.decrypt(bytes, 'synthetic-wrong-password'),
        throwsA(backupFailure(BackupErrorCode.wrongPassword)));
    expect(await fastCrypto.decrypt(bytes, password), payload);
  });

  for (final target in [
    'ciphertext',
    'tag',
    'header AAD',
    'salt',
    'nonce',
    'KDF'
  ]) {
    test('authenticates $target before releasing plaintext', () async {
      var bytes = await fastCrypto.encrypt(payload, password);
      if (target == 'header AAD') {
        bytes = rewriteHeader(
            bytes, (header) => header['annotation'] = 'synthetic');
      } else if (target == 'KDF') {
        bytes = rewriteHeader(bytes, (header) => header['m'] = 1025);
      } else if (target == 'salt' || target == 'nonce') {
        bytes = rewriteHeader(bytes, (header) {
          final value = base64Decode(header[target] as String)..[0] ^= 1;
          header[target] = base64Encode(value);
        });
      } else {
        final index = target == 'tag' ? bytes.length - 1 : bytes.length - 17;
        bytes[index] ^= 1;
      }
      await expectLater(fastCrypto.decrypt(bytes, password),
          throwsA(backupFailure(BackupErrorCode.wrongPassword)));
    });
  }

  for (final entry in <(String, Object)>[
    ('m', 1023),
    ('m', 65537),
    ('m', -1),
    ('m', 1024.5),
    ('t', 0),
    ('t', 11),
    ('p', 0),
    ('p', 5),
    ('v', 2),
    ('kdf', 'unknown'),
    ('cipher', 'unknown'),
    ('salt', 'AA=='),
    ('nonce', 'invalid'),
  ]) {
    test('rejects unsafe header ${entry.$1}=${entry.$2} before derivation',
        () async {
      final bytes = rewriteHeader(await fastCrypto.encrypt(payload, password),
          (header) => header[entry.$1] = entry.$2);
      expect(() => fastCrypto.inspect(bytes),
          throwsA(backupFailure(BackupErrorCode.unsupportedParams)));
      expect(() => fastCrypto.decrypt(bytes, password),
          throwsA(backupFailure(BackupErrorCode.unsupportedParams)));
    });
  }

  test('rejects oversized archive before inspecting/decrypting/encrypting', () {
    final bytes = Uint8List(maxBackupArchiveBytes + 1);
    expect(() => fastCrypto.inspect(bytes),
        throwsA(backupFailure(BackupErrorCode.fileTooLarge)));
    expect(() => fastCrypto.decrypt(bytes, password),
        throwsA(backupFailure(BackupErrorCode.fileTooLarge)));
    expect(() => fastCrypto.encrypt(bytes, password),
        throwsA(backupFailure(BackupErrorCode.fileTooLarge)));
  });

  test('rejects malicious header lengths without allocating them', () async {
    final bytes = await fastCrypto.encrypt(payload, password);
    ByteData.sublistView(bytes, 8, 12).setUint32(0, 0xffffffff);
    expect(() => fastCrypto.inspect(bytes),
        throwsA(backupFailure(BackupErrorCode.unsupportedParams)));
  });

  test('weak password classes include Unicode letters, digits and symbols', () {
    for (final weak in [
      'short1!',
      'onlyletterslong',
      '123456789012',
      '!!!!!!!!!!!',
      'парольпароль'
    ]) {
      expect(isWeakBackupPassword(weak), isTrue, reason: weak);
    }
    for (final strong in [
      'Long-password',
      'LongPassword42',
      '123456789!',
      'ДлинныйПароль42'
    ]) {
      expect(isWeakBackupPassword(strong), isFalse, reason: strong);
    }
  });

  test('rejects ZIP bomb declared size before inflating', () {
    final archive = Archive()
      ..addFile(ArchiveFile.string('synthetic.json', '{}'));
    final bytes = Uint8List.fromList(ZipEncoder().encode(archive));
    final data = ByteData.sublistView(bytes);
    for (var i = 0; i < bytes.length - 46; i++) {
      if (data.getUint32(i, Endian.little) == 0x02014b50) {
        data.setUint32(i + 24, maxBackupPayloadBytes + 1, Endian.little);
        break;
      }
    }
    expect(() => decodeBackupZip(bytes),
        throwsA(backupFailure(BackupErrorCode.fileTooLarge)));
  });

  test('rejects too many ZIP entries including empty files', () {
    final archive = Archive();
    for (var i = 0; i <= maxBackupZipEntries; i++) {
      archive.addFile(ArchiveFile.string('synthetic_$i.json', ''));
    }
    expect(
        () => decodeBackupZip(Uint8List.fromList(ZipEncoder().encode(archive))),
        throwsA(backupFailure(BackupErrorCode.fileTooLarge)));
  });

  test('ZIP aggregate budget includes all entries before decompression', () {
    final archive = Archive()
      ..addFile(ArchiveFile.string('first.json', '{}'))
      ..addFile(ArchiveFile.string('second.json', '{}'));
    final bytes = Uint8List.fromList(ZipEncoder().encode(archive));
    final data = ByteData.sublistView(bytes);
    for (var i = 0; i < bytes.length - 46; i++) {
      if (data.getUint32(i, Endian.little) == 0x02014b50) {
        data.setUint32(i + 24, maxBackupPayloadBytes ~/ 2 + 1, Endian.little);
      }
    }
    expect(() => decodeBackupZip(bytes),
        throwsA(backupFailure(BackupErrorCode.fileTooLarge)));
  });

  test('lying ZIP size cannot inflate past its advertised output limit', () {
    final archive = Archive()
      ..addFile(ArchiveFile.string('synthetic.json', 'x' * 65536));
    final bytes = Uint8List.fromList(ZipEncoder().encode(archive));
    final data = ByteData.sublistView(bytes);
    for (var i = 0; i < bytes.length - 46; i++) {
      if (data.getUint32(i, Endian.little) == 0x02014b50) {
        data.setUint32(i + 24, 1, Endian.little);
      }
    }
    expect(() => decodeBackupZip(bytes),
        throwsA(backupFailure(BackupErrorCode.fileTooLarge)));
  });
}
