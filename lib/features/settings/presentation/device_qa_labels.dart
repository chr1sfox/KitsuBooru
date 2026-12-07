import 'package:flutter/widgets.dart';

/// EN/RU copy kept together until the coordinator syncs the shared ARB files.
/// Getter names are the proposed AppLocalizations keys.
class DeviceQaLabels {
  DeviceQaLabels.of(BuildContext context)
      : _ru = Localizations.localeOf(context).languageCode == 'ru';
  final bool _ru;
  String get settingsNsfwBlur => _ru ? 'Размытие контента 18+' : 'NSFW blur';
  String get settingsNsfwBlurOff => _ru ? 'Выключено' : 'Off';
  String get settingsNsfwBlurExplicit =>
      _ru ? 'Размывать 18+ (Explicit)' : 'Blur 18+ (Explicit)';
  String get settingsNsfwBlurQuestionable => _ru
      ? 'Размывать Questionable и 18+'
      : 'Blur Questionable & 18+';
  String get downloadsChooseFolder =>
      _ru ? 'Выбрать папку на устройстве' : 'Choose folder on device';
  String get downloadsSelectedFolder => _ru ? 'Выбранная папка' : 'Selected folder';
  String get downloadsDefaultFolder =>
      _ru ? 'По умолчанию: MediaStore' : 'Default: MediaStore';
  String get downloadsResetFolder =>
      _ru ? 'Сбросить по умолчанию' : 'Reset to default';
  String get downloadsCustomFolderHint => _ru
      ? 'Файлы сохраняются прямо в выбранную папку, без подпапок.'
      : 'Files are saved directly in the chosen folder, without subfolders.';
  String get downloadsOpenFile => _ru ? 'Открыть файл' : 'Open file';
  String get downloadsCannotOpenFile => _ru
      ? 'Не удалось открыть файл. Проверьте, что он существует и установлено подходящее приложение.'
      : 'Unable to open file. Check that it exists and a compatible app is installed.';
  String get filenameVariables => _ru ? 'Переменные' : 'Variables';
  String get filenameVariablesHint => _ru
      ? 'Нажмите переменную, чтобы вставить её в позицию курсора. Между переменными можно писать свой текст. Отсутствующие теги заменяются пустой строкой.'
      : 'Tap a variable to insert it at the cursor. Add your own text between variables. Missing tags become empty text.';
  String get filenamePresets => _ru ? 'Готовые шаблоны' : 'Quick presets';
  String get filenamePreview => _ru ? 'Пример имени файла' : 'Filename preview';
  String filenameVariableDescription(String token) => switch (token) {
    'site' => _ru ? 'Название сайта' : 'Site name',
    'profile' => _ru ? 'Название профиля' : 'Profile name',
    'id' => _ru ? 'ID поста' : 'Post ID',
    'md5' => _ru ? 'MD5 файла' : 'File MD5',
    'artist' => _ru ? 'Теги автора' : 'Artist tags',
    'character' => _ru ? 'Теги персонажа' : 'Character tags',
    'copyright' => _ru ? 'Теги произведения' : 'Copyright tags',
    'rating' => _ru ? 'Рейтинг контента' : 'Content rating',
    'ext' => _ru ? 'Расширение файла без точки' : 'File extension without dot',
    _ => token,
  };
}
