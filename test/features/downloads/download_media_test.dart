import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/features/downloads/utils/download_media.dart';
import 'package:kitsu/features/downloads/downloads.dart';

void main() {
  test(
      'selects nonempty media variants and upgrades HTTP without losing signatures',
      () {
    expect(
        resolveDownloadUrl(const BooruPost(
            postId: '1',
            originalUrl: '  ',
            sampleUrl:
                'http://cdn.example.test/art.webp?e=123&sig=synthetic%2Bvalue')),
        'https://cdn.example.test/art.webp?e=123&sig=synthetic%2Bvalue');
    expect(
        resolveDownloadUrl(const BooruPost(
            postId: '1', thumbnailUrl: 'https://cdn.example.test/art.jpg')),
        'https://cdn.example.test/art.jpg');
    expect(normalizeDownloadUrl('file:///private/art.png'), isEmpty);
    expect(normalizeDownloadUrl('https://user:synthetic@cdn.example.test/a'),
        isEmpty);
  });

  for (final entry in {
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'gif': 'image/gif',
    'webp': 'image/webp',
    'avif': 'image/avif',
    'mp4': 'video/mp4',
    'webm': 'video/webm',
    'mov': 'video/quicktime',
    'mkv': 'video/x-matroska',
    'bin': 'application/octet-stream',
  }.entries) {
    test('${entry.key} has a compatible MIME, destination and filename', () {
      final post = BooruPost(
          postId: '1',
          originalUrl:
              'https://cdn.example.test/art.${entry.key}?token=synthetic',
          mediaFormat: '');
      final name = const FilenameTemplateRenderer().render(
          template: '{id}.{ext}',
          post: post,
          site: 'Example',
          profile: 'Example');
      expect(name, '1.${entry.key}');
      expect(downloadMimeType(entry.key), entry.value);
      final root = entry.value.startsWith('image/')
          ? 'Pictures'
          : entry.value.startsWith('video/')
              ? 'Movies'
              : 'Download';
      expect(downloadMediaFolder('Pictures/Kitsu', entry.value), '$root/Kitsu');
      expect(
          downloadMediaFolder('Download/Kitsu', entry.value), 'Download/Kitsu');
    });
  }

  test(
      'fallback variant extension overrides original metadata and custom suffix',
      () {
    const post = BooruPost(
        postId: '1',
        sampleUrl: 'https://cdn.example.test/a.jpg',
        mediaFormat: 'webm');
    expect(
        const FilenameTemplateRenderer().render(
            template: '{id}.webm',
            post: post,
            site: 'Example',
            profile: 'Example'),
        '1.jpg');
  });
}
