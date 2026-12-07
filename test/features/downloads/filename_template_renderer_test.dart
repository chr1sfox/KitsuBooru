import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/features/downloads/downloads.dart';
import 'package:kitsu/core/booru/booru.dart';

void main() {
  const renderer = FilenameTemplateRenderer();
  const post = BooruPost(
    postId: '42',
    md5: 'abc123',
    originalUrl: 'https://cdn.invalid/file.png?token=synthetic',
    mediaFormat: 'png',
    sourceUrl: 'https://site.invalid/posts/42',
    rating: PostRating.general,
    tags: ['sample_artist', 'blue_hair'],
    tagCategories: {'sample_artist': TagCategory.artist},
    width: 800,
    height: 600,
  );

  test('renders every supported token and extension', () {
    expect(
        renderer.render(
            template: '{site}-{profile}-{id}-{md5}-{artist}.{ext}',
            post: post,
            site: 'Example',
            profile: 'Main'),
        'Example-Main-42-abc123-sample_artist.png');
  });
  test('removes traversal and illegal path characters and clamps length', () {
    final name = renderer.render(
        template: '../{site}/..\\{id}:*?"<>|${'{md5}' * 200}.{ext}',
        post: post,
        site: 'a/b',
        profile: 'p');
    expect(name, isNot(contains('..')));
    expect(name, isNot(contains('/')));
    expect(name, isNot(contains('\\')));
    expect(name.length, lessThanOrEqualTo(180));
  });
  test('creates JSON and text sidecars without credentials', () {
    final json =
        renderer.sidecar(format: SidecarMetadataFormat.json, post: post)!;
    expect(json, contains('"postId": "42"'));
    expect(json, contains('"tags"'));
    expect(json, isNot(contains('token=synthetic')));
    expect(renderer.sidecar(format: SidecarMetadataFormat.txt, post: post),
        'sample_artist\nblue_hair');
    expect(renderer.sidecar(format: SidecarMetadataFormat.none, post: post),
        isNull);
  });
  test('sidecar strips credentials when the source has only secret query keys',
      () {
    final json = renderer.sidecar(
        format: SidecarMetadataFormat.json,
        post: post.copyWith(
            sourceUrl:
                'https://synthetic:credential@site.invalid/posts/42?token=synthetic-secret#private'))!;
    expect(json, contains('https://site.invalid/posts/42'));
    expect(json, isNot(contains('synthetic-secret')));
    expect(json, isNot(contains('credential')));
    expect(json, isNot(contains('private')));
  });
}
