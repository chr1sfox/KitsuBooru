import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Russian (`ru`).
class AppLocalizationsRu extends AppLocalizations {
  AppLocalizationsRu([String locale = 'ru']) : super(locale);

  @override
  String get appTitle => 'Kitsu';

  @override
  String get homeSubtitle => 'Локальный Android-клиент для Booru';

  @override
  String get homeStageBannerTitle => 'Добро пожаловать в Kitsu';

  @override
  String get homeStageBannerBody => 'Добавьте профиль вручную или восстановите резервную копию Kitsu или Boorusama.';

  @override
  String get openBackupImport => 'Импортировать бэкап Boorusama';

  @override
  String get backupImportTitle => 'Импорт из Boorusama';

  @override
  String get backupImportIntroTitle => 'Локальный импорт резервной копии Boorusama';

  @override
  String get backupImportIntroBody => 'Выберите архив .zip или отдельные файлы .json из Boorusama (профили, закладки, чёрные списки, настройки). Исходные файлы открываются только для чтения и не изменяются.';

  @override
  String get backupImportSecurityNote => 'Учётные данные (API-ключи, passHash, пароли, данные прокси) сохраняются исключительно в защищённом хранилище Android Keystore и никогда не попадают в открытый SQLite.';

  @override
  String get backupImportSelectFilesButton => 'Выбрать файлы копии (.zip / .json)';

  @override
  String get backupImportChooseAnotherButton => 'Выбрать другие файлы';

  @override
  String get backupImportConfirmButton => 'Начать импорт';

  @override
  String get backupImportResetButton => 'Импортировать другую копию';

  @override
  String get backupImportDoneButton => 'Готово';

  @override
  String get backupImportParsingTitle => 'Чтение файлов резервной копии…';

  @override
  String get backupImportParsingBody => 'Разбор архива и проверка записей без изменения локального хранилища.';

  @override
  String get backupImportImportingTitle => 'Импорт данных в Kitsu…';

  @override
  String backupImportProgressCount(int processed, int total) {
    return 'Обработано $processed из $total';
  }

  @override
  String backupImportProgressSection(String section) {
    return 'Текущий раздел: $section';
  }

  @override
  String get backupImportPreviewTitle => 'Предпросмотр импорта';

  @override
  String get backupImportPreviewEmpty => 'В выбранной резервной копии не найдено данных для импорта.';

  @override
  String get backupImportSourceLabel => 'Источник';

  @override
  String get backupImportVersionLabel => 'Версия Boorusama';

  @override
  String get backupImportProfilesLabel => 'Профили';

  @override
  String get backupImportCredentialsCountLabel => 'Профили с учётными данными (защищённое хранилище)';

  @override
  String get backupImportBookmarksLabel => 'Закладки';

  @override
  String get backupImportGlobalBlacklistLabel => 'Глобальные правила чёрного списка';

  @override
  String get backupImportProfileBlacklistLabel => 'Правила чёрного списка профилей';

  @override
  String get backupImportSettingsLabel => 'Глобальные настройки';

  @override
  String get backupImportFavoriteTagsDeferredLabel => 'Избранные теги (отложено на следующий этап)';

  @override
  String get backupImportDeferredSectionsLabel => 'Разделы, отложенные после Этапа 1';

  @override
  String get backupImportYes => 'Да';

  @override
  String get backupImportNo => 'Нет';

  @override
  String get backupImportReportTitle => 'Импорт завершён';

  @override
  String get backupImportReportSubtitle => 'Все изменения безопасно сохранены в локальное хранилище.';

  @override
  String get backupImportServersCreatedLabel => 'Серверы (создано / использовано)';

  @override
  String backupImportServersCreatedValue(int created, int reused) {
    return 'создано: $created, использовано: $reused';
  }

  @override
  String get backupImportProfilesResultLabel => 'Импортировано профилей';

  @override
  String backupImportProfilesResultValue(int created, int updated, int stubs) {
    return 'создано: $created, обновлено: $updated, авто-заглушек: $stubs';
  }

  @override
  String get backupImportCredentialsStoredLabel => 'Сохранено наборов учётных данных';

  @override
  String get backupImportBookmarksResultLabel => 'Импортировано закладок';

  @override
  String backupImportBookmarksResultValue(int imported, int duplicates) {
    return 'импортировано: $imported, дубликатов пропущено: $duplicates';
  }

  @override
  String get backupImportBlacklistsResultLabel => 'Правила чёрных списков';

  @override
  String backupImportBlacklistsResultValue(int imported, int duplicates) {
    return 'импортировано: $imported, дубликатов пропущено: $duplicates';
  }

  @override
  String get backupImportDurationLabel => 'Длительность';

  @override
  String backupImportDurationMs(int ms) {
    return '$ms мс';
  }

  @override
  String backupImportWarningsTitle(int count) {
    return 'Предупреждения ($count)';
  }

  @override
  String backupImportSkippedTitle(int count) {
    return 'Пропущенные записи ($count)';
  }

  @override
  String backupImportSkippedItemSummary(String reason, int count) {
    return '$reason ($count)';
  }

  @override
  String backupImportErrorSourceFile(String fileName) {
    return 'Файл: $fileName';
  }

  @override
  String get backupErrorFileNotFound => 'Выбранный файл резервной копии не найден.';

  @override
  String get backupErrorFileRead => 'Не удалось прочитать выбранный файл резервной копии.';

  @override
  String get backupErrorEmptyInput => 'Не выбрано ни одного доступного для чтения файла.';

  @override
  String get backupErrorInvalidZip => 'Выбранный архив .zip повреждён или имеет неверный формат.';

