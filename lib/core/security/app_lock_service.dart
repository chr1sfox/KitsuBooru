import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class PrivacySecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class FlutterSecurePrivacySecretStore implements PrivacySecretStore {
  FlutterSecurePrivacySecretStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(storageNamespace: 'kitsu_credentials'),
            );
  final FlutterSecureStorage _storage;
  @override
  Future<String?> read(String key) => _storage.read(key: key);
  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);
  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

class InMemoryPrivacySecretStore implements PrivacySecretStore {
  final Map<String, String> _values = {};
  @override
  Future<String?> read(String key) async => _values[key];
  @override
  Future<void> write(String key, String value) async {
    _values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _values.remove(key);
  }
}

// FIPS 180-4 SHA-256. All arithmetic is explicitly reduced to 32 bits.
const _k = <int>[
  0x428a2f98,
  0x71374491,
  0xb5c0fbcf,
  0xe9b5dba5,
  0x3956c25b,
  0x59f111f1,
  0x923f82a4,
  0xab1c5ed5,
  0xd807aa98,
  0x12835b01,
  0x243185be,
  0x550c7dc3,
  0x72be5d74,
  0x80deb1fe,
  0x9bdc06a7,
  0xc19bf174,
  0xe49b69c1,
  0xefbe4786,
  0x0fc19dc6,
  0x240ca1cc,
  0x2de92c6f,
  0x4a7484aa,
  0x5cb0a9dc,
  0x76f988da,
  0x983e5152,
  0xa831c66d,
  0xb00327c8,
  0xbf597fc7,
  0xc6e00bf3,
  0xd5a79147,
  0x06ca6351,
  0x14292967,
  0x27b70a85,
  0x2e1b2138,
  0x4d2c6dfc,
  0x53380d13,
  0x650a7354,
  0x766a0abb,
  0x81c2c92e,
  0x92722c85,
  0xa2bfe8a1,
  0xa81a664b,
  0xc24b8b70,
  0xc76c51a3,
  0xd192e819,
  0xd6990624,
  0xf40e3585,
  0x106aa070,
  0x19a4c116,
  0x1e376c08,
  0x2748774c,
  0x34b0bcb5,
  0x391c0cb3,
  0x4ed8aa4a,
  0x5b9cca4f,
  0x682e6ff3,
  0x748f82ee,
  0x78a5636f,
  0x84c87814,
  0x8cc70208,
  0x90befffa,
  0xa4506ceb,
  0xbef9a3f7,
  0xc67178f2,
];
int _rotr(int x, int n) => ((x >> n) | (x << (32 - n))) & 0xffffffff;

/// SHA-256 digest of arbitrary bytes.
Uint8List sha256(List<int> input) {
  final length = input.length;
  final size = ((length + 9 + 63) ~/ 64) * 64;
  final data = Uint8List(size)..setRange(0, length, input);
  data[length] = 0x80;
  ByteData.sublistView(data).setUint64(size - 8, length * 8, Endian.big);
  final h = <int>[
    0x6a09e667,
    0xbb67ae85,
    0x3c6ef372,
    0xa54ff53a,
    0x510e527f,
    0x9b05688c,
    0x1f83d9ab,
    0x5be0cd19
  ];
  final w = Uint32List(64);
  final view = ByteData.sublistView(data);
  for (var offset = 0; offset < size; offset += 64) {
    for (var i = 0; i < 16; i++) {
      w[i] = view.getUint32(offset + i * 4, Endian.big);
    }
    for (var i = 16; i < 64; i++) {
      final x = w[i - 15], y = w[i - 2];
      w[i] = (w[i - 16] +
              (_rotr(x, 7) ^ _rotr(x, 18) ^ (x >> 3)) +
              w[i - 7] +
              (_rotr(y, 17) ^ _rotr(y, 19) ^ (y >> 10))) &
          0xffffffff;
    }
    var a = h[0],
        b = h[1],
        c = h[2],
        d = h[3],
        e = h[4],
        f = h[5],
        g = h[6],
        z = h[7];
    for (var i = 0; i < 64; i++) {
      final t1 = (z +
              (_rotr(e, 6) ^ _rotr(e, 11) ^ _rotr(e, 25)) +
              ((e & f) ^ ((~e) & g)) +
              _k[i] +
              w[i]) &
          0xffffffff;
      final t2 = ((_rotr(a, 2) ^ _rotr(a, 13) ^ _rotr(a, 22)) +
              ((a & b) ^ (a & c) ^ (b & c))) &
          0xffffffff;
      z = g;
      g = f;
      f = e;
      e = (d + t1) & 0xffffffff;
      d = c;
      c = b;
      b = a;
      a = (t1 + t2) & 0xffffffff;
    }
    final v = [a, b, c, d, e, f, g, z];
    for (var i = 0; i < 8; i++) {
      h[i] = (h[i] + v[i]) & 0xffffffff;
    }
  }
  final digest = Uint8List(32);
  final out = ByteData.sublistView(digest);
  for (var i = 0; i < 8; i++) {
    out.setUint32(i * 4, h[i], Endian.big);
  }
  return digest;
}

