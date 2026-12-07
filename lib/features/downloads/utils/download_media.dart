import 'package:path/path.dart' as p;

import '../../../core/booru/booru.dart';

/// Keep signed queries intact; upgrade legacy links without allowing cleartext.
String normalizeDownloadUrl(String raw) {
  final uri = Uri.tryParse(raw.trim());
  if (uri == null ||
      uri.host.isEmpty ||
      !const ['http', 'https'].contains(uri.scheme) ||
      uri.userInfo.isNotEmpty) {
    return '';
  }
  return uri.scheme == 'http'
      ? uri.replace(scheme: 'https').toString()
      : raw.trim();
}

String resolveDownloadUrl(BooruPost post) {
  for (final raw in [post.originalUrl, post.sampleUrl, post.thumbnailUrl]) {
    final url = normalizeDownloadUrl(raw ?? '');
    if (url.isNotEmpty) return url;
  }
  return '';
}

String downloadExtension(BooruPost post) {
  final urlExt = p
      .extension(Uri.tryParse(resolveDownloadUrl(post))?.path ?? '')
      .replaceFirst('.', '')
      .toLowerCase();
  // The actual selected variant can differ from the original's metadata.
  if (downloadMimeType(urlExt) != 'application/octet-stream') return urlExt;
  final format =
      (post.mediaFormat ?? '').trim().toLowerCase().replaceFirst('.', '');
  return RegExp(r'^[a-z0-9]{1,10}$').hasMatch(format) ? format : 'bin';
}

String downloadMimeType(String ext) =>
    const {
      'jpg': 'image/jpeg',
      'jpeg': 'image/jpeg',
      'png': 'image/png',
      'gif': 'image/gif',
      'webp': 'image/webp',
      'avif': 'image/avif',
      'mp4': 'video/mp4',
      'm4v': 'video/mp4',
      'webm': 'video/webm',
      'mov': 'video/quicktime',
      'mkv': 'video/x-matroska',
      'avi': 'video/x-msvideo',
    }[ext.toLowerCase()] ??
    'application/octet-stream';

String downloadMediaFolder(String folder, String mime) {
  final parts = folder
      .replaceAll('\\', '/')
      .split('/')
      .where((p) => p.isNotEmpty && p != '.' && p != '..')
      .toList();
  final explicitDownloads =
      parts.isNotEmpty && const ['Download', 'Downloads'].contains(parts.first);
  if (parts.isNotEmpty &&
      const ['Pictures', 'Movies', 'Download', 'Downloads']
          .contains(parts.first)) {
    parts.removeAt(0);
  }
  final root = explicitDownloads ||
          (!mime.startsWith('image/') && !mime.startsWith('video/'))
      ? 'Download'
      : mime.startsWith('video/')
          ? 'Movies'
          : 'Pictures';
  return [root, ...parts].join('/');
}