  @override
  String get backupErrorInvalidJson => 'Не удалось разобрать выбранный файл .json.';

  @override
  String get backupErrorUnsupportedFormat => 'Неподдерживаемый формат файла. Выберите архив .zip или файл .json из Boorusama.';

  @override
  String get backupErrorStorageFailure => 'Ошибка при сохранении в локальное хранилище. Все изменения были полностью отменены.';

  @override
  String get backupErrorUnexpected => 'Произошла непредвиденная ошибка во время импорта.';

  @override
  String get backupSectionManifest => 'Манифест';

  @override
  String get backupSectionProfiles => 'Профили';

  @override
  String get backupSectionBookmarks => 'Закладки';

  @override
  String get backupSectionBlacklistedTags => 'Чёрный список тегов';

  @override
  String get backupSectionSettings => 'Настройки';

  @override
  String get backupSectionFavoriteTags => 'Избранные теги';

  @override
  String get backupSectionSearchHistories => 'История поиска';

  @override
  String get backupSectionDownloads => 'Загрузки';

  @override
  String get backupSectionUnknown => 'Неизвестный раздел';

  @override
  String backupWarningTrailingBytes(int bytes) {
    return 'Восстановлен повреждённый хвост JSON (проигнорировано байт: $bytes).';
  }

  @override
  String get backupWarningUnknownBooruEngine => 'Обнаружен неизвестный движок Booru; импортирован как unknown.';

  @override
  String backupWarningDeferredSection(String section) {
    return 'Раздел «$section» отложен на будущий этап и пропущен.';
  }

  @override
  String get backupWarningManifestMissingEntry => 'Файл, указанный в manifest.json, отсутствует в архиве.';

  @override
  String get backupWarningManifestExportFailure => 'В manifest.json зафиксирована ошибка экспорта Boorusama.';

  @override
  String backupWarningPostIdFromSourceUrl(int count) {
    return 'ID постов извлечены из sourceUrl для $count закл.';
  }

  @override
  String backupWarningPostIdFallbackMd5(int count) {
    return 'Использован резервный MD5-идентификатор для $count закл. без ID поста.';
  }

  @override
  String backupWarningProfileStubAutoCreated(int count) {
    return 'Автоматически создано профилей-заглушек для закладок: $count.';
  }

  @override
  String get backupWarningUnsupportedSectionFile => 'Пропущен неподдерживаемый файл внутри резервной копии.';

  @override
  String get backupWarningInvalidRecordFieldFallback => 'Для одного или нескольких некорректных полей применены значения по умолчанию.';

  @override
  String get backupSkipMissingPostIdentity => 'Отсутствует идентификатор поста';

  @override
  String get backupSkipMalformedRecord => 'Некорректная запись';

  @override
  String get backupSkipDuplicateRecord => 'Дубликат записи';

  @override
  String get backupSkipEmptyExpression => 'Пустое правило чёрного списка';

  @override
  String get backupSkipInvalidUrl => 'Некорректный URL сервера';

  @override
  String get backupSkipUnsupportedFileType => 'Неподдерживаемый тип файла';

  @override
  String get backupSkipDeferredForFutureStage => 'Отложено на будущий этап';

  @override
  String get errorGenericTitle => 'Произошла ошибка';

  @override
  String get errorUnknown => 'Произошла непредвиденная ошибка.';

  @override
  String get actionRetry => 'Повторить';

  @override
  String get actionBack => 'Назад';

  @override
  String get actionCancel => 'Отмена';

  @override
  String get feedTitle => 'Лента';

  @override
  String get profilesTitle => 'Выбрать профиль';

  @override
  String get noActiveProfile => 'Импортируйте профиль для этой области.';

  @override
  String get feedEmpty => 'Нет постов для показа. Измените запрос или проверьте чёрный список.';

  @override
  String get searchHint => 'Поиск тегов...';

  @override
  String get searchAction => 'Поиск';

  @override
  String get layoutMasonry => 'Мозаика';

  @override
  String get layoutGrid => 'Сетка';

  @override
  String get columnsLabel => 'Столбцы';

  @override
  String get appearanceLabel => 'Оформление';

  @override
  String get themeLight => 'Светлая';

  @override
  String get themeDark => 'Тёмная';

  @override
  String get themeAmoled => 'AMOLED';

  @override
  String get themeSystem => 'Системная';

  @override
  String get sortLabel => 'Сортировка';

  @override
  String get sortNewest => 'Сначала новые';

  @override
  String get sortOldest => 'Сначала старые';

  @override
  String get sortScore => 'Оценка';

  @override
  String get sortFavorites => 'Избранное';

  @override
  String get sortRandom => 'Случайно';

  @override
  String get feedRatingSection => 'Рейтинг';

  @override
  String get feedVisibilitySection => 'Видимость';

  @override
  String get ratingAll => 'Все рейтинги';

  @override
  String get ratingGeneral => 'Общий';

  @override
  String get ratingSensitive => 'Деликатный';

  @override
  String get ratingQuestionable => 'Сомнительный';

  @override
  String get ratingExplicit => 'Откровенный';

  @override
  String get ratingUnknown => 'Неизвестный';

  @override
  String get categoryGeneral => 'Общие';

  @override
  String get categoryArtist => 'Автор';

  @override
  String get categoryCharacter => 'Персонаж';

  @override
  String get categoryCopyright => 'Произведение';

  @override
  String get categoryMeta => 'Мета';

  @override
  String get categorySpecies => 'Вид';

  @override
  String get categoryLore => 'Лор';

  @override
  String get categoryStudio => 'Студия';

  @override
  String get categoryUnknown => 'Без категории';

