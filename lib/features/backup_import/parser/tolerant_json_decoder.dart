import 'dart:convert';
import 'dart:typed_data';

enum BackupParseErrorCode {
  fileNotFound,
  fileReadError,
  emptyInput,
  invalidZipArchive,
  invalidJson,
  unsupportedFileFormat,
}

/// Domain exception raised when a backup input cannot be parsed at all.
///
/// Never includes sensitive credential values in [message] or [toString].
class BackupParseException implements Exception {
  const BackupParseException(
    this.code, {
    this.sourceFile,
    this.detail,
  });

  final BackupParseErrorCode code;
  final String? sourceFile;
  final String? detail;

  @override
  String toString() =>
      'BackupParseException(code: $code, sourceFile: $sourceFile, detail: $detail)';
}

/// Result of [tolerantJsonDecode] or [tolerantJsonDecodeBytes].
class TolerantJsonResult {
  const TolerantJsonResult({
    required this.data,
    required this.recoveredTrailingBytes,
    required this.trailingByteCount,
  });

  final dynamic data;
  final bool recoveredTrailingBytes;
  final int trailingByteCount;
}

/// Decodes JSON with recovery for trailing corrupted garbage bytes after the
/// closing brace/bracket of the top-level JSON object or array.
///
/// Real Boorusama 4.6.3 exports (notably `boorusama_profiles_*.json`) can have
/// leftover bytes after the root `}` due to file overwrite without truncation.
///
/// - Fast-paths valid JSON via standard [jsonDecode].
/// - On [FormatException], scans JSON strings, escape sequences, and nested
///   `{}` / `[]` delimiters to extract the first complete top-level JSON value.
/// - Rejects truncated, empty, or structurally invalid JSON with a
///   [FormatException].
TolerantJsonResult tolerantJsonDecode(String raw) {
  final cleaned = _stripBom(raw);
  if (cleaned.trim().isEmpty) {
    throw const FormatException('Empty JSON input');
  }

  try {
    final decoded = jsonDecode(cleaned);
    return TolerantJsonResult(
      data: decoded,
      recoveredTrailingBytes: false,
      trailingByteCount: 0,
    );
  } on FormatException {
    final endIndex = _findRootJsonEndIndex(cleaned);
    if (endIndex == null) {
      rethrow;
    }

    final startIndex = _firstNonWhitespaceIndex(cleaned);
    final prefix = cleaned.substring(startIndex, endIndex + 1);
    final trailing = cleaned.substring(endIndex + 1);

    // If there are no non-whitespace trailing characters, standard jsonDecode
    // already failed on the root JSON itself, so propagate the original error.
    if (trailing.trim().isEmpty) {
      rethrow;
    }

    // Validate and decode the extracted root JSON strictly.
    final decoded = jsonDecode(prefix);
    final trailingBytes = utf8.encode(trailing).length;

    return TolerantJsonResult(
      data: decoded,
      recoveredTrailingBytes: true,
      trailingByteCount: trailingBytes,
    );
  }
}

/// UTF-8 decodes [bytes] and runs [tolerantJsonDecode].
///
/// If trailing corrupted bytes contain invalid UTF-8 sequences, scans the raw
/// UTF-8 bytes directly to locate the closing root `}`/`]` and decodes ONLY the
/// recovered prefix slice with strict UTF-8 (`allowMalformed: false`) and
/// [jsonDecode]. Malformed UTF-8 bytes inside the JSON payload itself are
/// always rejected with a [FormatException].
TolerantJsonResult tolerantJsonDecodeBytes(Uint8List bytes) {
  if (bytes.isEmpty) {
    throw const FormatException('Empty JSON byte buffer');
  }

  try {
    final raw = utf8.decode(bytes, allowMalformed: false);
    return tolerantJsonDecode(raw);
  } on FormatException {
    var bomOffset = 0;
    if (bytes.length >= 3 &&
        bytes[0] == 0xEF &&
        bytes[1] == 0xBB &&
        bytes[2] == 0xBF) {
      bomOffset = 3;
    }

    final startByteIndex = _firstNonWhitespaceByteIndex(bytes, bomOffset);
    if (startByteIndex < 0) {
      rethrow;
    }

    final endByteIndex = _findRootJsonEndByteIndex(bytes, startByteIndex);
    if (endByteIndex == null) {
      rethrow;
    }

    // Require at least one non-whitespace trailing byte; otherwise standard
    // decoding already failed on the root JSON itself.
    final firstTrailingNonWs =
        _firstNonWhitespaceByteIndex(bytes, endByteIndex + 1);
    if (firstTrailingNonWs < 0) {
      rethrow;
    }

    // Decode ONLY the recovered root JSON prefix strictly (rejecting any
    // malformed UTF-8 inside the JSON payload rather than replacing with U+FFFD).
    final prefixBytes = bytes.sublist(startByteIndex, endByteIndex + 1);
    final prefix = utf8.decode(prefixBytes, allowMalformed: false);
    final decoded = jsonDecode(prefix);
    final trailingBytes = bytes.length - (endByteIndex + 1);

    return TolerantJsonResult(
      data: decoded,
      recoveredTrailingBytes: true,
      trailingByteCount: trailingBytes,
    );
  }
}

