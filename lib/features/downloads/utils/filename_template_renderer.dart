import 'dart:convert';

import 'package:path/path.dart' as p;

import '../../../core/booru/booru.dart';
import '../models/download_models.dart';
import 'download_media.dart';

class FilenameTemplateRenderer {
  const FilenameTemplateRenderer();

  String render(
      {required String template,
      required BooruPost post,
      required String site,
      required String profile}) {
    final ext = downloadExtension(post);
    final values = <String, String>{
      'site': site,
      'profile': profile,
      'id': post.postId,
      'md5': post.md5 ?? '',
      'artist': post.tags
          .where((t) => post.tagCategories[t] == TagCategory.artist)
          .join('_'),
      'character': post.tags
          .where((t) => post.tagCategories[t] == TagCategory.character)
          .join('_'),
      'copyright': post.tags
          .where((t) => post.tagCategories[t] == TagCategory.copyright)
          .join('_'),
      'rating': post.rating.name,
      'ext': ext
    };
    var name = template.replaceAllMapped(
        RegExp(r'\{(site|profile|id|md5|artist|character|copyright|rating|ext)\}'),
        (m) => values[m[1]] ?? '');
    name = _clean(name,
        fallback: 'post_${_clean(post.postId, fallback: 'media')}');
    if (p.extension(name).toLowerCase() != '.$ext') {
      name = '${p.basenameWithoutExtension(name)}.$ext';
    }
    if (name.length > 180) {
      final extension = p.extension(name);
      name =
          '${name.substring(0, 180 - extension.length).replaceAll(RegExp(r'[ ._-]+$'), '')}$extension';
    }
    return name;
  }

  String? sidecar(
      {required SidecarMetadataFormat format, required BooruPost post}) {
    switch (format) {
      case SidecarMetadataFormat.none:
        return null;
      case SidecarMetadataFormat.txt:
        return post.tags.join('\n');
      case SidecarMetadataFormat.json:
        return const JsonEncoder.withIndent('  ').convert({
          'postId': post.postId,
          'md5': post.md5,
          'sourceUrl': _safeSourceUrl(post.sourceUrl),
          'rating': post.rating.name,
          'tags': post.tags,
          'width': post.width,
          'height': post.height
        });
    }
  }

  String? _safeSourceUrl(String? raw) {
    final uri = Uri.tryParse(raw ?? '');
    if (uri == null ||
        !const ['https', 'http'].contains(uri.scheme) ||
        uri.host.isEmpty) return null;
    const secretKeys = {
      'token',
      'access_token',
      'refresh_token',
      'apikey',
      'accesstoken',
      'refreshtoken',
      'api_key',
      'key',
      'password',
      'password_hash',
      'passwordhash',
      'passhash',
      'pass_hash',
      'session',
      'session_id',
      'sessionid',
      'auth',
      'authorization',
      'cookie',
      'signature',
      'sig'
    };
    final safeQuery = Map<String, String>.fromEntries(
      uri.queryParameters.entries
          .where((e) => !secretKeys.contains(e.key.toLowerCase())),
    );
    return uri
        .replace(
            userInfo: '',
            query: Uri(queryParameters: safeQuery).query,
            fragment: '')
        .toString();
  }

  String _clean(String raw, {required String fallback}) {
    var value = raw
        .replaceAll('..', '')
        .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_')
        .replaceAll(RegExp(r'\s+'), '_')
        .replaceAll(RegExp(r'^\.+|\.+$'), '')
        .replaceAll(RegExp(r'_+'), '_')
        .trim();
    if (value.isEmpty) value = fallback;
    return value;
  }
}