  @override
  String get blacklistTitle => 'Чёрные списки';

  @override
  String get scopeGlobal => 'Глобальный';

  @override
  String get scopeServer => 'Текущий сервер';

  @override
  String get scopeProfile => 'Текущий профиль';

  @override
  String get scopeEnabled => 'Область включена';

  @override
  String get blacklistBypass => 'Обойти чёрный список в этом сеансе';

  @override
  String get blacklistReveal => 'Временно показать скрытые посты';

  @override
  String get blacklistSearch => 'Поиск правил';

  @override
  String get blacklistEmpty => 'Нет подходящих правил';

  @override
  String get ruleAdd => 'Добавить правило';

  @override
  String get ruleEdit => 'Изменить правило';

  @override
  String get ruleDelete => 'Удалить правило';

  @override
  String get ruleExpression => 'Выражение правила';

  @override
  String get ruleEnabled => 'Правило включено';

  @override
  String get actionSave => 'Сохранить';

  @override
  String get actionDelete => 'Удалить';

  @override
  String get actionCopy => 'Копировать';

  @override
  String get actionClose => 'Закрыть';

  @override
  String get ruleInvalid => 'Неверное или повторяющееся правило. Проверьте выражение и повторите.';

  @override
  String get ruleDeleteBody => 'Удалить это правило из выбранной области?';

  @override
  String get rulesTransfer => 'Импорт / экспорт правил';

  @override
  String get rulesImport => 'Импорт правил';

  @override
  String get rulesExport => 'Экспорт правил';

  @override
  String get rulesText => 'Обычный текст';

  @override
  String get rulesJson => 'JSON';

  @override
  String get rulesData => 'Данные правил';

  @override
  String get rulesTransferHelp => 'Текст: одно правило на строку. JSON сохраняет состояние правил. Импорт добавляет правила в выбранную область.';

  @override
  String get rulesTransferInvalid => 'Некоторые правила неверны. Ничего не импортировано.';

  @override
  String get selectAll => 'Выбрать все';

  @override
  String get selectionClear => 'Снять выделение';

  @override
  String get bulkBookmark => 'В закладки выбранное';

  @override
  String get bookmarkToggle => 'Переключить закладку';

  @override
  String get postInfo => 'Информация и теги';

  @override
  String get tagExclude => 'Исключить тег';

  @override
  String get tagCopy => 'Копировать тег';

  @override
  String get tagsCopyAll => 'Копировать все теги';

  @override
  String get tagBlacklist => 'В чёрный список';

  @override
  String get mediaVideo => 'Видео';

  @override
  String get mediaGif => 'GIF';

  @override
  String get mediaAnimated => 'Анимация';

  @override
  String get previewUnavailable => 'Превью недоступно';

  @override
  String get errorNetwork => 'Не удалось загрузить посты. Проверьте соединение и повторите.';

  @override
  String get errorAuth => 'Нужна авторизация. Проверьте учётные данные профиля.';

  @override
  String get errorRateLimit => 'Достигнут лимит запросов. Подождите перед повтором.';

  @override
  String get errorStorage => 'Не удалось обновить локальные данные. Повторите.';

  @override
  String get errorBlacklistLoad => 'Не удалось загрузить чёрные списки. Повторите перед просмотром постов.';

  @override
  String get autocompleteError => 'Подсказки тегов недоступны. Поиск по-прежнему работает.';

  @override
  String get feedContinue => 'Загрузить ещё';

  @override
  String get engineDanbooru => 'Danbooru';

  @override
  String get engineGelbooru => 'Gelbooru';

  @override
  String get engineGelbooruV2 => 'Gelbooru V2';

  @override
  String get engineMoebooru => 'Moebooru';

  @override
  String get engineE621 => 'e621';

  @override
  String get engineZerochan => 'Zerochan';

  @override
  String get engineSankaku => 'Sankaku';

  @override
  String get engineShimmie2 => 'Shimmie2';

  @override
  String get engineUnknown => 'Неизвестный движок';

  @override
  String blacklistHiddenSummary(int count) {
    return 'Скрыто: $count';
  }

  @override
  String selectionCount(int count) {
    return 'Выбрано: $count';
  }

  @override
  String ruleMatchCount(int count) {
    return 'Совпадений в загруженных постах: $count';
  }

  @override
  String tagPostCount(int count) {
    return 'Постов: $count';
  }

  @override
  String columnsCount(int count) {
    return 'Столбцов: $count';
  }

  @override
  String tagLimitWarning(int count, int max) {
    return 'Тегов: $count, лимит профиля: $max. Запрос сохранён целиком.';
  }

  @override
  String postMetadata(String id, String width, String height, String rating) {
    return 'Пост $id · $width × $height · $rating';
  }

  @override
  String rulesImported(int count, int duplicates) {
    return 'Импортировано правил: $count; пропущено повторов: $duplicates.';
  }

  @override
  String get viewerSample => 'Образец';

  @override
  String get viewerLoadOriginal => 'Загрузить оригинал';

  @override
  String get viewerDownloadOriginal => 'Скачать оригинал';

  @override
  String get viewerOpenSource => 'Открыть страницу поста';

  @override
  String get viewerShare => 'Поделиться';

  @override
  String get viewerCopyLink => 'Скопировать ссылку';

  @override
  String get viewerFullscreen => 'Полноэкранный режим';

  @override
  String get viewerPlay => 'Воспроизвести';

  @override
  String get viewerPause => 'Пауза';

  @override
  String get viewerMute => 'Выключить звук';

  @override
  String get viewerUnmute => 'Включить звук';

  @override
  String get viewerSeek => 'Позиция видео';

  @override
  String get viewerParentPost => 'Родительский пост';