String _stripBom(String input) {
  if (input.isNotEmpty && input.codeUnitAt(0) == 0xFEFF) {
    return input.substring(1);
  }
  return input;
}

int _firstNonWhitespaceIndex(String input) {
  for (var i = 0; i < input.length; i++) {
    final c = input.codeUnitAt(i);
    if (c != 0x20 && c != 0x09 && c != 0x0A && c != 0x0D) {
      return i;
    }
  }
  return -1;
}

int _firstNonWhitespaceByteIndex(Uint8List bytes, int startOffset) {
  for (var i = startOffset; i < bytes.length; i++) {
    final b = bytes[i];
    if (b != 0x20 && b != 0x09 && b != 0x0A && b != 0x0D) {
      return i;
    }
  }
  return -1;
}

/// Finds the inclusive byte index of the closing `}` or `]` matching the root
/// opening `{` or `[` starting at [startOffset].
///
/// Scanning raw UTF-8 bytes directly is sound because ASCII structural bytes
/// (`{`, `}`, `[`, `]`, `"`, `\`, `0x00..0x7F`) never appear as part of any
/// multi-byte UTF-8 sequence (`>= 0x80`).
int? _findRootJsonEndByteIndex(Uint8List bytes, int startOffset) {
  final start = _firstNonWhitespaceByteIndex(bytes, startOffset);
  if (start < 0) {
    return null;
  }

  final firstByte = bytes[start];
  if (firstByte != 0x7B /* { */ && firstByte != 0x5B /* [ */) {
    return null;
  }

  final expectedClosers = <int>[];
  var inString = false;
  var escaped = false;

  for (var i = start; i < bytes.length; i++) {
    final b = bytes[i];

    if (inString) {
      if (escaped) {
        escaped = false;
      } else if (b == 0x5C /* \ */) {
        escaped = true;
      } else if (b == 0x22 /* " */) {
        inString = false;
      }
      continue;
    }

    if (b == 0x22 /* " */) {
      inString = true;
      continue;
    }

    if (b == 0x7B /* { */) {
      expectedClosers.add(0x7D /* } */);
    } else if (b == 0x5B /* [ */) {
      expectedClosers.add(0x5D /* ] */);
    } else if (b == 0x7D /* } */ || b == 0x5D /* ] */) {
      if (expectedClosers.isEmpty || expectedClosers.last != b) {
        return null;
      }
      expectedClosers.removeLast();
      if (expectedClosers.isEmpty) {
        return i;
      }
    }
  }

  // Reached EOF while still inside root container or string -> truncated JSON.
  return null;
}

/// Finds the inclusive index of the closing `}` or `]` matching the root
/// opening `{` or `[`. Returns `null` if the root does not start with `{`/`[`,
/// delimiters mismatch, or the document is truncated.
int? _findRootJsonEndIndex(String input) {
  final start = _firstNonWhitespaceIndex(input);
  if (start < 0) {
    return null;
  }

  final firstChar = input.codeUnitAt(start);
  if (firstChar != 0x7B /* { */ && firstChar != 0x5B /* [ */) {
    return null;
  }

  final expectedClosers = <int>[];
  var inString = false;
  var escaped = false;

  for (var i = start; i < input.length; i++) {
    final c = input.codeUnitAt(i);

    if (inString) {
      if (escaped) {
        escaped = false;
      } else if (c == 0x5C /* \ */) {
        escaped = true;
      } else if (c == 0x22 /* " */) {
        inString = false;
      }
      continue;
    }

    if (c == 0x22 /* " */) {
      inString = true;
      continue;
    }

    if (c == 0x7B /* { */) {
      expectedClosers.add(0x7D /* } */);
    } else if (c == 0x5B /* [ */) {
      expectedClosers.add(0x5D /* ] */);
    } else if (c == 0x7D /* } */ || c == 0x5D /* ] */) {
      if (expectedClosers.isEmpty || expectedClosers.last != c) {
        return null;
      }
      expectedClosers.removeLast();
      if (expectedClosers.isEmpty) {
        return i;
      }
    }
  }

  // Reached EOF while still inside root container or string -> truncated JSON.
  return null;
}