/// HMAC using SHA-256 (RFC 2104).
Uint8List hmacSha256(List<int> key, List<int> message) {
  final normalized = key.length > 64 ? sha256(key) : key;
  final inner = Uint8List(64 + message.length), outer = Uint8List(96);
  for (var i = 0; i < 64; i++) {
    final byte = i < normalized.length ? normalized[i] : 0;
    inner[i] = byte ^ 0x36;
    outer[i] = byte ^ 0x5c;
  }
  inner.setRange(64, inner.length, message);
  outer.setRange(64, 96, sha256(inner));
  return sha256(outer);
}

/// PBKDF2-HMAC-SHA256 (RFC 8018), with a configurable derived-key length.
Uint8List pbkdf2HmacSha256(List<int> password, List<int> salt, int iterations,
    {int length = 32}) {
  if (iterations < 1 || length < 1 || length > 0xffffffff * 32) {
    throw ArgumentError('Invalid PBKDF2 parameters');
  }
  final result = Uint8List(length);
  for (var block = 1, offset = 0; offset < length; block++, offset += 32) {
    final input = Uint8List(salt.length + 4)..setRange(0, salt.length, salt);
    ByteData.sublistView(input).setUint32(salt.length, block, Endian.big);
    var u = hmacSha256(password, input);
    final t = Uint8List.fromList(u);
    for (var i = 1; i < iterations; i++) {
      u = hmacSha256(password, u);
      for (var j = 0; j < 32; j++) {
        t[j] ^= u[j];
      }
    }
    final count = min(32, length - offset);
    result.setRange(offset, offset + count, t);
  }
  return result;
}

bool _constantTimeEquals(List<int> a, List<int> b) {
  var difference = a.length ^ b.length;
  final length = max(a.length, b.length);
  for (var i = 0; i < length; i++) {
    difference |= (i < a.length ? a[i] : 0) ^ (i < b.length ? b[i] : 0);
  }
  return difference == 0;
}

class AppLockService {
  AppLockService({PrivacySecretStore? secretStore})
      : _store = secretStore ?? FlutterSecurePrivacySecretStore();
  static const String pinStorageKey = 'kitsu.privacy.pin.v1';
  static const _iterations = 20000;
  final PrivacySecretStore _store;
  static bool isValidPinFormat(String pin) =>
      RegExp(r'^[0-9]{4,6}$').hasMatch(pin);
  static ({Uint8List salt, Uint8List hash, int iter})? _parseRecord(
      String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final data = jsonDecode(raw);
      if (data is! Map<String, dynamic> ||
          data['v'] != 1 ||
          data['iter'] != _iterations ||
          data['salt'] is! String ||
          data['hash'] is! String) {
        return null;
      }
      final salt = base64Decode(data['salt'] as String);
      final hash = base64Decode(data['hash'] as String);
      if (salt.length != 16 || hash.length != 32) return null;
      return (salt: salt, hash: hash, iter: data['iter'] as int);
    } on FormatException {
      return null;
    }
  }

  Future<bool> hasPin() async =>
      _parseRecord(await _store.read(pinStorageKey)) != null;
  Future<void> setPin(String pin) async {
    if (!isValidPinFormat(pin)) {
      throw ArgumentError('PIN must contain 4 to 6 digits');
    }
    final random = Random.secure();
    final salt =
        Uint8List.fromList(List.generate(16, (_) => random.nextInt(256)));
    final hash = pbkdf2HmacSha256(utf8.encode(pin), salt, _iterations);
    await _store.write(
        pinStorageKey,
        jsonEncode({
          'v': 1,
          'iter': _iterations,
          'salt': base64Encode(salt),
          'hash': base64Encode(hash)
        }));
  }

  Future<bool> verifyPin(String pin) async {
    if (!isValidPinFormat(pin)) return false;
    final record = _parseRecord(await _store.read(pinStorageKey));
    if (record == null) return false;
    return _constantTimeEquals(
        pbkdf2HmacSha256(utf8.encode(pin), record.salt, record.iter),
        record.hash);
  }

  Future<void> clearPin() => _store.delete(pinStorageKey);
  static bool shouldLockAfterBackground(
          {required DateTime? backgroundedAt,
          required DateTime now,
          required int timeoutSeconds}) =>
      backgroundedAt != null &&
      now.difference(backgroundedAt).inSeconds >= timeoutSeconds;
}