  @override
  String get viewerChildPosts => 'Дочерние посты';

  @override
  String get viewerMediaError => 'Не удалось загрузить медиа.';

  @override
  String get viewerActionError => 'Не удалось выполнить действие.';

  @override
  String get viewerFileSize => 'Размер файла';

  @override
  String get bookmarksTitle => 'Закладки';

  @override
  String get bookmarksAll => 'Все';

  @override
  String get bookmarksAddFolder => 'Создать папку';

  @override
  String get bookmarksRenameFolder => 'Переименовать папку';

  @override
  String get bookmarksDeleteFolder => 'Удалить папку';

  @override
  String get bookmarksCancel => 'Отмена';

  @override
  String get bookmarksSave => 'Сохранить';

  @override
  String get bookmarksSearch => 'Поиск по тегам';

  @override
  String get bookmarksFilters => 'Фильтры';

  @override
  String get bookmarksProfile => 'Профиль';

  @override
  String get bookmarksServer => 'Сервер';

  @override
  String get bookmarksSort => 'Сортировка';

  @override
  String get bookmarksApplyBlacklist => 'Применять чёрные списки';

  @override
  String get bookmarksNewest => 'Сначала новые';

  @override
  String get bookmarksOldest => 'Сначала старые';

  @override
  String get bookmarksPostIdDescending => 'ID поста по убыванию';

  @override
  String get bookmarksPostIdAscending => 'ID поста по возрастанию';

  @override
  String get bookmarksMove => 'Переместить в папку';

  @override
  String get bookmarksDownload => 'Скачать выбранные';

  @override
  String get bookmarksDelete => 'Удалить';

  @override
  String get bookmarksClear => 'Снять выделение';

  @override
  String get bookmarksSelectAll => 'Выбрать все';

  @override
  String get bookmarksRetry => 'Повторить';

  @override
  String get bookmarksAuthRequired => 'Требуется авторизация';

  @override
  String get bookmarksRateLimited => 'Лимит запросов. Повторите позже.';

  @override
  String get bookmarksUnavailable => 'Пост недоступен';

  @override
  String get bookmarksNetworkError => 'Не удалось загрузить медиа';

  @override
  String get bookmarksEmpty => 'Нет закладок';

  @override
  String get bookmarksLoadMore => 'Загрузить ещё';

  @override
  String get bookmarksConfirmDelete => 'Удалить выбранные элементы? При удалении папки закладки сохраняются.';

  @override
  String get downloadsTitle => 'Загрузки';

  @override
  String get downloadsActive => 'Активные';

  @override
  String get downloadsQueued => 'В очереди';

  @override
  String get downloadsCompleted => 'Завершённые';

  @override
  String get downloadsFailed => 'Ошибки';

  @override
  String get downloadsCancel => 'Отменить';

  @override
  String get downloadsRetry => 'Повторить';

  @override
  String get downloadsClearCompleted => 'Очистить завершённые';

  @override
  String get downloadsSettings => 'Настройки загрузок';

  @override
  String get downloadsSubfolder => 'Подпапка назначения';

  @override
  String get downloadsPerProfile => 'Отдельная папка для каждого профиля';

  @override
  String get downloadsFilenameTemplate => 'Шаблон имени файла';

  @override
  String get downloadsSkipExisting => 'Пропускать существующие файлы';

  @override
  String get downloadsWifiOnly => 'Только Wi-Fi';

  @override
  String get downloadsSidecar => 'Файл метаданных';

  @override
  String get downloadsSave => 'Сохранить';

  @override
  String get downloadsCancelSettings => 'Закрыть';

  @override
  String get downloadsEmpty => 'Нет загрузок';

  @override
  String get downloadsProfile => 'Профиль';

  @override
  String get downloadsPaused => 'Приостановлено';

  @override
  String get downloadsSkippedExists => 'Уже существует';

  @override
  String get downloadsCancelled => 'Отменено';

  @override
  String get downloadsNone => 'Нет';

  @override
  String get downloadsJson => 'JSON';

  @override
  String get downloadsTxt => 'Текст';

  @override
  String get downloadsWifiRequired => 'Требуется Wi-Fi. Подключитесь и повторите.';

  @override
  String get downloadsInsufficientSpace => 'Недостаточно места';

  @override
  String get downloadsNetworkError => 'Не удалось скачать. Проверьте подключение.';

  @override
  String get downloadsStorageError => 'Не удалось сохранить файл';

  @override
  String get downloadsMissingUrl => 'Ссылка на оригинал недоступна';

  @override
  String get bulkDownload => 'Скачать выбранные';

  @override
  String get addSiteProfile => 'Добавить площадку';

  @override
  String get manageSitesProfiles => 'Добавить / управлять профилями';

  @override
  String get filterDisplay => 'Фильтры и вид';

  @override
  String get hideBookmarked => 'Скрывать закладки';

  @override
  String get hideViewed => 'Скрывать просмотренное';

  @override
  String get profilesAdd => 'Добавить профиль';

  @override
  String get profilesEdit => 'Изменить профиль';

  @override
  String get profilesName => 'Название профиля';

  @override
  String get profilesSite => 'Площадка';

  @override
  String get profilesCustomSite => 'Другая площадка';

  @override
  String get profilesUrl => 'HTTPS-адрес площадки';

  @override
  String get profilesEngine => 'Движок Booru';

  @override
  String get profilesAuth => 'Авторизация';

  @override
  String get profilesLogin => 'Логин';

  @override
  String get profilesSecret => 'Учётные данные';

  @override
  String get profilesShow => 'Показать учётные данные';

