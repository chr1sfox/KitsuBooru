import 'dart:convert';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../../../core/security/app_lock_service.dart' show Argon2idParams;
export '../../../core/security/app_lock_service.dart' show Argon2idParams;

enum BackupErrorCode {
  fileTooLarge,
  unsupportedParams,
  wrongPassword,
  passwordRequired,
  authUnavailable,
  authenticationRequired,
  plaintextConfirmationRequired,
  invalidBackup,
}

/// Deliberately contains no source bytes, passwords, or platform error text.
class KitsuBackupException implements Exception {
  const KitsuBackupException(this.code);
  final BackupErrorCode code;
  @override
  String toString() => 'KitsuBackupException(${code.name})';
}

const maxBackupArchiveBytes = 128 * 1024 * 1024;
const maxBackupPayloadBytes = 256 * 1024 * 1024;
const maxBackupZipEntries = 1000;
const _magic = [0x4b, 0x54, 0x53, 0x55, 0x45, 0x4e, 0x43, 0x31];

void checkBackupFileSize(int length) {
  if (length > maxBackupArchiveBytes) {
    throw const KitsuBackupException(BackupErrorCode.fileTooLarge);
  }
}

bool isEncryptedKitsuBackup(Uint8List bytes) {
  if (bytes.length < _magic.length) return false;
  for (var i = 0; i < _magic.length; i++) {
    if (bytes[i] != _magic[i]) return false;
  }
  return true;
}

bool isWeakBackupPassword(String password) {
  final letters = RegExp(r'\p{L}', unicode: true);
  final digits = RegExp(r'\p{N}', unicode: true);
  final symbols = RegExp(r'[^\p{L}\p{N}]', unicode: true);
  final classes = [letters, digits, symbols]
      .where((expression) => expression.hasMatch(password))
      .length;
  return password.runes.length < 10 || classes < 2;
}

bool _safeParams(Argon2idParams p) =>
    p.memoryKiB >= 1024 &&
    p.memoryKiB <= 65536 &&
    p.iterations >= 1 &&
    p.iterations <= 10 &&
    p.parallelism >= 1 &&
    p.parallelism <= 4 &&
    p.hashLength == 32;

class _Header {
  const _Header(
      this.bytes, this.params, this.salt, this.nonce, this.bodyOffset);
  final Uint8List bytes;
  final Argon2idParams params;
  final Uint8List salt;
  final Uint8List nonce;
  final int bodyOffset;
}

_Header _readHeader(Uint8List bytes) {
  checkBackupFileSize(bytes.length);
  if (!isEncryptedKitsuBackup(bytes) || bytes.length < 28) {
    throw const KitsuBackupException(BackupErrorCode.invalidBackup);
  }
  final length = ByteData.sublistView(bytes, 8, 12).getUint32(0, Endian.big);
  if (length == 0 || length > 4096 || 12 + length + 16 > bytes.length) {
    throw const KitsuBackupException(BackupErrorCode.unsupportedParams);
  }
  try {
    final headerBytes = Uint8List.sublistView(bytes, 12, 12 + length);
    final header = jsonDecode(utf8.decode(headerBytes));
    if (header is! Map ||
        header['v'] is! int ||
        header['v'] != 1 ||
        header['kdf'] != 'argon2id' ||
        header['cipher'] != 'aes-256-gcm' ||
        header['m'] is! int ||
        header['t'] is! int ||
        header['p'] is! int ||
        header['salt'] is! String ||
        header['nonce'] is! String) {
      throw const FormatException();
    }
    final params = Argon2idParams(
        memoryKiB: header['m'] as int,
        iterations: header['t'] as int,
        parallelism: header['p'] as int);
    if (!_safeParams(params)) throw const FormatException();
    final salt = base64Decode(header['salt'] as String);
    final nonce = base64Decode(header['nonce'] as String);
    if (salt.length != 16 || nonce.length != 12) throw const FormatException();
    return _Header(headerBytes, params, salt, nonce, 12 + length);
  } on FormatException {
    throw const KitsuBackupException(BackupErrorCode.unsupportedParams);
  }
}

/// The archive password is used only within this operation, never persisted.
class KitsuBackupCrypto {
  const KitsuBackupCrypto({this.params = Argon2idParams.owaspBaseline});
  final Argon2idParams params;

  void inspect(Uint8List bytes) => _readHeader(bytes);

  Future<Uint8List> encrypt(Uint8List zip, String password) {
    checkBackupFileSize(zip.length);
    if (!_safeParams(params)) {
      throw const KitsuBackupException(BackupErrorCode.unsupportedParams);
    }
    if (password.isEmpty) {
      throw const KitsuBackupException(BackupErrorCode.passwordRequired);
    }
    final p = params;
    return Isolate.run(() async {
      final random = Random.secure();
      Uint8List randomBytes(int count) =>
          Uint8List.fromList(List.generate(count, (_) => random.nextInt(256)));
      final salt = randomBytes(16);
      final nonce = randomBytes(12);
      final header = utf8.encode(jsonEncode({
        'v': 1,
        'kdf': 'argon2id',
        'm': p.memoryKiB,
        't': p.iterations,
        'p': p.parallelism,
        'salt': base64Encode(salt),
        'cipher': 'aes-256-gcm',
        'nonce': base64Encode(nonce),
      }));
      final key = await _derive(password, salt, p);
      try {
        final box = await AesGcm.with256bits()
            .encrypt(zip, secretKey: key, nonce: nonce, aad: header);
        final size = 12 + header.length + box.cipherText.length + 16;
        checkBackupFileSize(size);
        final output = Uint8List(size)..setAll(0, _magic);
        ByteData.sublistView(output, 8, 12)
            .setUint32(0, header.length, Endian.big);
        output.setAll(12, header);
        output.setAll(12 + header.length, box.cipherText);
        output.setAll(size - 16, box.mac.bytes);
        return output;
      } finally {
        key.destroy();
      }
    });
  }

  Future<Uint8List> decrypt(Uint8List bytes, String password) {
    // Validate attacker-controlled cost parameters before spawning expensive work.
    final header = _readHeader(bytes);
    return Isolate.run(() async {
      final key = await _derive(password, header.salt, header.params);
      try {
        final plaintext = await AesGcm.with256bits().decrypt(
          SecretBox(
              Uint8List.sublistView(
                  bytes, header.bodyOffset, bytes.length - 16),
              nonce: header.nonce,
              mac: Mac(Uint8List.sublistView(bytes, bytes.length - 16))),
          secretKey: key,
          aad: header.bytes,
        );
        return Uint8List.fromList(plaintext);
      } on SecretBoxAuthenticationError {
        throw const KitsuBackupException(BackupErrorCode.wrongPassword);
      } finally {
        key.destroy();
      }
    });
  }
}

Future<SecretKey> _derive(
    String password, List<int> salt, Argon2idParams p) async {
  final passwordBytes = Uint8List.fromList(utf8.encode(password));
  final secret = SecretKey(passwordBytes);
  try {
    return await Argon2id(
            memory: p.memoryKiB,
            iterations: p.iterations,
            parallelism: p.parallelism,
            hashLength: 32)
        .deriveKey(secretKey: secret, nonce: salt);
  } finally {
    secret.destroy();
    passwordBytes.fillRange(0, passwordBytes.length, 0);
  }
}
