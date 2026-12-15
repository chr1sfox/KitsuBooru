import '../../l10n/generated/app_localizations.dart';

/// Formats a byte count into localized human-readable B / KB / MB / GB units.
String formatStorageBytes(int bytes, AppLocalizations l) {
  const kb = 1024;
  const mb = kb * 1024;
  const gb = mb * 1024;
  final safeBytes = bytes < 0 ? 0 : bytes;
  if (safeBytes < kb) {
    return l.settingsBytes(safeBytes);
  }
  String formatUnit(double value) {
    final decimals = value < 10 ? 2 : 1;
    var formatted = value.toStringAsFixed(decimals);
    if (formatted.contains('.')) {
      formatted = formatted
          .replaceFirst(RegExp(r'0+$'), '')
          .replaceFirst(RegExp(r'\.$'), '');
    }
    return formatted;
  }

  if (safeBytes < mb) {
    return l.settingsKilobytes(formatUnit(safeBytes / kb));
  }
  if (safeBytes < gb) {
    return l.settingsMegabytes(formatUnit(safeBytes / mb));
  }
  return l.settingsGigabytes(formatUnit(safeBytes / gb));
}