  @override
  String get profilesHide => 'Скрыть учётные данные';

  @override
  String get profilesTags => 'Всегда включать теги';

  @override
  String get profilesDuplicate => 'Дублировать профиль';

  @override
  String get profilesTest => 'Проверить подключение';

  @override
  String get profilesSuccess => 'Подключение установлено';

  @override
  String get profilesFailure => 'Не удалось подключиться. Проверьте площадку и учётные данные.';

  @override
  String get profilesError => 'Не удалось сохранить профиль. Проверьте название, HTTPS-адрес и учётные данные.';

  @override
  String get authAnonymous => 'Без авторизации';

  @override
  String get authApiKey => 'API-ключ';

  @override
  String get authPassHash => 'Хеш пароля';

  @override
  String get authBasic => 'Логин и пароль';

  @override
  String get authOauth => 'Токен OAuth';

  @override
  String get authCookie => 'Cookie сессии';

  @override
  String get settingsTitle => 'Настройки';

  @override
  String get settingsAppearance => 'Оформление';

  @override
  String get settingsTheme => 'Тема';

  @override
  String get settingsSystem => 'Системная';

  @override
  String get settingsLight => 'Светлая';

  @override
  String get settingsDark => 'Тёмная';

  @override
  String get settingsAmoled => 'AMOLED';

  @override
  String get settingsPalette => 'Цветовая палитра';

  @override
  String get settingsFoxOrange => 'Лисий оранжевый';

  @override
  String get settingsSunsetCoral => 'Закатный коралловый';

  @override
  String get settingsAmberGold => 'Золотой янтарь';

  @override
  String get settingsCrimsonFox => 'Багряная лиса';

  @override
  String get settingsLanguage => 'Язык';

  @override
  String get settingsRussian => 'Русский';

  @override
  String get settingsEnglish => 'Английский';

  @override
  String get settingsReduceAnimations => 'Уменьшить анимацию';

  @override
  String get settingsFeed => 'Лента';

  @override
  String get settingsLayout => 'Вид ленты';

  @override
  String get settingsMasonry => 'Мозаика';

  @override
  String get settingsGrid => 'Сетка';

  @override
  String get settingsColumns => 'Столбцы';

  @override
  String get settingsHideBookmarked => 'Скрывать закладки';

  @override
  String get settingsHideViewed => 'Скрывать просмотренное';

  @override
  String get settingsShowMediaBadges => 'Показывать тип медиа';

  @override
  String get settingsViewer => 'Просмотр';

  @override
  String get settingsDefaultQuality => 'Качество по умолчанию';

  @override
  String get settingsSample => 'Образец';

  @override
  String get settingsOriginal => 'Оригинал';

  @override
  String get settingsSwipeDirection => 'Направление пролистывания';

  @override
  String get settingsHorizontal => 'Горизонтально';

  @override
  String get settingsVertical => 'Вертикально';

  @override
  String get settingsAutoplayVideo => 'Автовоспроизведение видео';

  @override
  String get settingsMuteVideoByDefault => 'Видео без звука по умолчанию';

  @override
  String get settingsShowOverlayInitially => 'Показывать элементы управления';

  @override
  String get settingsDownloads => 'Загрузки';

  @override
  String get settingsSubfolder => 'Папка загрузок';

  @override
  String get settingsSeparateFolderPerProfile => 'Отдельная папка для каждого профиля';

  @override
  String get settingsFilenameTemplate => 'Шаблон имени файла';

  @override
  String get settingsSkipExisting => 'Пропускать существующие файлы';

  @override
  String get settingsWifiOnly => 'Только Wi-Fi';

  @override
  String get settingsSidecarMetadata => 'Файл метаданных';

  @override
  String get settingsNone => 'Нет';

  @override
  String get settingsJson => 'JSON';

  @override
  String get settingsTxt => 'Текст';

  @override
  String get settingsDataAndStorage => 'Данные и хранилище';

  @override
  String get settingsDiskCacheSize => 'Кеш изображений на диске';

  @override
  String get settingsDiskCacheLimit => 'Лимит кеша на диске';

  @override
  String get settingsClearImageCache => 'Очистить кеш изображений';

  @override
  String get settingsRamCacheLimit => 'Лимит кеша в ОЗУ (RAM)';

  @override
  String get settingsQuickLinks => 'Быстрые ссылки';

  @override
  String get settingsManageSitesAndProfiles => 'Площадки и профили';

  @override
  String get settingsBlacklists => 'Чёрные списки';

  @override
  String get settingsBackupImport => 'Импортировать бэкап Boorusama';

  @override
  String get settingsAbout => 'О приложении';

  @override
  String get settingsApplicationName => 'Kitsu';

  @override
  String get settingsSave => 'Сохранить';

  @override
  String get settingsCancel => 'Отмена';

  @override
  String get settingsRetry => 'Повторить';

  @override
  String get settingsLoadError => 'Не удалось загрузить настройки.';

  @override
  String get settingsSaveError => 'Не удалось сохранить настройки.';

  @override
  String get settingsCacheError => 'Не удалось открыть кеш изображений.';

  @override
  String get settingsCacheCleared => 'Кеш изображений очищен.';

  @override
  String settingsBytes(int bytes) {
    return '$bytes Б';
  }

  @override
  String settingsKilobytes(String value) {
    return '$value КБ';
  }

  @override
  String settingsMegabytes(String value) {
    return '$value МБ';
  }

  @override
  String settingsGigabytes(String value) {
    return '$value ГБ';
  }

  @override
  String get settingsMaterialYouTitle => 'Material You';

  @override
  String get settingsMaterialYouSubtitle => 'Использовать цвета обоев Android';

