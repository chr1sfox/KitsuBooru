import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_ru.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale) : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate = _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates = <LocalizationsDelegate<dynamic>>[
    delegate,
    GlobalMaterialLocalizations.delegate,
    GlobalCupertinoLocalizations.delegate,
    GlobalWidgetsLocalizations.delegate,
  ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('ru')
  ];

  /// No description provided for @appTitle.
  ///
  /// In en, this message translates to:
  /// **'Kitsu'**
  String get appTitle;

  /// No description provided for @homeSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Local-only Android Booru client'**
  String get homeSubtitle;

  /// No description provided for @homeStageBannerTitle.
  ///
  /// In en, this message translates to:
  /// **'Welcome to Kitsu'**
  String get homeStageBannerTitle;

  /// No description provided for @homeStageBannerBody.
  ///
  /// In en, this message translates to:
  /// **'Add a profile manually, or restore a Kitsu or Boorusama backup.'**
  String get homeStageBannerBody;

  /// No description provided for @openBackupImport.
  ///
  /// In en, this message translates to:
  /// **'Import Boorusama Backup'**
  String get openBackupImport;

  /// No description provided for @backupImportTitle.
  ///
  /// In en, this message translates to:
  /// **'Boorusama Backup Import'**
  String get backupImportTitle;

  /// No description provided for @backupImportIntroTitle.
  ///
  /// In en, this message translates to:
  /// **'Import your Boorusama backup locally'**
  String get backupImportIntroTitle;

  /// No description provided for @backupImportIntroBody.
  ///
  /// In en, this message translates to:
  /// **'Select a Boorusama .zip archive or standalone .json backup files (profiles, bookmarks, blacklists, settings). Original files are read-only and never modified.'**
  String get backupImportIntroBody;

  /// No description provided for @backupImportSecurityNote.
  ///
  /// In en, this message translates to:
  /// **'Credentials (API keys, pass hashes, passwords, proxy credentials) are stored exclusively in Android Keystore-backed secure storage — never in plaintext SQLite.'**
  String get backupImportSecurityNote;

  /// No description provided for @backupImportSelectFilesButton.
  ///
  /// In en, this message translates to:
  /// **'Select Backup Files (.zip / .json)'**
  String get backupImportSelectFilesButton;

  /// No description provided for @backupImportChooseAnotherButton.
  ///
  /// In en, this message translates to:
  /// **'Choose Different Files'**
  String get backupImportChooseAnotherButton;

  /// No description provided for @backupImportConfirmButton.
  ///
  /// In en, this message translates to:
  /// **'Start Import'**
  String get backupImportConfirmButton;

  /// No description provided for @backupImportResetButton.
  ///
  /// In en, this message translates to:
  /// **'Import Another Backup'**
  String get backupImportResetButton;

  /// No description provided for @backupImportDoneButton.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get backupImportDoneButton;

  /// No description provided for @backupImportParsingTitle.
  ///
  /// In en, this message translates to:
  /// **'Reading backup files…'**
  String get backupImportParsingTitle;

  /// No description provided for @backupImportParsingBody.
  ///
  /// In en, this message translates to:
  /// **'Parsing archive and validating records without modifying local storage.'**
  String get backupImportParsingBody;

  /// No description provided for @backupImportImportingTitle.
  ///
  /// In en, this message translates to:
  /// **'Importing into Kitsu…'**
  String get backupImportImportingTitle;

  /// No description provided for @backupImportProgressCount.
  ///
  /// In en, this message translates to:
  /// **'{processed} of {total} items processed'**
  String backupImportProgressCount(int processed, int total);

  /// No description provided for @backupImportProgressSection.
  ///
  /// In en, this message translates to:
  /// **'Current section: {section}'**
  String backupImportProgressSection(String section);

  /// No description provided for @backupImportPreviewTitle.
  ///
  /// In en, this message translates to:
  /// **'Import Preview'**
  String get backupImportPreviewTitle;

  /// No description provided for @backupImportPreviewEmpty.
  ///
  /// In en, this message translates to:
  /// **'No importable records were found in the selected backup.'**
  String get backupImportPreviewEmpty;

  /// No description provided for @backupImportSourceLabel.
  ///
  /// In en, this message translates to:
  /// **'Source'**
  String get backupImportSourceLabel;

  /// No description provided for @backupImportVersionLabel.
  ///
  /// In en, this message translates to:
  /// **'Boorusama version'**
  String get backupImportVersionLabel;

  /// No description provided for @backupImportProfilesLabel.
  ///
  /// In en, this message translates to:
  /// **'Profiles'**
  String get backupImportProfilesLabel;

  /// No description provided for @backupImportCredentialsCountLabel.
  ///
  /// In en, this message translates to:
  /// **'Profiles with credentials (secure storage)'**
  String get backupImportCredentialsCountLabel;

  /// No description provided for @backupImportBookmarksLabel.
  ///
  /// In en, this message translates to:
  /// **'Bookmarks'**
  String get backupImportBookmarksLabel;

  /// No description provided for @backupImportGlobalBlacklistLabel.
  ///
  /// In en, this message translates to:
  /// **'Global blacklist rules'**
  String get backupImportGlobalBlacklistLabel;

  /// No description provided for @backupImportProfileBlacklistLabel.
  ///
  /// In en, this message translates to:
  /// **'Profile blacklist rules'**
  String get backupImportProfileBlacklistLabel;

  /// No description provided for @backupImportSettingsLabel.
  ///
  /// In en, this message translates to:
  /// **'Global settings'**
  String get backupImportSettingsLabel;

  /// No description provided for @backupImportFavoriteTagsDeferredLabel.
  ///
  /// In en, this message translates to:
  /// **'Favorite tags (deferred for future stage)'**
  String get backupImportFavoriteTagsDeferredLabel;

  /// No description provided for @backupImportDeferredSectionsLabel.
  ///
  /// In en, this message translates to:
  /// **'Deferred sections skipped in Stage 1'**
  String get backupImportDeferredSectionsLabel;

  /// No description provided for @backupImportYes.
  ///
  /// In en, this message translates to:
  /// **'Yes'**
  String get backupImportYes;

  /// No description provided for @backupImportNo.
  ///
  /// In en, this message translates to:
  /// **'No'**
  String get backupImportNo;

  /// No description provided for @backupImportReportTitle.
  ///
  /// In en, this message translates to:
  /// **'Import Complete'**
  String get backupImportReportTitle;

  /// No description provided for @backupImportReportSubtitle.
  ///
  /// In en, this message translates to:
  /// **'All changes were committed safely to local storage.'**
  String get backupImportReportSubtitle;

  /// No description provided for @backupImportServersCreatedLabel.
  ///
  /// In en, this message translates to:
  /// **'Servers created / reused'**
  String get backupImportServersCreatedLabel;

  /// No description provided for @backupImportServersCreatedValue.
  ///
  /// In en, this message translates to:
  /// **'{created} created, {reused} reused'**
  String backupImportServersCreatedValue(int created, int reused);

  /// No description provided for @backupImportProfilesResultLabel.
  ///
  /// In en, this message translates to:
  /// **'Profiles imported'**
  String get backupImportProfilesResultLabel;

  /// No description provided for @backupImportProfilesResultValue.
  ///
  /// In en, this message translates to:
  /// **'{created} created, {updated} updated, {stubs} auto-created'**
  String backupImportProfilesResultValue(int created, int updated, int stubs);

  /// No description provided for @backupImportCredentialsStoredLabel.
  ///
  /// In en, this message translates to:
  /// **'Credential sets secured'**
  String get backupImportCredentialsStoredLabel;

  /// No description provided for @backupImportBookmarksResultLabel.
  ///
  /// In en, this message translates to:
  /// **'Bookmarks imported'**
  String get backupImportBookmarksResultLabel;

  /// No description provided for @backupImportBookmarksResultValue.
  ///
  /// In en, this message translates to:
  /// **'{imported} imported, {duplicates} duplicates skipped'**
  String backupImportBookmarksResultValue(int imported, int duplicates);

  /// No description provided for @backupImportBlacklistsResultLabel.
  ///
  /// In en, this message translates to:
  /// **'Blacklist rules imported'**
  String get backupImportBlacklistsResultLabel;

  /// No description provided for @backupImportBlacklistsResultValue.
  ///
  /// In en, this message translates to:
  /// **'{imported} imported, {duplicates} duplicates skipped'**
  String backupImportBlacklistsResultValue(int imported, int duplicates);

  /// No description provided for @backupImportDurationLabel.
  ///
  /// In en, this message translates to:
  /// **'Duration'**
  String get backupImportDurationLabel;

  /// No description provided for @backupImportDurationMs.
  ///
  /// In en, this message translates to:
  /// **'{ms} ms'**
  String backupImportDurationMs(int ms);

  /// No description provided for @backupImportWarningsTitle.
  ///
  /// In en, this message translates to:
  /// **'Warnings ({count})'**
  String backupImportWarningsTitle(int count);

  /// No description provided for @backupImportSkippedTitle.
  ///
  /// In en, this message translates to:
  /// **'Skipped Records ({count})'**
  String backupImportSkippedTitle(int count);

  /// No description provided for @backupImportSkippedItemSummary.
  ///
  /// In en, this message translates to:
  /// **'{reason} ({count})'**
  String backupImportSkippedItemSummary(String reason, int count);

  /// No description provided for @backupImportErrorSourceFile.
  ///
  /// In en, this message translates to:
  /// **'File: {fileName}'**
  String backupImportErrorSourceFile(String fileName);

  /// No description provided for @backupErrorFileNotFound.
  ///
  /// In en, this message translates to:
  /// **'The selected backup file could not be found.'**
  String get backupErrorFileNotFound;

  /// No description provided for @backupErrorFileRead.
  ///
  /// In en, this message translates to:
  /// **'Unable to read the selected backup file.'**
  String get backupErrorFileRead;

  /// No description provided for @backupErrorEmptyInput.
  ///
  /// In en, this message translates to:
  /// **'No readable files were provided.'**
  String get backupErrorEmptyInput;

  /// No description provided for @backupErrorInvalidZip.
  ///
  /// In en, this message translates to:
  /// **'The selected .zip archive is invalid or corrupted.'**
  String get backupErrorInvalidZip;

  /// No description provided for @backupErrorInvalidJson.
  ///
  /// In en, this message translates to:
  /// **'The selected .json file could not be parsed.'**
  String get backupErrorInvalidJson;

  /// No description provided for @backupErrorUnsupportedFormat.
  ///
  /// In en, this message translates to:
  /// **'Unsupported backup file format. Select a Boorusama .zip or .json file.'**
  String get backupErrorUnsupportedFormat;

  /// No description provided for @backupErrorStorageFailure.
  ///
  /// In en, this message translates to:
  /// **'Import failed while saving to local storage. All changes were rolled back cleanly.'**
  String get backupErrorStorageFailure;

  /// No description provided for @backupErrorUnexpected.
  ///
  /// In en, this message translates to:
  /// **'An unexpected error occurred during backup import.'**
  String get backupErrorUnexpected;

  /// No description provided for @backupSectionManifest.
  ///
  /// In en, this message translates to:
  /// **'Manifest'**
  String get backupSectionManifest;

  /// No description provided for @backupSectionProfiles.
  ///
  /// In en, this message translates to:
  /// **'Profiles'**
  String get backupSectionProfiles;

  /// No description provided for @backupSectionBookmarks.
  ///
  /// In en, this message translates to:
  /// **'Bookmarks'**
  String get backupSectionBookmarks;

  /// No description provided for @backupSectionBlacklistedTags.
  ///
  /// In en, this message translates to:
  /// **'Blacklisted tags'**
  String get backupSectionBlacklistedTags;

  /// No description provided for @backupSectionSettings.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get backupSectionSettings;

  /// No description provided for @backupSectionFavoriteTags.
  ///
  /// In en, this message translates to:
  /// **'Favorite tags'**
  String get backupSectionFavoriteTags;

  /// No description provided for @backupSectionSearchHistories.
  ///
  /// In en, this message translates to:
  /// **'Search history'**
  String get backupSectionSearchHistories;

  /// No description provided for @backupSectionDownloads.
  ///
  /// In en, this message translates to:
  /// **'Downloads'**
  String get backupSectionDownloads;

  /// No description provided for @backupSectionUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown section'**
  String get backupSectionUnknown;

  /// No description provided for @backupWarningTrailingBytes.
  ///
  /// In en, this message translates to:
  /// **'Recovered trailing corrupted bytes in JSON ({bytes} bytes ignored).'**
  String backupWarningTrailingBytes(int bytes);

  /// No description provided for @backupWarningUnknownBooruEngine.
  ///
  /// In en, this message translates to:
  /// **'Encountered an unrecognized Booru engine type; imported as unknown.'**
  String get backupWarningUnknownBooruEngine;

  /// No description provided for @backupWarningDeferredSection.
  ///
  /// In en, this message translates to:
  /// **'Section \"{section}\" is deferred to a later stage and was skipped.'**
  String backupWarningDeferredSection(String section);

  /// No description provided for @backupWarningManifestMissingEntry.
  ///
  /// In en, this message translates to:
  /// **'A file referenced by manifest.json was missing from the archive.'**
  String get backupWarningManifestMissingEntry;

  /// No description provided for @backupWarningManifestExportFailure.
  ///
  /// In en, this message translates to:
  /// **'Boorusama reported an export failure in manifest.json.'**
  String get backupWarningManifestExportFailure;

  /// No description provided for @backupWarningPostIdFromSourceUrl.
  ///
  /// In en, this message translates to:
  /// **'Extracted post IDs from source URLs for {count} bookmark(s).'**
  String backupWarningPostIdFromSourceUrl(int count);

  /// No description provided for @backupWarningPostIdFallbackMd5.
  ///
  /// In en, this message translates to:
  /// **'Used MD5 fallback identity for {count} bookmark(s) missing a post ID.'**
  String backupWarningPostIdFallbackMd5(int count);

  /// No description provided for @backupWarningProfileStubAutoCreated.
  ///
  /// In en, this message translates to:
  /// **'Auto-created {count} placeholder profile(s) for unmatched bookmarks.'**
  String backupWarningProfileStubAutoCreated(int count);

  /// No description provided for @backupWarningUnsupportedSectionFile.
  ///
  /// In en, this message translates to:
  /// **'Skipped an unsupported file inside the backup.'**
  String get backupWarningUnsupportedSectionFile;

  /// No description provided for @backupWarningInvalidRecordFieldFallback.
  ///
  /// In en, this message translates to:
  /// **'Used fallback values for one or more invalid record fields.'**
  String get backupWarningInvalidRecordFieldFallback;

  /// No description provided for @backupSkipMissingPostIdentity.
  ///
  /// In en, this message translates to:
  /// **'Missing post identity'**
  String get backupSkipMissingPostIdentity;

  /// No description provided for @backupSkipMalformedRecord.
  ///
  /// In en, this message translates to:
  /// **'Malformed record'**
  String get backupSkipMalformedRecord;

  /// No description provided for @backupSkipDuplicateRecord.
  ///
  /// In en, this message translates to:
  /// **'Duplicate record'**
  String get backupSkipDuplicateRecord;

  /// No description provided for @backupSkipEmptyExpression.
  ///
  /// In en, this message translates to:
  /// **'Empty blacklist expression'**
  String get backupSkipEmptyExpression;

  /// No description provided for @backupSkipInvalidUrl.
  ///
  /// In en, this message translates to:
  /// **'Invalid server URL'**
  String get backupSkipInvalidUrl;

  /// No description provided for @backupSkipUnsupportedFileType.
  ///
  /// In en, this message translates to:
  /// **'Unsupported file type'**
  String get backupSkipUnsupportedFileType;

  /// No description provided for @backupSkipDeferredForFutureStage.
  ///
  /// In en, this message translates to:
  /// **'Deferred for a future stage'**
  String get backupSkipDeferredForFutureStage;

  /// No description provided for @errorGenericTitle.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong'**
  String get errorGenericTitle;

  /// No description provided for @errorUnknown.
  ///
  /// In en, this message translates to:
  /// **'An unexpected error occurred.'**
  String get errorUnknown;

  /// No description provided for @actionRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get actionRetry;

  /// No description provided for @actionBack.
  ///
  /// In en, this message translates to:
  /// **'Back'**
  String get actionBack;

  /// No description provided for @actionCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get actionCancel;

  /// No description provided for @feedTitle.
  ///
  /// In en, this message translates to:
  /// **'Feed'**
  String get feedTitle;

  /// No description provided for @profilesTitle.
  ///
  /// In en, this message translates to:
  /// **'Switch profile'**
  String get profilesTitle;

  /// No description provided for @noActiveProfile.
  ///
  /// In en, this message translates to:
  /// **'Import a profile to use this scope.'**
  String get noActiveProfile;

  /// No description provided for @feedEmpty.
  ///
  /// In en, this message translates to:
  /// **'No posts to show. Try another query or review your blacklist.'**
  String get feedEmpty;

  /// No description provided for @searchHint.
  ///
  /// In en, this message translates to:
  /// **'Search tags...'**
  String get searchHint;

  /// No description provided for @searchAction.
  ///
  /// In en, this message translates to:
  /// **'Search'**
  String get searchAction;

  /// No description provided for @layoutMasonry.
  ///
  /// In en, this message translates to:
  /// **'Masonry'**
  String get layoutMasonry;

  /// No description provided for @layoutGrid.
  ///
  /// In en, this message translates to:
  /// **'Grid'**
  String get layoutGrid;

  /// No description provided for @columnsLabel.
  ///
  /// In en, this message translates to:
  /// **'Columns'**
  String get columnsLabel;

  /// No description provided for @appearanceLabel.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get appearanceLabel;

  /// No description provided for @themeLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get themeLight;

  /// No description provided for @themeDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get themeDark;

  /// No description provided for @themeAmoled.
  ///
  /// In en, this message translates to:
  /// **'AMOLED'**
  String get themeAmoled;

  /// No description provided for @themeSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get themeSystem;

  /// No description provided for @sortLabel.
  ///
  /// In en, this message translates to:
  /// **'Sort'**
  String get sortLabel;

  /// No description provided for @sortNewest.
  ///
  /// In en, this message translates to:
  /// **'Newest'**
  String get sortNewest;

  /// No description provided for @sortOldest.
  ///
  /// In en, this message translates to:
  /// **'Oldest'**
  String get sortOldest;

  /// No description provided for @sortScore.
  ///
  /// In en, this message translates to:
  /// **'Score'**
  String get sortScore;

  /// No description provided for @sortFavorites.
  ///
  /// In en, this message translates to:
  /// **'Favorites'**
  String get sortFavorites;

  /// No description provided for @sortRandom.
  ///
  /// In en, this message translates to:
  /// **'Random'**
  String get sortRandom;

  /// No description provided for @feedRatingSection.
  ///
  /// In en, this message translates to:
  /// **'Rating'**
  String get feedRatingSection;

  /// No description provided for @feedVisibilitySection.
  ///
  /// In en, this message translates to:
  /// **'Visibility'**
  String get feedVisibilitySection;

  /// No description provided for @ratingAll.
  ///
  /// In en, this message translates to:
  /// **'All ratings'**
  String get ratingAll;

  /// No description provided for @ratingGeneral.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get ratingGeneral;

  /// No description provided for @ratingSensitive.
  ///
  /// In en, this message translates to:
  /// **'Sensitive'**
  String get ratingSensitive;

  /// No description provided for @ratingQuestionable.
  ///
  /// In en, this message translates to:
  /// **'Questionable'**
  String get ratingQuestionable;

  /// No description provided for @ratingExplicit.
  ///
  /// In en, this message translates to:
  /// **'Explicit'**
  String get ratingExplicit;

  /// No description provided for @ratingUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown'**
  String get ratingUnknown;

  /// No description provided for @categoryGeneral.
  ///
  /// In en, this message translates to:
  /// **'General'**
  String get categoryGeneral;

  /// No description provided for @categoryArtist.
  ///
  /// In en, this message translates to:
  /// **'Artist'**
  String get categoryArtist;

  /// No description provided for @categoryCharacter.
  ///
  /// In en, this message translates to:
  /// **'Character'**
  String get categoryCharacter;

  /// No description provided for @categoryCopyright.
  ///
  /// In en, this message translates to:
  /// **'Copyright'**
  String get categoryCopyright;

  /// No description provided for @categoryMeta.
  ///
  /// In en, this message translates to:
  /// **'Meta'**
  String get categoryMeta;

  /// No description provided for @categorySpecies.
  ///
  /// In en, this message translates to:
  /// **'Species'**
  String get categorySpecies;

  /// No description provided for @categoryLore.
  ///
  /// In en, this message translates to:
  /// **'Lore'**
  String get categoryLore;

  /// No description provided for @categoryStudio.
  ///
  /// In en, this message translates to:
  /// **'Studio'**
  String get categoryStudio;

  /// No description provided for @categoryUnknown.
  ///
  /// In en, this message translates to:
  /// **'Uncategorized'**
  String get categoryUnknown;

  /// No description provided for @blacklistTitle.
  ///
  /// In en, this message translates to:
  /// **'Blacklists'**
  String get blacklistTitle;

  /// No description provided for @scopeGlobal.
  ///
  /// In en, this message translates to:
  /// **'Global'**
  String get scopeGlobal;

  /// No description provided for @scopeServer.
  ///
  /// In en, this message translates to:
  /// **'Current server'**
  String get scopeServer;

  /// No description provided for @scopeProfile.
  ///
  /// In en, this message translates to:
  /// **'Current profile'**
  String get scopeProfile;

  /// No description provided for @scopeEnabled.
  ///
  /// In en, this message translates to:
  /// **'Scope enabled'**
  String get scopeEnabled;

  /// No description provided for @blacklistBypass.
  ///
  /// In en, this message translates to:
  /// **'Bypass blacklist for this session'**
  String get blacklistBypass;

  /// No description provided for @blacklistReveal.
  ///
  /// In en, this message translates to:
  /// **'Reveal hidden posts temporarily'**
  String get blacklistReveal;

  /// No description provided for @blacklistSearch.
  ///
  /// In en, this message translates to:
  /// **'Filter rules'**
  String get blacklistSearch;

  /// No description provided for @blacklistEmpty.
  ///
  /// In en, this message translates to:
  /// **'No matching rules'**
  String get blacklistEmpty;

  /// No description provided for @ruleAdd.
  ///
  /// In en, this message translates to:
  /// **'Add rule'**
  String get ruleAdd;

  /// No description provided for @ruleEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit rule'**
  String get ruleEdit;

  /// No description provided for @ruleDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete rule'**
  String get ruleDelete;

  /// No description provided for @ruleExpression.
  ///
  /// In en, this message translates to:
  /// **'Rule expression'**
  String get ruleExpression;

  /// No description provided for @ruleEnabled.
  ///
  /// In en, this message translates to:
  /// **'Rule enabled'**
  String get ruleEnabled;

  /// No description provided for @actionSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get actionSave;

  /// No description provided for @actionDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get actionDelete;

  /// No description provided for @actionCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get actionCopy;

  /// No description provided for @actionClose.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get actionClose;

  /// No description provided for @ruleInvalid.
  ///
  /// In en, this message translates to:
  /// **'Invalid or duplicate rule. Check the expression and try again.'**
  String get ruleInvalid;

  /// No description provided for @ruleDeleteBody.
  ///
  /// In en, this message translates to:
  /// **'Delete this rule from the selected scope?'**
  String get ruleDeleteBody;

  /// No description provided for @rulesTransfer.
  ///
  /// In en, this message translates to:
  /// **'Import / export rules'**
  String get rulesTransfer;

  /// No description provided for @rulesImport.
  ///
  /// In en, this message translates to:
  /// **'Import rules'**
  String get rulesImport;

  /// No description provided for @rulesExport.
  ///
  /// In en, this message translates to:
  /// **'Export rules'**
  String get rulesExport;

  /// No description provided for @rulesText.
  ///
  /// In en, this message translates to:
  /// **'Plain text'**
  String get rulesText;

  /// No description provided for @rulesJson.
  ///
  /// In en, this message translates to:
  /// **'JSON'**
  String get rulesJson;

  /// No description provided for @rulesData.
  ///
  /// In en, this message translates to:
  /// **'Rules data'**
  String get rulesData;

  /// No description provided for @rulesTransferHelp.
  ///
  /// In en, this message translates to:
  /// **'Text: one rule per line. JSON preserves enabled flags. Import adds rules to the selected scope.'**
  String get rulesTransferHelp;

  /// No description provided for @rulesTransferInvalid.
  ///
  /// In en, this message translates to:
  /// **'Some rules are invalid. Nothing was imported.'**
  String get rulesTransferInvalid;

  /// No description provided for @selectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get selectAll;

  /// No description provided for @selectionClear.
  ///
  /// In en, this message translates to:
  /// **'Clear selection'**
  String get selectionClear;

  /// No description provided for @bulkBookmark.
  ///
  /// In en, this message translates to:
  /// **'Bookmark selected'**
  String get bulkBookmark;

  /// No description provided for @bookmarkToggle.
  ///
  /// In en, this message translates to:
  /// **'Toggle bookmark'**
  String get bookmarkToggle;

  /// No description provided for @postInfo.
  ///
  /// In en, this message translates to:
  /// **'Post info & tags'**
  String get postInfo;

  /// No description provided for @tagExclude.
  ///
  /// In en, this message translates to:
  /// **'Exclude tag'**
  String get tagExclude;

  /// No description provided for @tagCopy.
  ///
  /// In en, this message translates to:
  /// **'Copy tag'**
  String get tagCopy;

  /// No description provided for @tagsCopyAll.
  ///
  /// In en, this message translates to:
  /// **'Copy all tags'**
  String get tagsCopyAll;

  /// No description provided for @tagBlacklist.
  ///
  /// In en, this message translates to:
  /// **'Add tag to blacklist'**
  String get tagBlacklist;

  /// No description provided for @mediaVideo.
  ///
  /// In en, this message translates to:
  /// **'Video'**
  String get mediaVideo;

  /// No description provided for @mediaGif.
  ///
  /// In en, this message translates to:
  /// **'GIF'**
  String get mediaGif;

  /// No description provided for @mediaAnimated.
  ///
  /// In en, this message translates to:
  /// **'Animated'**
  String get mediaAnimated;

  /// No description provided for @previewUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Preview unavailable'**
  String get previewUnavailable;

  /// No description provided for @errorNetwork.
  ///
  /// In en, this message translates to:
  /// **'Unable to load posts. Check your connection and retry.'**
  String get errorNetwork;

  /// No description provided for @errorAuth.
  ///
  /// In en, this message translates to:
  /// **'Authentication required. Check this profile’s credentials.'**
  String get errorAuth;

  /// No description provided for @errorRateLimit.
  ///
  /// In en, this message translates to:
  /// **'Server rate limit reached. Wait before retrying.'**
  String get errorRateLimit;

  /// No description provided for @errorStorage.
  ///
  /// In en, this message translates to:
  /// **'Unable to update local data. Please retry.'**
  String get errorStorage;

  /// No description provided for @errorBlacklistLoad.
  ///
  /// In en, this message translates to:
  /// **'Unable to load blacklist rules. Retry before viewing posts.'**
  String get errorBlacklistLoad;

  /// No description provided for @autocompleteError.
  ///
  /// In en, this message translates to:
  /// **'Tag suggestions are unavailable. You can still search.'**
  String get autocompleteError;

  /// No description provided for @feedContinue.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get feedContinue;

  /// No description provided for @engineDanbooru.
  ///
  /// In en, this message translates to:
  /// **'Danbooru'**
  String get engineDanbooru;

  /// No description provided for @engineGelbooru.
  ///
  /// In en, this message translates to:
  /// **'Gelbooru'**
  String get engineGelbooru;

  /// No description provided for @engineGelbooruV2.
  ///
  /// In en, this message translates to:
  /// **'Gelbooru V2'**
  String get engineGelbooruV2;

  /// No description provided for @engineMoebooru.
  ///
  /// In en, this message translates to:
  /// **'Moebooru'**
  String get engineMoebooru;

  /// No description provided for @engineE621.
  ///
  /// In en, this message translates to:
  /// **'e621'**
  String get engineE621;

  /// No description provided for @engineZerochan.
  ///
  /// In en, this message translates to:
  /// **'Zerochan'**
  String get engineZerochan;

  /// No description provided for @engineSankaku.
  ///
  /// In en, this message translates to:
  /// **'Sankaku'**
  String get engineSankaku;

  /// No description provided for @engineShimmie2.
  ///
  /// In en, this message translates to:
  /// **'Shimmie2'**
  String get engineShimmie2;

  /// No description provided for @engineUnknown.
  ///
  /// In en, this message translates to:
  /// **'Unknown engine'**
  String get engineUnknown;

  /// No description provided for @blacklistHiddenSummary.
  ///
  /// In en, this message translates to:
  /// **'Hidden: {count}'**
  String blacklistHiddenSummary(int count);

  /// No description provided for @selectionCount.
  ///
  /// In en, this message translates to:
  /// **'{count} selected'**
  String selectionCount(int count);

  /// No description provided for @ruleMatchCount.
  ///
  /// In en, this message translates to:
  /// **'{count} loaded posts match'**
  String ruleMatchCount(int count);

  /// No description provided for @tagPostCount.
  ///
  /// In en, this message translates to:
  /// **'{count} posts'**
  String tagPostCount(int count);

  /// No description provided for @columnsCount.
  ///
  /// In en, this message translates to:
  /// **'{count} columns'**
  String columnsCount(int count);

  /// No description provided for @tagLimitWarning.
  ///
  /// In en, this message translates to:
  /// **'{count} tags exceed this profile’s limit of {max}. The query is kept intact.'**
  String tagLimitWarning(int count, int max);

  /// No description provided for @postMetadata.
  ///
  /// In en, this message translates to:
  /// **'Post {id} · {width} × {height} · {rating}'**
  String postMetadata(String id, String width, String height, String rating);

  /// No description provided for @rulesImported.
  ///
  /// In en, this message translates to:
  /// **'Imported {count} rules; skipped {duplicates} duplicates.'**
  String rulesImported(int count, int duplicates);

  /// No description provided for @viewerSample.
  ///
  /// In en, this message translates to:
  /// **'Sample'**
  String get viewerSample;

  /// No description provided for @viewerLoadOriginal.
  ///
  /// In en, this message translates to:
  /// **'Load original'**
  String get viewerLoadOriginal;

  /// No description provided for @viewerDownloadOriginal.
  ///
  /// In en, this message translates to:
  /// **'Download original'**
  String get viewerDownloadOriginal;

  /// No description provided for @viewerOpenSource.
  ///
  /// In en, this message translates to:
  /// **'Open source page'**
  String get viewerOpenSource;

  /// No description provided for @viewerShare.
  ///
  /// In en, this message translates to:
  /// **'Share'**
  String get viewerShare;

  /// No description provided for @viewerCopyLink.
  ///
  /// In en, this message translates to:
  /// **'Copy link'**
  String get viewerCopyLink;

  /// No description provided for @viewerFullscreen.
  ///
  /// In en, this message translates to:
  /// **'Toggle fullscreen'**
  String get viewerFullscreen;

  /// No description provided for @viewerPlay.
  ///
  /// In en, this message translates to:
  /// **'Play'**
  String get viewerPlay;

  /// No description provided for @viewerPause.
  ///
  /// In en, this message translates to:
  /// **'Pause'**
  String get viewerPause;

  /// No description provided for @viewerMute.
  ///
  /// In en, this message translates to:
  /// **'Mute'**
  String get viewerMute;

  /// No description provided for @viewerUnmute.
  ///
  /// In en, this message translates to:
  /// **'Unmute'**
  String get viewerUnmute;

  /// No description provided for @viewerSeek.
  ///
  /// In en, this message translates to:
  /// **'Video position'**
  String get viewerSeek;

  /// No description provided for @viewerParentPost.
  ///
  /// In en, this message translates to:
  /// **'Parent post'**
  String get viewerParentPost;

  /// No description provided for @viewerChildPosts.
  ///
  /// In en, this message translates to:
  /// **'Child posts'**
  String get viewerChildPosts;

  /// No description provided for @viewerMediaError.
  ///
  /// In en, this message translates to:
  /// **'Unable to load media.'**
  String get viewerMediaError;

  /// No description provided for @viewerActionError.
  ///
  /// In en, this message translates to:
  /// **'Unable to complete this action.'**
  String get viewerActionError;

  /// No description provided for @viewerFileSize.
  ///
  /// In en, this message translates to:
  /// **'File size'**
  String get viewerFileSize;

  /// No description provided for @bookmarksTitle.
  ///
  /// In en, this message translates to:
  /// **'Bookmarks'**
  String get bookmarksTitle;

  /// No description provided for @bookmarksAll.
  ///
  /// In en, this message translates to:
  /// **'All'**
  String get bookmarksAll;

  /// No description provided for @bookmarksAddFolder.
  ///
  /// In en, this message translates to:
  /// **'Create folder'**
  String get bookmarksAddFolder;

  /// No description provided for @bookmarksRenameFolder.
  ///
  /// In en, this message translates to:
  /// **'Rename folder'**
  String get bookmarksRenameFolder;

  /// No description provided for @bookmarksDeleteFolder.
  ///
  /// In en, this message translates to:
  /// **'Delete folder'**
  String get bookmarksDeleteFolder;

  /// No description provided for @bookmarksCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get bookmarksCancel;

  /// No description provided for @bookmarksSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get bookmarksSave;

  /// No description provided for @bookmarksSearch.
  ///
  /// In en, this message translates to:
  /// **'Search tags'**
  String get bookmarksSearch;

  /// No description provided for @bookmarksFilters.
  ///
  /// In en, this message translates to:
  /// **'Filters'**
  String get bookmarksFilters;

  /// No description provided for @bookmarksProfile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get bookmarksProfile;

  /// No description provided for @bookmarksServer.
  ///
  /// In en, this message translates to:
  /// **'Server'**
  String get bookmarksServer;

  /// No description provided for @bookmarksSort.
  ///
  /// In en, this message translates to:
  /// **'Sort'**
  String get bookmarksSort;

  /// No description provided for @bookmarksApplyBlacklist.
  ///
  /// In en, this message translates to:
  /// **'Apply blacklists'**
  String get bookmarksApplyBlacklist;

  /// No description provided for @bookmarksNewest.
  ///
  /// In en, this message translates to:
  /// **'Newest added'**
  String get bookmarksNewest;

  /// No description provided for @bookmarksOldest.
  ///
  /// In en, this message translates to:
  /// **'Oldest added'**
  String get bookmarksOldest;

  /// No description provided for @bookmarksPostIdDescending.
  ///
  /// In en, this message translates to:
  /// **'Post ID descending'**
  String get bookmarksPostIdDescending;

  /// No description provided for @bookmarksPostIdAscending.
  ///
  /// In en, this message translates to:
  /// **'Post ID ascending'**
  String get bookmarksPostIdAscending;

  /// No description provided for @bookmarksMove.
  ///
  /// In en, this message translates to:
  /// **'Move to folder'**
  String get bookmarksMove;

  /// No description provided for @bookmarksDownload.
  ///
  /// In en, this message translates to:
  /// **'Download selected'**
  String get bookmarksDownload;

  /// No description provided for @bookmarksDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete'**
  String get bookmarksDelete;

  /// No description provided for @bookmarksClear.
  ///
  /// In en, this message translates to:
  /// **'Clear selection'**
  String get bookmarksClear;

  /// No description provided for @bookmarksSelectAll.
  ///
  /// In en, this message translates to:
  /// **'Select all'**
  String get bookmarksSelectAll;

  /// No description provided for @bookmarksRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get bookmarksRetry;

  /// No description provided for @bookmarksAuthRequired.
  ///
  /// In en, this message translates to:
  /// **'Authentication required'**
  String get bookmarksAuthRequired;

  /// No description provided for @bookmarksRateLimited.
  ///
  /// In en, this message translates to:
  /// **'Rate limit reached. Retry later.'**
  String get bookmarksRateLimited;

  /// No description provided for @bookmarksUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Post unavailable'**
  String get bookmarksUnavailable;

  /// No description provided for @bookmarksNetworkError.
  ///
  /// In en, this message translates to:
  /// **'Unable to load media'**
  String get bookmarksNetworkError;

  /// No description provided for @bookmarksEmpty.
  ///
  /// In en, this message translates to:
  /// **'No bookmarks'**
  String get bookmarksEmpty;

  /// No description provided for @bookmarksLoadMore.
  ///
  /// In en, this message translates to:
  /// **'Load more'**
  String get bookmarksLoadMore;

  /// No description provided for @bookmarksConfirmDelete.
  ///
  /// In en, this message translates to:
  /// **'Delete the selected items? Deleting a folder keeps its bookmarks.'**
  String get bookmarksConfirmDelete;

  /// No description provided for @downloadsTitle.
  ///
  /// In en, this message translates to:
  /// **'Downloads'**
  String get downloadsTitle;

  /// No description provided for @downloadsActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get downloadsActive;

  /// No description provided for @downloadsQueued.
  ///
  /// In en, this message translates to:
  /// **'Queued'**
  String get downloadsQueued;

  /// No description provided for @downloadsCompleted.
  ///
  /// In en, this message translates to:
  /// **'Completed'**
  String get downloadsCompleted;

  /// No description provided for @downloadsFailed.
  ///
  /// In en, this message translates to:
  /// **'Failed'**
  String get downloadsFailed;

  /// No description provided for @downloadsCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get downloadsCancel;

  /// No description provided for @downloadsRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get downloadsRetry;

  /// No description provided for @downloadsClearCompleted.
  ///
  /// In en, this message translates to:
  /// **'Clear completed'**
  String get downloadsClearCompleted;

  /// No description provided for @downloadsSettings.
  ///
  /// In en, this message translates to:
  /// **'Download settings'**
  String get downloadsSettings;

  /// No description provided for @downloadsSubfolder.
  ///
  /// In en, this message translates to:
  /// **'Destination subfolder'**
  String get downloadsSubfolder;

  /// No description provided for @downloadsPerProfile.
  ///
  /// In en, this message translates to:
  /// **'Separate folder per profile'**
  String get downloadsPerProfile;

  /// No description provided for @downloadsFilenameTemplate.
  ///
  /// In en, this message translates to:
  /// **'Filename template'**
  String get downloadsFilenameTemplate;

  /// No description provided for @downloadsSkipExisting.
  ///
  /// In en, this message translates to:
  /// **'Skip existing files'**
  String get downloadsSkipExisting;

  /// No description provided for @downloadsWifiOnly.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi only'**
  String get downloadsWifiOnly;

  /// No description provided for @downloadsSidecar.
  ///
  /// In en, this message translates to:
  /// **'Metadata sidecar'**
  String get downloadsSidecar;

  /// No description provided for @downloadsSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get downloadsSave;

  /// No description provided for @downloadsCancelSettings.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get downloadsCancelSettings;

  /// No description provided for @downloadsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No downloads'**
  String get downloadsEmpty;

  /// No description provided for @downloadsProfile.
  ///
  /// In en, this message translates to:
  /// **'Profile'**
  String get downloadsProfile;

  /// No description provided for @downloadsPaused.
  ///
  /// In en, this message translates to:
  /// **'Paused'**
  String get downloadsPaused;

  /// No description provided for @downloadsSkippedExists.
  ///
  /// In en, this message translates to:
  /// **'Already exists'**
  String get downloadsSkippedExists;

  /// No description provided for @downloadsCancelled.
  ///
  /// In en, this message translates to:
  /// **'Cancelled'**
  String get downloadsCancelled;

  /// No description provided for @downloadsNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get downloadsNone;

  /// No description provided for @downloadsJson.
  ///
  /// In en, this message translates to:
  /// **'JSON'**
  String get downloadsJson;

  /// No description provided for @downloadsTxt.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get downloadsTxt;

  /// No description provided for @downloadsWifiRequired.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi required. Connect and retry.'**
  String get downloadsWifiRequired;

  /// No description provided for @downloadsInsufficientSpace.
  ///
  /// In en, this message translates to:
  /// **'Not enough storage space'**
  String get downloadsInsufficientSpace;

  /// No description provided for @downloadsNetworkError.
  ///
  /// In en, this message translates to:
  /// **'Download failed. Check your connection.'**
  String get downloadsNetworkError;

  /// No description provided for @downloadsStorageError.
  ///
  /// In en, this message translates to:
  /// **'Unable to save file'**
  String get downloadsStorageError;

  /// No description provided for @downloadsMissingUrl.
  ///
  /// In en, this message translates to:
  /// **'Original media URL unavailable'**
  String get downloadsMissingUrl;

  /// No description provided for @bulkDownload.
  ///
  /// In en, this message translates to:
  /// **'Download selected'**
  String get bulkDownload;

  /// No description provided for @addSiteProfile.
  ///
  /// In en, this message translates to:
  /// **'Add Site / Profile'**
  String get addSiteProfile;

  /// No description provided for @manageSitesProfiles.
  ///
  /// In en, this message translates to:
  /// **'Add / Manage Profiles'**
  String get manageSitesProfiles;

  /// No description provided for @filterDisplay.
  ///
  /// In en, this message translates to:
  /// **'Filter & Display'**
  String get filterDisplay;

  /// No description provided for @hideBookmarked.
  ///
  /// In en, this message translates to:
  /// **'Hide bookmarked'**
  String get hideBookmarked;

  /// No description provided for @hideViewed.
  ///
  /// In en, this message translates to:
  /// **'Hide viewed'**
  String get hideViewed;

  /// No description provided for @profilesAdd.
  ///
  /// In en, this message translates to:
  /// **'Add profile'**
  String get profilesAdd;

  /// No description provided for @profilesEdit.
  ///
  /// In en, this message translates to:
  /// **'Edit profile'**
  String get profilesEdit;

  /// No description provided for @profilesName.
  ///
  /// In en, this message translates to:
  /// **'Profile name'**
  String get profilesName;

  /// No description provided for @profilesSite.
  ///
  /// In en, this message translates to:
  /// **'Site'**
  String get profilesSite;

  /// No description provided for @profilesCustomSite.
  ///
  /// In en, this message translates to:
  /// **'Custom site'**
  String get profilesCustomSite;

  /// No description provided for @profilesUrl.
  ///
  /// In en, this message translates to:
  /// **'HTTPS site URL'**
  String get profilesUrl;

  /// No description provided for @profilesEngine.
  ///
  /// In en, this message translates to:
  /// **'Booru engine'**
  String get profilesEngine;

  /// No description provided for @profilesAuth.
  ///
  /// In en, this message translates to:
  /// **'Authentication'**
  String get profilesAuth;

  /// No description provided for @profilesLogin.
  ///
  /// In en, this message translates to:
  /// **'Login'**
  String get profilesLogin;

  /// No description provided for @profilesSecret.
  ///
  /// In en, this message translates to:
  /// **'Credential'**
  String get profilesSecret;

  /// No description provided for @profilesShow.
  ///
  /// In en, this message translates to:
  /// **'Show credential'**
  String get profilesShow;

  /// No description provided for @profilesHide.
  ///
  /// In en, this message translates to:
  /// **'Hide credential'**
  String get profilesHide;

  /// No description provided for @profilesTags.
  ///
  /// In en, this message translates to:
  /// **'Always include tags'**
  String get profilesTags;

  /// No description provided for @profilesDuplicate.
  ///
  /// In en, this message translates to:
  /// **'Duplicate profile'**
  String get profilesDuplicate;

  /// No description provided for @profilesTest.
  ///
  /// In en, this message translates to:
  /// **'Test connection'**
  String get profilesTest;

  /// No description provided for @profilesSuccess.
  ///
  /// In en, this message translates to:
  /// **'Connection successful'**
  String get profilesSuccess;

  /// No description provided for @profilesFailure.
  ///
  /// In en, this message translates to:
  /// **'Connection failed. Check site and credentials.'**
  String get profilesFailure;

  /// No description provided for @profilesError.
  ///
  /// In en, this message translates to:
  /// **'Unable to save profile. Check the name, HTTPS URL and credentials.'**
  String get profilesError;

  /// No description provided for @authAnonymous.
  ///
  /// In en, this message translates to:
  /// **'Anonymous'**
  String get authAnonymous;

  /// No description provided for @authApiKey.
  ///
  /// In en, this message translates to:
  /// **'API key'**
  String get authApiKey;

  /// No description provided for @authPassHash.
  ///
  /// In en, this message translates to:
  /// **'Password hash'**
  String get authPassHash;

  /// No description provided for @authBasic.
  ///
  /// In en, this message translates to:
  /// **'Login and password'**
  String get authBasic;

  /// No description provided for @authOauth.
  ///
  /// In en, this message translates to:
  /// **'OAuth token'**
  String get authOauth;

  /// No description provided for @authCookie.
  ///
  /// In en, this message translates to:
  /// **'Session cookie'**
  String get authCookie;

  /// No description provided for @settingsTitle.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// No description provided for @settingsAppearance.
  ///
  /// In en, this message translates to:
  /// **'Appearance'**
  String get settingsAppearance;

  /// No description provided for @settingsTheme.
  ///
  /// In en, this message translates to:
  /// **'Theme'**
  String get settingsTheme;

  /// No description provided for @settingsSystem.
  ///
  /// In en, this message translates to:
  /// **'System'**
  String get settingsSystem;

  /// No description provided for @settingsLight.
  ///
  /// In en, this message translates to:
  /// **'Light'**
  String get settingsLight;

  /// No description provided for @settingsDark.
  ///
  /// In en, this message translates to:
  /// **'Dark'**
  String get settingsDark;

  /// No description provided for @settingsAmoled.
  ///
  /// In en, this message translates to:
  /// **'AMOLED'**
  String get settingsAmoled;

  /// No description provided for @settingsPalette.
  ///
  /// In en, this message translates to:
  /// **'Color palette'**
  String get settingsPalette;

  /// No description provided for @settingsFoxOrange.
  ///
  /// In en, this message translates to:
  /// **'Fox orange'**
  String get settingsFoxOrange;

  /// No description provided for @settingsSunsetCoral.
  ///
  /// In en, this message translates to:
  /// **'Sunset coral'**
  String get settingsSunsetCoral;

  /// No description provided for @settingsAmberGold.
  ///
  /// In en, this message translates to:
  /// **'Amber gold'**
  String get settingsAmberGold;

  /// No description provided for @settingsCrimsonFox.
  ///
  /// In en, this message translates to:
  /// **'Crimson fox'**
  String get settingsCrimsonFox;

  /// No description provided for @settingsLanguage.
  ///
  /// In en, this message translates to:
  /// **'Language'**
  String get settingsLanguage;

  /// No description provided for @settingsRussian.
  ///
  /// In en, this message translates to:
  /// **'Russian'**
  String get settingsRussian;

  /// No description provided for @settingsEnglish.
  ///
  /// In en, this message translates to:
  /// **'English'**
  String get settingsEnglish;

  /// No description provided for @settingsReduceAnimations.
  ///
  /// In en, this message translates to:
  /// **'Reduce animations'**
  String get settingsReduceAnimations;

  /// No description provided for @settingsFeed.
  ///
  /// In en, this message translates to:
  /// **'Feed'**
  String get settingsFeed;

  /// No description provided for @settingsLayout.
  ///
  /// In en, this message translates to:
  /// **'Layout'**
  String get settingsLayout;

  /// No description provided for @settingsMasonry.
  ///
  /// In en, this message translates to:
  /// **'Masonry'**
  String get settingsMasonry;

  /// No description provided for @settingsGrid.
  ///
  /// In en, this message translates to:
  /// **'Grid'**
  String get settingsGrid;

  /// No description provided for @settingsColumns.
  ///
  /// In en, this message translates to:
  /// **'Columns'**
  String get settingsColumns;

  /// No description provided for @settingsHideBookmarked.
  ///
  /// In en, this message translates to:
  /// **'Hide bookmarked'**
  String get settingsHideBookmarked;

  /// No description provided for @settingsHideViewed.
  ///
  /// In en, this message translates to:
  /// **'Hide viewed'**
  String get settingsHideViewed;

  /// No description provided for @settingsShowMediaBadges.
  ///
  /// In en, this message translates to:
  /// **'Show media badges'**
  String get settingsShowMediaBadges;

  /// No description provided for @settingsViewer.
  ///
  /// In en, this message translates to:
  /// **'Viewer'**
  String get settingsViewer;

  /// No description provided for @settingsDefaultQuality.
  ///
  /// In en, this message translates to:
  /// **'Default quality'**
  String get settingsDefaultQuality;

  /// No description provided for @settingsSample.
  ///
  /// In en, this message translates to:
  /// **'Sample'**
  String get settingsSample;

  /// No description provided for @settingsOriginal.
  ///
  /// In en, this message translates to:
  /// **'Original'**
  String get settingsOriginal;

  /// No description provided for @settingsSwipeDirection.
  ///
  /// In en, this message translates to:
  /// **'Swipe direction'**
  String get settingsSwipeDirection;

  /// No description provided for @settingsHorizontal.
  ///
  /// In en, this message translates to:
  /// **'Horizontal'**
  String get settingsHorizontal;

  /// No description provided for @settingsVertical.
  ///
  /// In en, this message translates to:
  /// **'Vertical'**
  String get settingsVertical;

  /// No description provided for @settingsAutoplayVideo.
  ///
  /// In en, this message translates to:
  /// **'Autoplay video'**
  String get settingsAutoplayVideo;

  /// No description provided for @settingsMuteVideoByDefault.
  ///
  /// In en, this message translates to:
  /// **'Mute video by default'**
  String get settingsMuteVideoByDefault;

  /// No description provided for @settingsShowOverlayInitially.
  ///
  /// In en, this message translates to:
  /// **'Show controls initially'**
  String get settingsShowOverlayInitially;

  /// No description provided for @settingsDownloads.
  ///
  /// In en, this message translates to:
  /// **'Downloads'**
  String get settingsDownloads;

  /// No description provided for @settingsSubfolder.
  ///
  /// In en, this message translates to:
  /// **'Download subfolder'**
  String get settingsSubfolder;

  /// No description provided for @settingsSeparateFolderPerProfile.
  ///
  /// In en, this message translates to:
  /// **'Separate folder per profile'**
  String get settingsSeparateFolderPerProfile;

  /// No description provided for @settingsFilenameTemplate.
  ///
  /// In en, this message translates to:
  /// **'Filename template'**
  String get settingsFilenameTemplate;

  /// No description provided for @settingsSkipExisting.
  ///
  /// In en, this message translates to:
  /// **'Skip existing files'**
  String get settingsSkipExisting;

  /// No description provided for @settingsWifiOnly.
  ///
  /// In en, this message translates to:
  /// **'Wi-Fi only'**
  String get settingsWifiOnly;

  /// No description provided for @settingsSidecarMetadata.
  ///
  /// In en, this message translates to:
  /// **'Metadata sidecar'**
  String get settingsSidecarMetadata;

  /// No description provided for @settingsNone.
  ///
  /// In en, this message translates to:
  /// **'None'**
  String get settingsNone;

  /// No description provided for @settingsJson.
  ///
  /// In en, this message translates to:
  /// **'JSON'**
  String get settingsJson;

  /// No description provided for @settingsTxt.
  ///
  /// In en, this message translates to:
  /// **'Text'**
  String get settingsTxt;

  /// No description provided for @settingsDataAndStorage.
  ///
  /// In en, this message translates to:
  /// **'Data & storage'**
  String get settingsDataAndStorage;

  /// No description provided for @settingsDiskCacheSize.
  ///
  /// In en, this message translates to:
  /// **'Image cache on disk'**
  String get settingsDiskCacheSize;

  /// No description provided for @settingsDiskCacheLimit.
  ///
  /// In en, this message translates to:
  /// **'Disk cache limit'**
  String get settingsDiskCacheLimit;

  /// No description provided for @settingsClearImageCache.
  ///
  /// In en, this message translates to:
  /// **'Clear image cache'**
  String get settingsClearImageCache;

  /// No description provided for @settingsRamCacheLimit.
  ///
  /// In en, this message translates to:
  /// **'RAM cache limit'**
  String get settingsRamCacheLimit;

  /// No description provided for @settingsQuickLinks.
  ///
  /// In en, this message translates to:
  /// **'Quick links'**
  String get settingsQuickLinks;

  /// No description provided for @settingsManageSitesAndProfiles.
  ///
  /// In en, this message translates to:
  /// **'Sites & profiles'**
  String get settingsManageSitesAndProfiles;

  /// No description provided for @settingsBlacklists.
  ///
  /// In en, this message translates to:
  /// **'Blacklists'**
  String get settingsBlacklists;

  /// No description provided for @settingsBackupImport.
  ///
  /// In en, this message translates to:
  /// **'Import Boorusama Backup'**
  String get settingsBackupImport;

  /// No description provided for @settingsAbout.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get settingsAbout;

  /// No description provided for @settingsApplicationName.
  ///
  /// In en, this message translates to:
  /// **'Kitsu'**
  String get settingsApplicationName;

  /// No description provided for @settingsSave.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get settingsSave;

  /// No description provided for @settingsCancel.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get settingsCancel;

  /// No description provided for @settingsRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get settingsRetry;

  /// No description provided for @settingsLoadError.
  ///
  /// In en, this message translates to:
  /// **'Unable to load settings.'**
  String get settingsLoadError;

  /// No description provided for @settingsSaveError.
  ///
  /// In en, this message translates to:
  /// **'Unable to save settings.'**
  String get settingsSaveError;

  /// No description provided for @settingsCacheError.
  ///
  /// In en, this message translates to:
  /// **'Unable to access image cache.'**
  String get settingsCacheError;

  /// No description provided for @settingsCacheCleared.
  ///
  /// In en, this message translates to:
  /// **'Image cache cleared.'**
  String get settingsCacheCleared;

  /// No description provided for @settingsBytes.
  ///
  /// In en, this message translates to:
  /// **'{bytes} B'**
  String settingsBytes(int bytes);

  /// No description provided for @settingsKilobytes.
  ///
  /// In en, this message translates to:
  /// **'{value} KB'**
  String settingsKilobytes(String value);

  /// No description provided for @settingsMegabytes.
  ///
  /// In en, this message translates to:
  /// **'{value} MB'**
  String settingsMegabytes(String value);

  /// No description provided for @settingsGigabytes.
  ///
  /// In en, this message translates to:
  /// **'{value} GB'**
  String settingsGigabytes(String value);

  /// No description provided for @settingsMaterialYouTitle.
  ///
  /// In en, this message translates to:
  /// **'Material You'**
  String get settingsMaterialYouTitle;

  /// No description provided for @settingsMaterialYouSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Use Android wallpaper colors'**
  String get settingsMaterialYouSubtitle;

  /// No description provided for @settingsMaterialYouUnavailable.
  ///
  /// In en, this message translates to:
  /// **'Using Kitsu palette (Android 12+ required)'**
  String get settingsMaterialYouUnavailable;

  /// No description provided for @settingsMaterialYouActiveHint.
  ///
  /// In en, this message translates to:
  /// **'Wallpaper dynamic colors are active'**
  String get settingsMaterialYouActiveHint;

  /// No description provided for @profileSiteAndAuth.
  ///
  /// In en, this message translates to:
  /// **'Site & Auth'**
  String get profileSiteAndAuth;

  /// No description provided for @profileSearchAndContent.
  ///
  /// In en, this message translates to:
  /// **'Search & Filters'**
  String get profileSearchAndContent;

  /// No description provided for @profileDisplay.
  ///
  /// In en, this message translates to:
  /// **'Display'**
  String get profileDisplay;

  /// No description provided for @profileSiteUrl.
  ///
  /// In en, this message translates to:
  /// **'Site URL'**
  String get profileSiteUrl;

  /// No description provided for @profileApiUrlOptional.
  ///
  /// In en, this message translates to:
  /// **'API URL (optional)'**
  String get profileApiUrlOptional;

  /// No description provided for @profileClearSavedCredentials.
  ///
  /// In en, this message translates to:
  /// **'Clear saved credentials'**
  String get profileClearSavedCredentials;

  /// No description provided for @profileKeepSecretHint.
  ///
  /// In en, this message translates to:
  /// **'Saved — leave blank to keep'**
  String get profileKeepSecretHint;

  /// No description provided for @profilePassword.
  ///
  /// In en, this message translates to:
  /// **'Password'**
  String get profilePassword;

  /// No description provided for @profileSankakuTokenHint.
  ///
  /// In en, this message translates to:
  /// **'Sankaku exchanges login/password for an OAuth token stored securely.'**
  String get profileSankakuTokenHint;

  /// No description provided for @profileTesting.
  ///
  /// In en, this message translates to:
  /// **'Testing...'**
  String get profileTesting;

  /// No description provided for @profileTestsSavedProfile.
  ///
  /// In en, this message translates to:
  /// **'Tests saved profile connection'**
  String get profileTestsSavedProfile;

  /// No description provided for @profileAddTags.
  ///
  /// In en, this message translates to:
  /// **'Add raw tags'**
  String get profileAddTags;

  /// No description provided for @profileFeedLayout.
  ///
  /// In en, this message translates to:
  /// **'Feed layout'**
  String get profileFeedLayout;

  /// No description provided for @profileColumns.
  ///
  /// In en, this message translates to:
  /// **'Grid columns'**
  String get profileColumns;

  /// No description provided for @profileUseGlobal.
  ///
  /// In en, this message translates to:
  /// **'Same as global settings ({value})'**
  String profileUseGlobal(Object value);

  /// No description provided for @profileUseSite.
  ///
  /// In en, this message translates to:
  /// **'Same as site ({value})'**
  String profileUseSite(Object value);

  /// No description provided for @profileImportBoorusama.
  ///
  /// In en, this message translates to:
  /// **'Import Boorusama backup'**
  String get profileImportBoorusama;

  /// No description provided for @profileActive.
  ///
  /// In en, this message translates to:
  /// **'Active'**
  String get profileActive;

  /// No description provided for @profileUsername.
  ///
  /// In en, this message translates to:
  /// **'Username'**
  String get profileUsername;

  /// No description provided for @profileUserId.
  ///
  /// In en, this message translates to:
  /// **'User ID'**
  String get profileUserId;

  /// No description provided for @profileAutoDetectEngine.
  ///
  /// In en, this message translates to:
  /// **'Auto-detect engine'**
  String get profileAutoDetectEngine;

  /// No description provided for @profileAutoDetectFound.
  ///
  /// In en, this message translates to:
  /// **'Detected {engine}'**
  String profileAutoDetectFound(String engine);

  /// No description provided for @profileAutoDetectNotFound.
  ///
  /// In en, this message translates to:
  /// **'No supported engine detected'**
  String get profileAutoDetectNotFound;

  /// No description provided for @profileAutoDetectFailed.
  ///
  /// In en, this message translates to:
  /// **'Engine detection failed'**
  String get profileAutoDetectFailed;

  /// No description provided for @bookmarksSitesAndFolders.
  ///
  /// In en, this message translates to:
  /// **'Sites & folders'**
  String get bookmarksSitesAndFolders;

  /// No description provided for @bookmarksAllSites.
  ///
  /// In en, this message translates to:
  /// **'All sites'**
  String get bookmarksAllSites;

  /// No description provided for @bookmarksFolders.
  ///
  /// In en, this message translates to:
  /// **'Folders'**
  String get bookmarksFolders;

  /// No description provided for @blacklistGlobalSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Applies to all sites and profiles'**
  String get blacklistGlobalSubtitle;

  /// No description provided for @blacklistServerSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Applies to site: {server}'**
  String blacklistServerSubtitle(String server);

  /// No description provided for @blacklistProfileSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Applies to profile: {profile}'**
  String blacklistProfileSubtitle(String profile);

  /// No description provided for @tagSearch.
  ///
  /// In en, this message translates to:
  /// **'Search tag'**
  String get tagSearch;

  /// No description provided for @searchRecentTags.
  ///
  /// In en, this message translates to:
  /// **'Recent tags'**
  String get searchRecentTags;

  /// No description provided for @searchClearRecent.
  ///
  /// In en, this message translates to:
  /// **'Clear'**
  String get searchClearRecent;

  /// No description provided for @downloadsBackgroundTitle.
  ///
  /// In en, this message translates to:
  /// **'Downloading files'**
  String get downloadsBackgroundTitle;

  /// No description provided for @downloadsBackgroundBody.
  ///
  /// In en, this message translates to:
  /// **'Remaining: {count}'**
  String downloadsBackgroundBody(int count);

  /// No description provided for @accountBlacklistTitle.
  ///
  /// In en, this message translates to:
  /// **'Site account blacklist'**
  String get accountBlacklistTitle;

  /// No description provided for @accountBlacklistSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Rules from your {site} account (separate from Kitsu)'**
  String accountBlacklistSubtitle(String site);

  /// No description provided for @accountBlacklistCount.
  ///
  /// In en, this message translates to:
  /// **'{count} rules from account'**
  String accountBlacklistCount(int count);

  /// No description provided for @accountBlacklistEmpty.
  ///
  /// In en, this message translates to:
  /// **'No blacklist rules on this account'**
  String get accountBlacklistEmpty;

  /// No description provided for @accountBlacklistSyncError.
  ///
  /// In en, this message translates to:
  /// **'Could not sync account blacklist'**
  String get accountBlacklistSyncError;

  /// No description provided for @accountBlacklistSync.
  ///
  /// In en, this message translates to:
  /// **'Sync'**
  String get accountBlacklistSync;

  /// No description provided for @settingsGestures.
  ///
  /// In en, this message translates to:
  /// **'Gestures'**
  String get settingsGestures;

  /// No description provided for @settingsFeedLongPress.
  ///
  /// In en, this message translates to:
  /// **'Feed card long press'**
  String get settingsFeedLongPress;

  /// No description provided for @settingsGestureMenu.
  ///
  /// In en, this message translates to:
  /// **'Action menu'**
  String get settingsGestureMenu;

  /// No description provided for @quickSelect.
  ///
  /// In en, this message translates to:
  /// **'Select'**
  String get quickSelect;

  /// No description provided for @quickDownload.
  ///
  /// In en, this message translates to:
  /// **'Download'**
  String get quickDownload;

  /// No description provided for @quickBookmark.
  ///
  /// In en, this message translates to:
  /// **'Bookmark'**
  String get quickBookmark;

  /// No description provided for @quickRemoveBookmark.
  ///
  /// In en, this message translates to:
  /// **'Remove from bookmarks'**
  String get quickRemoveBookmark;

  /// No description provided for @viewerOriginalLink.
  ///
  /// In en, this message translates to:
  /// **'Original link'**
  String get viewerOriginalLink;

  /// No description provided for @originalFileLink.
  ///
  /// In en, this message translates to:
  /// **'Original file link'**
  String get originalFileLink;

  /// No description provided for @quickPostPage.
  ///
  /// In en, this message translates to:
  /// **'Post page'**
  String get quickPostPage;

  /// No description provided for @linkCopied.
  ///
  /// In en, this message translates to:
  /// **'Link copied'**
  String get linkCopied;

  /// No description provided for @copyLinks.
  ///
  /// In en, this message translates to:
  /// **'Copy links'**
  String get copyLinks;

  /// No description provided for @linksCopied.
  ///
  /// In en, this message translates to:
  /// **'Copied {count} links'**
  String linksCopied(int count);

  /// No description provided for @addedToDownloads.
  ///
  /// In en, this message translates to:
  /// **'Added to downloads: {count}'**
  String addedToDownloads(int count);

  /// No description provided for @openDownloads.
  ///
  /// In en, this message translates to:
  /// **'Open'**
  String get openDownloads;

  /// No description provided for @settingsGestureSelect.
  ///
  /// In en, this message translates to:
  /// **'Multi-select'**
  String get settingsGestureSelect;

  /// No description provided for @settingsGestureBookmark.
  ///
  /// In en, this message translates to:
  /// **'Toggle bookmark'**
  String get settingsGestureBookmark;

  /// No description provided for @settingsGestureDownload.
  ///
  /// In en, this message translates to:
  /// **'Download original'**
  String get settingsGestureDownload;

  /// No description provided for @settingsGestureInfo.
  ///
  /// In en, this message translates to:
  /// **'Post info & tags'**
  String get settingsGestureInfo;

  /// No description provided for @settingsGestureNone.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get settingsGestureNone;

  /// No description provided for @settingsBookmarkButton.
  ///
  /// In en, this message translates to:
  /// **'Bookmark button on cards'**
  String get settingsBookmarkButton;

  /// No description provided for @settingsBookmarkButtonAlways.
  ///
  /// In en, this message translates to:
  /// **'Always'**
  String get settingsBookmarkButtonAlways;

  /// No description provided for @settingsBookmarkButtonSavedOnly.
  ///
  /// In en, this message translates to:
  /// **'Saved only'**
  String get settingsBookmarkButtonSavedOnly;

  /// No description provided for @settingsBookmarkButtonHidden.
  ///
  /// In en, this message translates to:
  /// **'Hidden'**
  String get settingsBookmarkButtonHidden;

  /// No description provided for @settingsViewerLongPress.
  ///
  /// In en, this message translates to:
  /// **'Viewer long press'**
  String get settingsViewerLongPress;

  /// No description provided for @feedSelectPosts.
  ///
  /// In en, this message translates to:
  /// **'Select posts'**
  String get feedSelectPosts;

  /// No description provided for @bookmarkAddedToast.
  ///
  /// In en, this message translates to:
  /// **'Added to bookmarks'**
  String get bookmarkAddedToast;

  /// No description provided for @bookmarkRemovedToast.
  ///
  /// In en, this message translates to:
  /// **'Removed from bookmarks'**
  String get bookmarkRemovedToast;

  /// No description provided for @settingsBackupAndImport.
  ///
  /// In en, this message translates to:
  /// **'Backup & Import'**
  String get settingsBackupAndImport;

  /// No description provided for @settingsBackupAndImportSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Kitsu (.kitsu.zip) & Boorusama (.zip, .json)'**
  String get settingsBackupAndImportSubtitle;

  /// No description provided for @backupSelectAnyFile.
  ///
  /// In en, this message translates to:
  /// **'Select backup (.zip / .json)'**
  String get backupSelectAnyFile;

  /// No description provided for @backupSupportsBothHint.
  ///
  /// In en, this message translates to:
  /// **'Supports Kitsu backups (.kitsu.zip) and Boorusama backups (.zip, .json).'**
  String get backupSupportsBothHint;

  /// No description provided for @viewerLoadingVideo.
  ///
  /// In en, this message translates to:
  /// **'Loading video...'**
  String get viewerLoadingVideo;

  /// No description provided for @searchFavoriteTags.
  ///
  /// In en, this message translates to:
  /// **'Favorite tags'**
  String get searchFavoriteTags;

  /// No description provided for @tagFavoriteAdd.
  ///
  /// In en, this message translates to:
  /// **'Add to favorite tags'**
  String get tagFavoriteAdd;

  /// No description provided for @tagFavoriteRemove.
  ///
  /// In en, this message translates to:
  /// **'Remove from favorite tags'**
  String get tagFavoriteRemove;

  /// No description provided for @backupImportFavoriteTagsLabel.
  ///
  /// In en, this message translates to:
  /// **'Favorite tags'**
  String get backupImportFavoriteTagsLabel;

  /// No description provided for @poolsTitle.
  ///
  /// In en, this message translates to:
  /// **'Pools & Comics'**
  String get poolsTitle;

  /// No description provided for @poolsSearchHint.
  ///
  /// In en, this message translates to:
  /// **'Search pools by title...'**
  String get poolsSearchHint;

  /// No description provided for @poolsEmpty.
  ///
  /// In en, this message translates to:
  /// **'No pools found'**
  String get poolsEmpty;

  /// No description provided for @poolsLoadError.
  ///
  /// In en, this message translates to:
  /// **'Failed to load pools.'**
  String get poolsLoadError;

  /// No description provided for @poolsOpenError.
  ///
  /// In en, this message translates to:
  /// **'Failed to open pool pages.'**
  String get poolsOpenError;

  /// No description provided for @poolsNotSupported.
  ///
  /// In en, this message translates to:
  /// **'Pools are not supported on this site.'**
  String get poolsNotSupported;

  /// No description provided for @poolsPostCount.
  ///
  /// In en, this message translates to:
  /// **'{count} pages'**
  String poolsPostCount(int count);

  /// No description provided for @poolsCategorySeries.
  ///
  /// In en, this message translates to:
  /// **'Series'**
  String get poolsCategorySeries;

  /// No description provided for @poolsCategoryCollection.
  ///
  /// In en, this message translates to:
  /// **'Collection'**
  String get poolsCategoryCollection;

  /// No description provided for @viewerPoolsSection.
  ///
  /// In en, this message translates to:
  /// **'Pools & Series'**
  String get viewerPoolsSection;

  /// No description provided for @poolsLoadingPages.
  ///
  /// In en, this message translates to:
  /// **'Loading pool pages...'**
  String get poolsLoadingPages;

  /// No description provided for @settingsPrivacy.
  ///
  /// In en, this message translates to:
  /// **'Privacy'**
  String get settingsPrivacy;

  /// No description provided for @privacyFlagSecureTitle.
  ///
  /// In en, this message translates to:
  /// **'Hide in Recents & block screenshots'**
  String get privacyFlagSecureTitle;

  /// No description provided for @privacyFlagSecureSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Blurs app preview in task switcher and prevents screen capture'**
  String get privacyFlagSecureSubtitle;

  /// No description provided for @privacyAppLockTitle.
  ///
  /// In en, this message translates to:
  /// **'App lock (PIN)'**
  String get privacyAppLockTitle;

  /// No description provided for @privacyAppLockSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Require a PIN code when opening Kitsu'**
  String get privacyAppLockSubtitle;

  /// No description provided for @privacyChangePinTitle.
  ///
  /// In en, this message translates to:
  /// **'Change PIN'**
  String get privacyChangePinTitle;

  /// No description provided for @privacyBiometricTitle.
  ///
  /// In en, this message translates to:
  /// **'Biometric unlock'**
  String get privacyBiometricTitle;

  /// No description provided for @privacyBiometricSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Use fingerprint or face unlock'**
  String get privacyBiometricSubtitle;

  /// No description provided for @privacyAutoLockTimeoutTitle.
  ///
  /// In en, this message translates to:
  /// **'Auto-lock delay'**
  String get privacyAutoLockTimeoutTitle;

  /// No description provided for @privacyTimeoutImmediate.
  ///
  /// In en, this message translates to:
  /// **'Immediately'**
  String get privacyTimeoutImmediate;

  /// No description provided for @privacyTimeout30s.
  ///
  /// In en, this message translates to:
  /// **'30 seconds'**
  String get privacyTimeout30s;

  /// No description provided for @privacyTimeout1m.
  ///
  /// In en, this message translates to:
  /// **'1 minute'**
  String get privacyTimeout1m;

  /// No description provided for @privacyTimeout5m.
  ///
  /// In en, this message translates to:
  /// **'5 minutes'**
  String get privacyTimeout5m;

  /// No description provided for @privacyLockTitle.
  ///
  /// In en, this message translates to:
  /// **'Kitsu is locked'**
  String get privacyLockTitle;

  /// No description provided for @privacyEnterPinPrompt.
  ///
  /// In en, this message translates to:
  /// **'Enter your PIN to continue'**
  String get privacyEnterPinPrompt;

  /// No description provided for @privacyWrongPinError.
  ///
  /// In en, this message translates to:
  /// **'Incorrect PIN. Try again.'**
  String get privacyWrongPinError;

  /// No description provided for @privacyUnlockWithBiometrics.
  ///
  /// In en, this message translates to:
  /// **'Unlock with biometrics'**
  String get privacyUnlockWithBiometrics;

  /// No description provided for @privacyBiometricReason.
  ///
  /// In en, this message translates to:
  /// **'Confirm your identity to unlock Kitsu'**
  String get privacyBiometricReason;

  /// No description provided for @privacyPinSetupTitle.
  ///
  /// In en, this message translates to:
  /// **'Set PIN'**
  String get privacyPinSetupTitle;

  /// No description provided for @privacyPinChangeTitle.
  ///
  /// In en, this message translates to:
  /// **'New PIN'**
  String get privacyPinChangeTitle;

  /// No description provided for @privacyPinConfirmTitle.
  ///
  /// In en, this message translates to:
  /// **'Confirm PIN'**
  String get privacyPinConfirmTitle;

  /// No description provided for @privacyPinVerifyTitle.
  ///
  /// In en, this message translates to:
  /// **'Enter current PIN'**
  String get privacyPinVerifyTitle;

  /// No description provided for @privacyPinFormatHint.
  ///
  /// In en, this message translates to:
  /// **'Enter 4 to 6 digits'**
  String get privacyPinFormatHint;

  /// No description provided for @privacyPinMismatchError.
  ///
  /// In en, this message translates to:
  /// **'PIN codes do not match'**
  String get privacyPinMismatchError;

  /// No description provided for @privacyPinSaved.
  ///
  /// In en, this message translates to:
  /// **'PIN saved'**
  String get privacyPinSaved;

  /// No description provided for @privacyPinDisabled.
  ///
  /// In en, this message translates to:
  /// **'App lock disabled'**
  String get privacyPinDisabled;

  /// No description provided for @privacyLockoutMessage.
  ///
  /// In en, this message translates to:
  /// **'Too many failed attempts. Try again in {seconds}s.'**
  String privacyLockoutMessage(int seconds);

  /// No description provided for @privacyLockoutMinutesMessage.
  ///
  /// In en, this message translates to:
  /// **'Too many failed attempts. Try again in {minutes}m {seconds}s.'**
  String privacyLockoutMinutesMessage(int minutes, int seconds);

  /// No description provided for @privacyCorruptedPinTitle.
  ///
  /// In en, this message translates to:
  /// **'Unable to verify PIN'**
  String get privacyCorruptedPinTitle;

  /// No description provided for @privacyCorruptedPinBody.
  ///
  /// In en, this message translates to:
  /// **'Your stored PIN record is missing or damaged, or Android Keystore is unavailable. Kitsu stays locked to protect your data.'**
  String get privacyCorruptedPinBody;

  /// No description provided for @privacyStorageErrorRetry.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get privacyStorageErrorRetry;

  /// No description provided for @privacyPinRecoveryTitle.
  ///
  /// In en, this message translates to:
  /// **'PIN recovery via Android screen lock'**
  String get privacyPinRecoveryTitle;

  /// No description provided for @privacyPinRecoverySubtitle.
  ///
  /// In en, this message translates to:
  /// **'Allow resetting a forgotten PIN using your phone\'s system PIN, pattern, password, or biometrics'**
  String get privacyPinRecoverySubtitle;

  /// No description provided for @privacyPinRecoveryUnavailableSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Set up a system screen lock in Android settings to enable recovery'**
  String get privacyPinRecoveryUnavailableSubtitle;

  /// No description provided for @privacyPinLossWarning.
  ///
  /// In en, this message translates to:
  /// **'If you forget your PIN while recovery is disabled, there is no backdoor or master password — you will need to clear Kitsu\'s app data to regain access.'**
  String get privacyPinLossWarning;

  /// No description provided for @privacyForgotPinAction.
  ///
  /// In en, this message translates to:
  /// **'Forgot PIN? Recover via device lock'**
  String get privacyForgotPinAction;

  /// No description provided for @privacyRecoveryReason.
  ///
  /// In en, this message translates to:
  /// **'Confirm your Android device lock to reset Kitsu PIN'**
  String get privacyRecoveryReason;

  /// No description provided for @privacyRecoverySuccess.
  ///
  /// In en, this message translates to:
  /// **'PIN reset successfully. All local data preserved.'**
  String get privacyRecoverySuccess;

  /// No description provided for @privacyRecoveryWarningDialogTitle.
  ///
  /// In en, this message translates to:
  /// **'Enable PIN recovery?'**
  String get privacyRecoveryWarningDialogTitle;

  /// No description provided for @privacyRecoveryWarningDialogBody.
  ///
  /// In en, this message translates to:
  /// **'Anyone who can unlock this Android device will be able to reset your Kitsu PIN without losing profiles or bookmarks. Local PIN recovery does not affect encrypted backups.'**
  String get privacyRecoveryWarningDialogBody;

  /// No description provided for @privacyHideInRecentsTitle.
  ///
  /// In en, this message translates to:
  /// **'Hide content in Recent Apps'**
  String get privacyHideInRecentsTitle;

  /// No description provided for @privacyHideInRecentsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Covers feed and viewer with a privacy screen when switching apps'**
  String get privacyHideInRecentsSubtitle;

  /// No description provided for @backupEncryptTitle.
  ///
  /// In en, this message translates to:
  /// **'Encrypt backup'**
  String get backupEncryptTitle;

  /// No description provided for @backupEncryptSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Protects the entire archive (bookmarks, settings, history, tags, profiles) with Argon2id + AES-256-GCM'**
  String get backupEncryptSubtitle;

  /// No description provided for @backupIncludeCredentialsTitle.
  ///
  /// In en, this message translates to:
  /// **'Include logins, passwords & API keys'**
  String get backupIncludeCredentialsTitle;

  /// No description provided for @backupIncludeCredentialsSubtitle.
  ///
  /// In en, this message translates to:
  /// **'Off by default. Requires authentication before export. Encryption is strongly recommended.'**
  String get backupIncludeCredentialsSubtitle;

  /// No description provided for @backupPasswordLabel.
  ///
  /// In en, this message translates to:
  /// **'Backup password'**
  String get backupPasswordLabel;

  /// No description provided for @backupPasswordConfirmLabel.
  ///
  /// In en, this message translates to:
  /// **'Confirm backup password'**
  String get backupPasswordConfirmLabel;

  /// No description provided for @backupPasswordMismatch.
  ///
  /// In en, this message translates to:
  /// **'Backup passwords do not match'**
  String get backupPasswordMismatch;

  /// No description provided for @backupPasswordRequired.
  ///
  /// In en, this message translates to:
  /// **'Enter a password to encrypt this backup'**
  String get backupPasswordRequired;

  /// No description provided for @backupPasswordWeakWarning.
  ///
  /// In en, this message translates to:
  /// **'Weak password: use at least 10 characters with mixed letters, digits, or symbols.'**
  String get backupPasswordWeakWarning;

  /// No description provided for @backupPasswordUnrecoverableWarning.
  ///
  /// In en, this message translates to:
  /// **'Kitsu never stores this password. If you lose it, the encrypted backup cannot be recovered — Android screen lock cannot decrypt it.'**
  String get backupPasswordUnrecoverableWarning;

  /// No description provided for @backupCredentialsAuthRequiredTitle.
  ///
  /// In en, this message translates to:
  /// **'Authentication required'**
  String get backupCredentialsAuthRequiredTitle;

  /// No description provided for @backupCredentialsAuthReason.
  ///
  /// In en, this message translates to:
  /// **'Verify your identity to export saved logins, passwords, and API keys'**
  String get backupCredentialsAuthReason;

  /// No description provided for @backupCredentialsAuthUnavailable.
  ///
  /// In en, this message translates to:
  /// **'To export credentials, first enable Kitsu App Lock (PIN) or set up an Android screen lock.'**
  String get backupCredentialsAuthUnavailable;

  /// No description provided for @backupPlaintextCredentialsTitle.
  ///
  /// In en, this message translates to:
  /// **'Export credentials WITHOUT encryption?'**
  String get backupPlaintextCredentialsTitle;

  /// No description provided for @backupPlaintextCredentialsBody.
  ///
  /// In en, this message translates to:
  /// **'Your saved passwords, tokens, and API keys will be stored in plaintext inside the ZIP file. Anyone with access to this file will be able to read them. Continue anyway?'**
  String get backupPlaintextCredentialsBody;

  /// No description provided for @backupPlaintextCredentialsConfirm.
  ///
  /// In en, this message translates to:
  /// **'Export unencrypted'**
  String get backupPlaintextCredentialsConfirm;

  /// No description provided for @backupDecryptTitle.
  ///
  /// In en, this message translates to:
  /// **'Encrypted Kitsu backup'**
  String get backupDecryptTitle;

  /// No description provided for @backupDecryptPrompt.
  ///
  /// In en, this message translates to:
  /// **'Enter the password used when creating this backup. Your local Kitsu PIN and Android lock are separate.'**
  String get backupDecryptPrompt;

  /// No description provided for @backupDecryptAction.
  ///
  /// In en, this message translates to:
  /// **'Decrypt'**
  String get backupDecryptAction;

  /// No description provided for @backupDecryptWrongPassword.
  ///
  /// In en, this message translates to:
  /// **'Wrong password or corrupted encrypted backup. Try again.'**
  String get backupDecryptWrongPassword;

  /// No description provided for @backupFormatEncrypted.
  ///
  /// In en, this message translates to:
  /// **'Encrypted Kitsu backup (.kitsu.enc)'**
  String get backupFormatEncrypted;

  /// No description provided for @backupFormatPlainKitsu.
  ///
  /// In en, this message translates to:
  /// **'Kitsu backup (.kitsu.zip)'**
  String get backupFormatPlainKitsu;

  /// No description provided for @backupFormatBoorusama.
  ///
  /// In en, this message translates to:
  /// **'Boorusama backup'**
  String get backupFormatBoorusama;

  /// No description provided for @backupFileTooLargeError.
  ///
  /// In en, this message translates to:
  /// **'Backup file exceeds the safety size limit.'**
  String get backupFileTooLargeError;

  /// No description provided for @backupUnsupportedParamsError.
  ///
  /// In en, this message translates to:
  /// **'Unsupported or unsafe encryption parameters in backup header.'**
  String get backupUnsupportedParamsError;

  /// No description provided for @viewerSortingTags.
  ///
  /// In en, this message translates to:
  /// **'Sorting tags...'**
  String get viewerSortingTags;

  /// No description provided for @viewerShowUnsorted.
  ///
  /// In en, this message translates to:
  /// **'Show unsorted'**
  String get viewerShowUnsorted;

  /// No description provided for @viewerSiteVerificationNeeded.
  ///
  /// In en, this message translates to:
  /// **'Site verification is needed to sort all tags'**
  String get viewerSiteVerificationNeeded;

  /// No description provided for @viewerVerifySite.
  ///
  /// In en, this message translates to:
  /// **'Verify site'**
  String get viewerVerifySite;

  /// No description provided for @viewerVerificationReload.
  ///
  /// In en, this message translates to:
  /// **'Reload'**
  String get viewerVerificationReload;

  /// No description provided for @viewerVerificationDone.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get viewerVerificationDone;

  /// No description provided for @viewerVerificationError.
  ///
  /// In en, this message translates to:
  /// **'Could not complete verification. Reload the page or try Done again.'**
  String get viewerVerificationError;

  /// No description provided for @settingsClearSiteSessions.
  ///
  /// In en, this message translates to:
  /// **'Clear site verification sessions'**
  String get settingsClearSiteSessions;

  /// No description provided for @settingsSiteSessionsCleared.
  ///
  /// In en, this message translates to:
  /// **'Site verification sessions cleared.'**
  String get settingsSiteSessionsCleared;

  /// No description provided for @settingsSiteSessionsClearError.
  ///
  /// In en, this message translates to:
  /// **'Unable to clear site verification sessions.'**
  String get settingsSiteSessionsClearError;

  /// No description provided for @profileOriginWarning.
  ///
  /// In en, this message translates to:
  /// **'Changing the site or API address will clear this profile’s saved sign-in details. Save and sign in again on the new site?'**
  String get profileOriginWarning;

  /// No description provided for @feedProfileValue.
  ///
  /// In en, this message translates to:
  /// **'Profile · {value}'**
  String feedProfileValue(Object value);

  /// No description provided for @feedServerValue.
  ///
  /// In en, this message translates to:
  /// **'Site · {value}'**
  String feedServerValue(Object value);

  /// No description provided for @feedDefaultValue.
  ///
  /// In en, this message translates to:
  /// **'Global settings · {value}'**
  String feedDefaultValue(Object value);

  /// No description provided for @feedUseGlobal.
  ///
  /// In en, this message translates to:
  /// **'Use global settings ({value})'**
  String feedUseGlobal(Object value);

  /// No description provided for @feedUseSite.
  ///
  /// In en, this message translates to:
  /// **'Use site settings ({value})'**
  String feedUseSite(Object value);

  /// No description provided for @feedResetServer.
  ///
  /// In en, this message translates to:
  /// **'Reset for site ({value})'**
  String feedResetServer(Object value);

  /// No description provided for @feedResetServerConfirm.
  ///
  /// In en, this message translates to:
  /// **'Restore the global value “{value}” for this site? This affects all profiles without their own setting.'**
  String feedResetServerConfirm(Object value);

  /// No description provided for @feedProfileHint.
  ///
  /// In en, this message translates to:
  /// **'Changes here apply to the current profile.'**
  String get feedProfileHint;

  /// No description provided for @settingOn.
  ///
  /// In en, this message translates to:
  /// **'On'**
  String get settingOn;

  /// No description provided for @settingOff.
  ///
  /// In en, this message translates to:
  /// **'Off'**
  String get settingOff;
}

class _AppLocalizationsDelegate extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) => <String>['en', 'ru'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {


  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en': return AppLocalizationsEn();
    case 'ru': return AppLocalizationsRu();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.'
  );
}
