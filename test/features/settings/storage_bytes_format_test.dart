import 'package:flutter_test/flutter_test.dart';
import 'package:kitsu/app/router/stage5_labels.dart';
import 'package:kitsu/l10n/generated/app_localizations_en.dart';
import 'package:kitsu/l10n/generated/app_localizations_ru.dart';

void main() {
  test('formatStorageBytes formats B, KB, MB, and GB cleanly in EN and RU', () {
    final en = AppLocalizationsEn();
    final ru = AppLocalizationsRu();

    expect(formatStorageBytes(-10, en), '0 B');
    expect(formatStorageBytes(0, en), '0 B');
    expect(formatStorageBytes(512, en), '512 B');
    expect(formatStorageBytes(1024, en), '1 KB');
    expect(formatStorageBytes(1536, en), '1.5 KB');
    expect(formatStorageBytes(4096, en), '4 KB');
    expect(formatStorageBytes(32 * 1024 * 1024, en), '32 MB');
    expect(formatStorageBytes(80 * 1024 * 1024, en), '80 MB');
    expect(formatStorageBytes(160 * 1024 * 1024, en), '160 MB');
    expect(formatStorageBytes(15309209, en), '14.6 MB');
    expect(formatStorageBytes(1342177280, en), '1.25 GB');

    expect(formatStorageBytes(0, ru), '0 Б');
    expect(formatStorageBytes(512, ru), '512 Б');
    expect(formatStorageBytes(4096, ru), '4 КБ');
    expect(formatStorageBytes(80 * 1024 * 1024, ru), '80 МБ');
    expect(formatStorageBytes(15309209, ru), '14.6 МБ');
    expect(formatStorageBytes(1342177280, ru), '1.25 ГБ');

    final labels = settingsLabels(ru);
    expect(labels.formatBytes(80 * 1024 * 1024), '80 МБ');
  });
}
