import 'package:drift/drift.dart';

import '../models/auth_type.dart';
import '../models/blacklist_scope.dart';
import '../models/booru_api_type.dart';

/// Persists [BooruApiType] as its stable snake_case storage key.
class BooruApiTypeConverter extends TypeConverter<BooruApiType, String> {
  const BooruApiTypeConverter();

  @override
  BooruApiType fromSql(String fromDb) => BooruApiType.fromStorageKey(fromDb);

  @override
  String toSql(BooruApiType value) => value.storageKey;
}

/// Persists [AuthType] as its stable snake_case storage key.
class AuthTypeConverter extends TypeConverter<AuthType, String> {
  const AuthTypeConverter();

  @override
  AuthType fromSql(String fromDb) => AuthType.fromStorageKey(fromDb);

  @override
  String toSql(AuthType value) => value.storageKey;
}

/// Persists [BlacklistScope] as its stable storage key (`global`, `server`,
/// `profile`).
class BlacklistScopeConverter extends TypeConverter<BlacklistScope, String> {
  const BlacklistScopeConverter();

  @override
  BlacklistScope fromSql(String fromDb) =>
      BlacklistScope.fromStorageKey(fromDb);

  @override
  String toSql(BlacklistScope value) => value.storageKey;
}
