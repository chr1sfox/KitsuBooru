import '../../../core/models/booru_api_type.dart';

class BooruSitePreset {
  const BooruSitePreset(this.name, this.baseUrl, this.apiType);
  final String name;
  final String baseUrl;
  final BooruApiType apiType;
}

const booruSitePresets = <BooruSitePreset>[
  BooruSitePreset(
      'Danbooru', 'https://danbooru.donmai.us', BooruApiType.danbooru),
  BooruSitePreset(
      'Safebooru', 'https://safebooru.org', BooruApiType.gelbooruV2),
  BooruSitePreset('Gelbooru', 'https://gelbooru.com', BooruApiType.gelbooru),
  BooruSitePreset('Rule34', 'https://rule34.xxx', BooruApiType.gelbooruV2),
  BooruSitePreset('e621', 'https://e621.net', BooruApiType.e621),
  BooruSitePreset('e926', 'https://e926.net', BooruApiType.e621),
  BooruSitePreset('Sankaku Complex', 'https://chan.sankakucomplex.com',
      BooruApiType.sankaku),
  BooruSitePreset('Sankaku App', 'https://sankaku.app', BooruApiType.sankaku),
  BooruSitePreset('Yande.re', 'https://yande.re', BooruApiType.moebooru),
  BooruSitePreset(
      'Zerochan', 'https://www.zerochan.net', BooruApiType.zerochan),
  BooruSitePreset(
      'Rule34 Paheal', 'https://rule34.paheal.net', BooruApiType.shimmie2),
];
