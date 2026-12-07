import '../../../core/booru/booru.dart';
import '../../../core/models/booru_api_type.dart';
import '../../../core/models/blacklist_scope.dart';
import '../../../core/network/network.dart';
import '../../../l10n/generated/app_localizations.dart';
import '../../../app/theme/kitsu_theme.dart';

String sortLabel(AppLocalizations l, PostSortOrder value) => switch (value) {
      PostSortOrder.newest => l.sortNewest,
      PostSortOrder.oldest => l.sortOldest,
      PostSortOrder.score => l.sortScore,
      PostSortOrder.favorites => l.sortFavorites,
      PostSortOrder.random => l.sortRandom,
    };
String ratingLabel(AppLocalizations l, PostRating value) => switch (value) {
      PostRating.general => l.ratingGeneral,
      PostRating.sensitive => l.ratingSensitive,
      PostRating.questionable => l.ratingQuestionable,
      PostRating.explicit => l.ratingExplicit,
      PostRating.unknown => l.ratingUnknown,
    };
String categoryLabel(AppLocalizations l, TagCategory value) => switch (value) {
      TagCategory.general => l.categoryGeneral,
      TagCategory.artist => l.categoryArtist,
      TagCategory.character => l.categoryCharacter,
      TagCategory.copyright => l.categoryCopyright,
      TagCategory.meta => l.categoryMeta,
      TagCategory.species => l.categorySpecies,
      TagCategory.lore => l.categoryLore,
      TagCategory.studio => l.categoryStudio,
      TagCategory.unknown => l.categoryUnknown,
    };
String scopeLabel(AppLocalizations l, BlacklistScope value) => switch (value) {
      BlacklistScope.global => l.scopeGlobal,
      BlacklistScope.server => l.scopeServer,
      BlacklistScope.profile => l.scopeProfile,
    };
String themeLabel(AppLocalizations l, KitsuThemeMode value) => switch (value) {
      KitsuThemeMode.light => l.themeLight,
      KitsuThemeMode.dark => l.themeDark,
      KitsuThemeMode.amoled => l.themeAmoled,
      KitsuThemeMode.system => l.themeSystem,
    };
String engineLabel(AppLocalizations l, BooruApiType value) => switch (value) {
      BooruApiType.danbooru => l.engineDanbooru,
      BooruApiType.gelbooru => l.engineGelbooru,
      BooruApiType.gelbooruV2 => l.engineGelbooruV2,
      BooruApiType.moebooru => l.engineMoebooru,
      BooruApiType.e621 => l.engineE621,
      BooruApiType.zerochan => l.engineZerochan,
      BooruApiType.sankaku => l.engineSankaku,
      BooruApiType.shimmie2 => l.engineShimmie2,
      BooruApiType.unknown => l.engineUnknown,
    };
String networkErrorLabel(AppLocalizations l, NetworkErrorCode code) =>
    switch (code) {
      NetworkErrorCode.unauthorized ||
      NetworkErrorCode.expiredToken ||
      NetworkErrorCode.forbidden =>
        l.errorAuth,
      NetworkErrorCode.rateLimited => l.errorRateLimit,
      _ => l.errorNetwork,
    };
