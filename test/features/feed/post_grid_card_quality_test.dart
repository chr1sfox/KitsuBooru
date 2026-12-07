import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/core/booru/booru.dart';
import 'package:kitsu/core/models/booru_api_type.dart';
import 'package:kitsu/features/feed/presentation/post_grid_card.dart';
import 'package:kitsu/l10n/generated/app_localizations.dart';

void main() {
  testWidgets('thumbnail quality changes URL and bounded decode size',
      (tester) async {
    Widget card(GridThumbnailQuality quality) => MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
              body: SizedBox(
                  width: 200,
                  height: 200,
                  child: PostGridCard(
                    post: const BooruPost(
                        postId: '1',
                        thumbnailUrl: 'https://example.test/preview',
                        sampleUrl: 'https://example.test/sample'),
                    profileId: 1,
                    apiType: BooruApiType.danbooru,
                    thumbnailQuality: quality,
                    maxThumbnailDecodePx: 800,
                    bookmarked: false,
                    selected: false,
                    onTap: () {},
                    onLongPress: () {},
                    onBookmark: () {},
                  ))),
        );
    await tester.pumpWidget(card(GridThumbnailQuality.low));
    var image =
        tester.widget<CachedNetworkImage>(find.byType(CachedNetworkImage));
    expect(image.imageUrl, 'https://example.test/preview');
    expect(image.memCacheWidth, 360);
    await tester.pumpWidget(card(GridThumbnailQuality.medium));
    image = tester.widget<CachedNetworkImage>(find.byType(CachedNetworkImage));
    expect(image.imageUrl, 'https://example.test/sample');
    expect(image.memCacheWidth, 600);
    await tester.pumpWidget(card(GridThumbnailQuality.high));
    image = tester.widget<CachedNetworkImage>(find.byType(CachedNetworkImage));
    expect(image.imageUrl, 'https://example.test/sample');
    expect(image.memCacheWidth, 800);
  });
}