  @override
  String get settingsMaterialYouUnavailable => 'Используется палитра Kitsu (нужен Android 12+)';

  @override
  String get settingsMaterialYouActiveHint => 'Активны динамические цвета обоев';

  @override
  String get profileSiteAndAuth => 'Сайт и вход';

  @override
  String get profileSearchAndContent => 'Поиск и фильтры';

  @override
  String get profileDisplay => 'Вид';

  @override
  String get profileSiteUrl => 'Адрес сайта';

  @override
  String get profileApiUrlOptional => 'API URL (необязательно)';

  @override
  String get profileClearSavedCredentials => 'Очистить сохранённые данные';

  @override
  String get profileKeepSecretHint => 'Сохранено — оставьте пустым, чтобы не менять';

  @override
  String get profilePassword => 'Пароль';

  @override
  String get profileSankakuTokenHint => 'Sankaku обменивает логин и пароль на OAuth-токен в защищённом хранилище.';

  @override
  String get profileTesting => 'Проверка...';

  @override
  String get profileTestsSavedProfile => 'Проверяет сохранённый профиль';

  @override
  String get profileAddTags => 'Добавить теги';

  @override
  String get profileFeedLayout => 'Вид ленты';

  @override
  String get profileColumns => 'Столбцы';

  @override
  String profileUseGlobal(Object value) {
    return 'Как в общих настройках ($value)';
  }

  @override
  String profileUseSite(Object value) {
    return 'Как у площадки ($value)';
  }

  @override
  String get profileImportBoorusama => 'Импорт бэкапа Boorusama';

  @override
  String get profileActive => 'Активный';

  @override
  String get profileUsername => 'Имя пользователя';

  @override
  String get profileUserId => 'ID пользователя';

  @override
  String get profileAutoDetectEngine => 'Определить движок';

  @override
  String profileAutoDetectFound(String engine) {
    return 'Обнаружен движок: $engine';
  }

  @override
  String get profileAutoDetectNotFound => 'Поддерживаемый движок не найден';

  @override
  String get profileAutoDetectFailed => 'Не удалось определить движок';

  @override
  String get bookmarksSitesAndFolders => 'Площадки и папки';

  @override
  String get bookmarksAllSites => 'Все сайты';

  @override
  String get bookmarksFolders => 'Папки';

  @override
  String get blacklistGlobalSubtitle => 'Действует на всех сайтах и профилях';

  @override
  String blacklistServerSubtitle(String server) {
    return 'Действует для площадки: $server';
  }

  @override
  String blacklistProfileSubtitle(String profile) {
    return 'Действует для профиля: $profile';
  }

  @override
  String get tagSearch => 'Искать тег';

  @override
  String get searchRecentTags => 'Недавние теги';

  @override
  String get searchClearRecent => 'Очистить';

  @override
  String get downloadsBackgroundTitle => 'Загрузка файлов';

  @override
  String downloadsBackgroundBody(int count) {
    return 'Осталось файлов: $count';
  }

  @override
  String get accountBlacklistTitle => 'ЧС аккаунта площадки';

  @override
  String accountBlacklistSubtitle(String site) {
    return 'Правила из настроек аккаунта $site (отдельно от ЧС Kitsu)';
  }

  @override
  String accountBlacklistCount(int count) {
    return 'Правил из аккаунта: $count';
  }

  @override
  String get accountBlacklistEmpty => 'В аккаунте нет правил ЧС';

  @override
  String get accountBlacklistSyncError => 'Не удалось обновить ЧС аккаунта';

  @override
  String get accountBlacklistSync => 'Обновить';

  @override
  String get settingsGestures => 'Жесты';

  @override
  String get settingsFeedLongPress => 'Зажатие арта в ленте';

  @override
  String get settingsGestureMenu => 'Меню действий';

  @override
  String get quickSelect => 'Выбрать';

  @override
  String get quickDownload => 'Скачать';

  @override
  String get quickBookmark => 'В закладки';

  @override
  String get quickRemoveBookmark => 'Убрать из закладок';

  @override
  String get viewerOriginalLink => 'Ссылка на оригинал';

  @override
  String get originalFileLink => 'Ссылка на оригинал';

  @override
  String get quickPostPage => 'Страница поста';

  @override
  String get linkCopied => 'Ссылка скопирована';

  @override
  String get copyLinks => 'Копировать ссылки';

  @override
  String linksCopied(int count) {
    return 'Скопировано ссылок: $count';
  }

  @override
  String addedToDownloads(int count) {
    return 'Добавлено в загрузки: $count';
  }

  @override
  String get openDownloads => 'Открыть';

  @override
  String get settingsGestureSelect => 'Мультивыбор';

  @override
  String get settingsGestureBookmark => 'В закладки';

  @override
  String get settingsGestureDownload => 'Скачать оригинал';

  @override
  String get settingsGestureInfo => 'Информация и теги';

  @override
  String get settingsGestureNone => 'Выкл';

  @override
  String get settingsBookmarkButton => 'Кнопка закладки на артах';

  @override
  String get settingsBookmarkButtonAlways => 'Всегда';

  @override
  String get settingsBookmarkButtonSavedOnly => 'Только сохранённые';

  @override
  String get settingsBookmarkButtonHidden => 'Скрыть';

  @override
  String get settingsViewerLongPress => 'Зажатие в просмотрщике';

  @override
  String get feedSelectPosts => 'Выбрать арты';

  @override
  String get bookmarkAddedToast => 'Добавлено в закладки';

  @override
  String get bookmarkRemovedToast => 'Удалено из закладок';

  @override
  String get settingsBackupAndImport => 'Бэкап и импорт';

