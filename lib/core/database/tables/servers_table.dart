import 'package:drift/drift.dart';

import '../converters.dart';

/// Booru server/site instances configured locally.
class Servers extends Table {
  IntColumn get id => integer().autoIncrement()();

  TextColumn get name => text()();

  TextColumn get apiType => text().map(const BooruApiTypeConverter())();

  /// Normalized HTTPS base URL (e.g. `https://gelbooru.com`).
  TextColumn get baseUrl => text().unique()();

  TextColumn get apiUrl => text().nullable()();

  /// Non-secret engine-specific configuration encoded as JSON.
  TextColumn get extraConfigJson => text().nullable()();

  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}