  @override
  String get settingsBackupAndImportSubtitle => 'Копии Kitsu (.kitsu.zip) и Boorusama (.zip, .json)';

  @override
  String get backupSelectAnyFile => 'Выбрать бэкап (.zip / .json)';

  @override
  String get backupSupportsBothHint => 'Поддерживает резервные копии Kitsu (.kitsu.zip) и бэкапы Boorusama (.zip, .json).';

  @override
  String get viewerLoadingVideo => 'Загрузка видео…';

  @override
  String get searchFavoriteTags => 'Избранные теги';

  @override
  String get tagFavoriteAdd => 'В избранные теги';

  @override
  String get tagFavoriteRemove => 'Убрать из избранных тегов';

  @override
  String get backupImportFavoriteTagsLabel => 'Избранные теги';

  @override
  String get poolsTitle => 'Пулы и комиксы';

  @override
  String get poolsSearchHint => 'Поиск пулов по названию…';

  @override
  String get poolsEmpty => 'Пулы не найдены';

  @override
  String get poolsLoadError => 'Не удалось загрузить пулы.';

  @override
  String get poolsOpenError => 'Не удалось открыть страницы пула.';

  @override
  String get poolsNotSupported => 'Пулы не поддерживаются на этой площадке.';

  @override
  String poolsPostCount(int count) {
    return '$count стр.';
  }

  @override
  String get poolsCategorySeries => 'Комикс / серия';

  @override
  String get poolsCategoryCollection => 'Подборка';

  @override
  String get viewerPoolsSection => 'Пулы и серии';

  @override
  String get poolsLoadingPages => 'Загрузка страниц пула…';

  @override
  String get settingsPrivacy => 'Приватность';

  @override
  String get privacyFlagSecureTitle => 'Скрывать в недавних и запретить скриншоты';

  @override
  String get privacyFlagSecureSubtitle => 'Скрывает превью приложения в недавних и блокирует скриншоты';

  @override
  String get privacyAppLockTitle => 'Блокировка приложения (PIN)';

  @override
  String get privacyAppLockSubtitle => 'Запрашивать PIN-код при открытии Kitsu';

  @override
  String get privacyChangePinTitle => 'Изменить PIN-код';

  @override
  String get privacyBiometricTitle => 'Разблокировка по биометрии';

  @override
  String get privacyBiometricSubtitle => 'Использовать отпечаток пальца или лицо';

  @override
  String get privacyAutoLockTimeoutTitle => 'Задержка автоблокировки';

  @override
  String get privacyTimeoutImmediate => 'Сразу';

  @override
  String get privacyTimeout30s => '30 секунд';

  @override
  String get privacyTimeout1m => '1 минута';

  @override
  String get privacyTimeout5m => '5 минут';

  @override
  String get privacyLockTitle => 'Kitsu заблокирован';

  @override
  String get privacyEnterPinPrompt => 'Введите PIN-код для входа';

  @override
  String get privacyWrongPinError => 'Неверный PIN-код. Попробуйте снова.';

  @override
  String get privacyUnlockWithBiometrics => 'Войти по биометрии';

  @override
  String get privacyBiometricReason => 'Подтвердите личность для входа в Kitsu';

  @override
  String get privacyPinSetupTitle => 'Установить PIN-код';

  @override
  String get privacyPinChangeTitle => 'Новый PIN-код';

  @override
  String get privacyPinConfirmTitle => 'Подтвердите PIN-код';

  @override
  String get privacyPinVerifyTitle => 'Введите текущий PIN-код';

  @override
  String get privacyPinFormatHint => 'Введите от 4 до 6 цифр';

  @override
  String get privacyPinMismatchError => 'PIN-коды не совпадают';

  @override
  String get privacyPinSaved => 'PIN-код сохранён';

  @override
  String get privacyPinDisabled => 'Блокировка приложения отключена';

  @override
  String privacyLockoutMessage(int seconds) {
    return 'Слишком много неверных попыток. Повторите через $seconds с.';
  }

  @override
  String privacyLockoutMinutesMessage(int minutes, int seconds) {
    return 'Слишком много неверных попыток. Повторите через $minutes мин $seconds с.';
  }

  @override
  String get privacyCorruptedPinTitle => 'Не удалось проверить PIN-код';

  @override
  String get privacyCorruptedPinBody => 'Сохранённый PIN-код повреждён или отсутствует, либо недоступен Android Keystore. Kitsu остаётся заблокированным для защиты данных.';

  @override
  String get privacyStorageErrorRetry => 'Повторить';

  @override
  String get privacyPinRecoveryTitle => 'Восстановление PIN через экран блокировки Android';

  @override
  String get privacyPinRecoverySubtitle => 'Разрешить сброс забытого PIN через системный PIN, графический ключ, пароль или биометрию Android';

  @override
  String get privacyPinRecoveryUnavailableSubtitle => 'Настройте системную блокировку экрана в Android, чтобы включить восстановление';

  @override
  String get privacyPinLossWarning => 'Если вы забудете PIN при отключённом восстановлении, скрытого обхода или мастер-пароля нет — доступ можно вернуть только сбросом данных приложения.';

  @override
  String get privacyForgotPinAction => 'Забыли PIN? Восстановить через блокировку устройства';

  @override
  String get privacyRecoveryReason => 'Подтвердите системную блокировку Android для сброса PIN Kitsu';

  @override
  String get privacyRecoverySuccess => 'PIN-код обновлён. Все локальные данные сохранены.';

  @override
  String get privacyRecoveryWarningDialogTitle => 'Включить восстановление PIN?';

  @override
  String get privacyRecoveryWarningDialogBody => 'Любой, кто может разблокировать это устройство Android, сможет сбросить PIN-код Kitsu без потери профилей и закладок. Восстановление локального PIN не влияет на зашифрованные бэкапы.';

  @override
  String get privacyHideInRecentsTitle => 'Скрывать экран в списке недавних';

  @override
  String get privacyHideInRecentsSubtitle => 'Перекрывает ленту и просмотрщик защитным экраном при сворачивании';

  @override
  String get backupEncryptTitle => 'Зашифровать резервную копию';

  @override
  String get backupEncryptSubtitle => 'Шифрует весь архив (закладки, настройки, историю, теги и профили) с помощью Argon2id + AES-256-GCM';

  @override
  String get backupIncludeCredentialsTitle => 'Включить логины, пароли и API-ключи';

  @override
  String get backupIncludeCredentialsSubtitle => 'По умолчанию выключено. Перед экспортом требуется подтверждение личности. Рекомендуется включить шифрование.';

  @override
  String get backupPasswordLabel => 'Пароль резервной копии';

  @override
  String get backupPasswordConfirmLabel => 'Повторите пароль резервной копии';

  @override
  String get backupPasswordMismatch => 'Пароли резервной копии не совпадают';

  @override
  String get backupPasswordRequired => 'Введите пароль для шифрования резервной копии';

  @override
  String get backupPasswordWeakWarning => 'Слабый пароль: рекомендуется минимум 10 символов с буквами, цифрами или спецсимволами.';

  @override
  String get backupPasswordUnrecoverableWarning => 'Kitsu не сохраняет этот пароль. При его утрате зашифрованный бэкап невозможно восстановить — системная блокировка Android его не расшифрует.';

  @override
  String get backupCredentialsAuthRequiredTitle => 'Требуется подтверждение личности';

  @override
  String get backupCredentialsAuthReason => 'Подтвердите личность для экспорта сохранённых логинов, паролей и API-ключей';

  @override
  String get backupCredentialsAuthUnavailable => 'Для экспорта учётных данных сначала включите PIN-блокировку Kitsu или системную блокировку экрана Android.';

  @override
  String get backupPlaintextCredentialsTitle => 'Экспортировать учётные данные БЕЗ шифрования?';

  @override
  String get backupPlaintextCredentialsBody => 'Сохранённые пароли, токены и API-ключи будут записаны в ZIP-файл в открытом виде. Любой, кто получит доступ к файлу, сможет их прочитать. Всё равно продолжить?';

  @override
  String get backupPlaintextCredentialsConfirm => 'Экспортировать без шифрования';

  @override
  String get backupDecryptTitle => 'Зашифрованный бэкап Kitsu';

  @override
  String get backupDecryptPrompt => 'Введите пароль, заданный при создании этого бэкапа. Локальный PIN Kitsu и блокировка Android сюда не подходят.';

  @override
  String get backupDecryptAction => 'Расшифровать';

  @override
  String get backupDecryptWrongPassword => 'Неверный пароль или повреждённый зашифрованный бэкап. Попробуйте снова.';

  @override
  String get backupFormatEncrypted => 'Зашифрованный бэкап Kitsu (.kitsu.enc)';

  @override
  String get backupFormatPlainKitsu => 'Бэкап Kitsu (.kitsu.zip)';

  @override
  String get backupFormatBoorusama => 'Бэкап Boorusama';

  @override
  String get backupFileTooLargeError => 'Размер файла бэкапа превышает безопасный лимит.';

  @override
  String get backupUnsupportedParamsError => 'Неподдерживаемые или небезопасные параметры шифрования в заголовке бэкапа.';

  @override
  String get viewerSortingTags => 'Сортирую теги...';

  @override
  String get viewerShowUnsorted => 'Показать без сортировки';

  @override
  String get viewerSiteVerificationNeeded => 'Для полной сортировки тегов нужна проверка сайта';

  @override
  String get viewerVerifySite => 'Пройти проверку';

  @override
  String get viewerVerificationReload => 'Обновить';

  @override
  String get viewerVerificationDone => 'Готово';

  @override
  String get viewerVerificationError => 'Не удалось завершить проверку. Перезагрузите страницу или нажмите «Готово» ещё раз.';

  @override
  String get settingsClearSiteSessions => 'Очистить сеансы проверки сайтов';

  @override
  String get settingsSiteSessionsCleared => 'Сеансы проверки сайтов очищены.';

  @override
  String get settingsSiteSessionsClearError => 'Не удалось очистить сеансы проверки сайтов.';

  @override
  String get profileOriginWarning => 'При смене адреса сайта или API сохранённые данные входа этого профиля будут удалены. Сохранить изменения и войти на новом сайте заново?';

  @override
  String feedProfileValue(Object value) {
    return 'Профиль · $value';
  }

  @override
  String feedServerValue(Object value) {
    return 'Площадка · $value';
  }

  @override
  String feedDefaultValue(Object value) {
    return 'Общие настройки · $value';
  }

  @override
  String feedUseGlobal(Object value) {
    return 'Вернуть общие настройки ($value)';
  }

  @override
  String feedUseSite(Object value) {
    return 'Вернуть настройки площадки ($value)';
  }

  @override
  String feedResetServer(Object value) {
    return 'Сбросить для площадки ($value)';
  }

  @override
  String feedResetServerConfirm(Object value) {
    return 'Вернуть общее значение «$value» для всей площадки? Изменение затронет все профили без своей настройки.';
  }

  @override
  String get feedProfileHint => 'Здесь настройки меняются для текущего профиля.';

  @override
  String get settingOn => 'Вкл.';

  @override
  String get settingOff => 'Выкл.';
}
