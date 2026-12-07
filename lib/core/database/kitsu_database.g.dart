// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'kitsu_database.dart';

// ignore_for_file: type=lint
class $ServersTable extends Servers with TableInfo<$ServersTable, Server> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ServersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
      'name', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _apiTypeMeta =
      const VerificationMeta('apiType');
  @override
  late final GeneratedColumnWithTypeConverter<BooruApiType, String> apiType =
      GeneratedColumn<String>('api_type', aliasedName, false,
              type: DriftSqlType.string, requiredDuringInsert: true)
          .withConverter<BooruApiType>($ServersTable.$converterapiType);
  static const VerificationMeta _baseUrlMeta =
      const VerificationMeta('baseUrl');
  @override
  late final GeneratedColumn<String> baseUrl = GeneratedColumn<String>(
      'base_url', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: true,
      defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'));
  static const VerificationMeta _apiUrlMeta = const VerificationMeta('apiUrl');
  @override
  late final GeneratedColumn<String> apiUrl = GeneratedColumn<String>(
      'api_url', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _extraConfigJsonMeta =
      const VerificationMeta('extraConfigJson');
  @override
  late final GeneratedColumn<String> extraConfigJson = GeneratedColumn<String>(
      'extra_config_json', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _createdAtMeta =
      const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
      'created_at', aliasedName, false,
      type: DriftSqlType.dateTime,
      requiredDuringInsert: false,
      defaultValue: currentDateAndTime);
  static const VerificationMeta _updatedAtMeta =
      const VerificationMeta('updatedAt');
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
      'updated_at', aliasedName, false,
      type: DriftSqlType.dateTime,
      requiredDuringInsert: false,
      defaultValue: currentDateAndTime);
  @override
  List<GeneratedColumn> get $columns => [
        id,
        name,
        apiType,
        baseUrl,
        apiUrl,
        extraConfigJson,
        createdAt,
        updatedAt
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'servers';
  @override
  VerificationContext validateIntegrity(Insertable<Server> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('name')) {
      context.handle(
          _nameMeta, name.isAcceptableOrUnknown(data['name']!, _nameMeta));
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    context.handle(_apiTypeMeta, const VerificationResult.success());
    if (data.containsKey('base_url')) {
      context.handle(_baseUrlMeta,
          baseUrl.isAcceptableOrUnknown(data['base_url']!, _baseUrlMeta));
    } else if (isInserting) {
      context.missing(_baseUrlMeta);
    }
    if (data.containsKey('api_url')) {
      context.handle(_apiUrlMeta,
          apiUrl.isAcceptableOrUnknown(data['api_url']!, _apiUrlMeta));
    }
    if (data.containsKey('extra_config_json')) {
      context.handle(
          _extraConfigJsonMeta,
          extraConfigJson.isAcceptableOrUnknown(
              data['extra_config_json']!, _extraConfigJsonMeta));
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta,
          createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    }
    if (data.containsKey('updated_at')) {
      context.handle(_updatedAtMeta,
          updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Server map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Server(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      name: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}name'])!,
      apiType: $ServersTable.$converterapiType.fromSql(attachedDatabase
          .typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}api_type'])!),
      baseUrl: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}base_url'])!,
      apiUrl: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}api_url']),
      extraConfigJson: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}extra_config_json']),
      createdAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
      updatedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}updated_at'])!,
    );
  }

  @override
  $ServersTable createAlias(String alias) {
    return $ServersTable(attachedDatabase, alias);
  }

  static TypeConverter<BooruApiType, String> $converterapiType =
      const BooruApiTypeConverter();
}

class Server extends DataClass implements Insertable<Server> {
  final int id;
  final String name;
  final BooruApiType apiType;

  /// Normalized HTTPS base URL (e.g. `https://gelbooru.com`).
  final String baseUrl;
  final String? apiUrl;

  /// Non-secret engine-specific configuration encoded as JSON.
  final String? extraConfigJson;
  final DateTime createdAt;
  final DateTime updatedAt;
  const Server(
      {required this.id,
      required this.name,
      required this.apiType,
      required this.baseUrl,
      this.apiUrl,
      this.extraConfigJson,
      required this.createdAt,
      required this.updatedAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['name'] = Variable<String>(name);
    {
      map['api_type'] =
          Variable<String>($ServersTable.$converterapiType.toSql(apiType));
    }
    map['base_url'] = Variable<String>(baseUrl);
    if (!nullToAbsent || apiUrl != null) {
      map['api_url'] = Variable<String>(apiUrl);
    }
    if (!nullToAbsent || extraConfigJson != null) {
      map['extra_config_json'] = Variable<String>(extraConfigJson);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  ServersCompanion toCompanion(bool nullToAbsent) {
    return ServersCompanion(
      id: Value(id),
      name: Value(name),
      apiType: Value(apiType),
      baseUrl: Value(baseUrl),
      apiUrl:
          apiUrl == null && nullToAbsent ? const Value.absent() : Value(apiUrl),
      extraConfigJson: extraConfigJson == null && nullToAbsent
          ? const Value.absent()
          : Value(extraConfigJson),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory Server.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Server(
      id: serializer.fromJson<int>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      apiType: serializer.fromJson<BooruApiType>(json['apiType']),
      baseUrl: serializer.fromJson<String>(json['baseUrl']),
      apiUrl: serializer.fromJson<String?>(json['apiUrl']),
      extraConfigJson: serializer.fromJson<String?>(json['extraConfigJson']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'name': serializer.toJson<String>(name),
      'apiType': serializer.toJson<BooruApiType>(apiType),
      'baseUrl': serializer.toJson<String>(baseUrl),
      'apiUrl': serializer.toJson<String?>(apiUrl),
      'extraConfigJson': serializer.toJson<String?>(extraConfigJson),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  Server copyWith(
          {int? id,
          String? name,
          BooruApiType? apiType,
          String? baseUrl,
          Value<String?> apiUrl = const Value.absent(),
          Value<String?> extraConfigJson = const Value.absent(),
          DateTime? createdAt,
          DateTime? updatedAt}) =>
      Server(
        id: id ?? this.id,
        name: name ?? this.name,
        apiType: apiType ?? this.apiType,
        baseUrl: baseUrl ?? this.baseUrl,
        apiUrl: apiUrl.present ? apiUrl.value : this.apiUrl,
        extraConfigJson: extraConfigJson.present
            ? extraConfigJson.value
            : this.extraConfigJson,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );
  Server copyWithCompanion(ServersCompanion data) {
    return Server(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      apiType: data.apiType.present ? data.apiType.value : this.apiType,
      baseUrl: data.baseUrl.present ? data.baseUrl.value : this.baseUrl,
      apiUrl: data.apiUrl.present ? data.apiUrl.value : this.apiUrl,
      extraConfigJson: data.extraConfigJson.present
          ? data.extraConfigJson.value
          : this.extraConfigJson,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Server(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('apiType: $apiType, ')
          ..write('baseUrl: $baseUrl, ')
          ..write('apiUrl: $apiUrl, ')
          ..write('extraConfigJson: $extraConfigJson, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, apiType, baseUrl, apiUrl,
      extraConfigJson, createdAt, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Server &&
          other.id == this.id &&
          other.name == this.name &&
          other.apiType == this.apiType &&
          other.baseUrl == this.baseUrl &&
          other.apiUrl == this.apiUrl &&
          other.extraConfigJson == this.extraConfigJson &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class ServersCompanion extends UpdateCompanion<Server> {
  final Value<int> id;
  final Value<String> name;
  final Value<BooruApiType> apiType;
  final Value<String> baseUrl;
  final Value<String?> apiUrl;
  final Value<String?> extraConfigJson;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  const ServersCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.apiType = const Value.absent(),
    this.baseUrl = const Value.absent(),
    this.apiUrl = const Value.absent(),
    this.extraConfigJson = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  ServersCompanion.insert({
    this.id = const Value.absent(),
    required String name,
    required BooruApiType apiType,
    required String baseUrl,
    this.apiUrl = const Value.absent(),
    this.extraConfigJson = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  })  : name = Value(name),
        apiType = Value(apiType),
        baseUrl = Value(baseUrl);
  static Insertable<Server> custom({
    Expression<int>? id,
    Expression<String>? name,
    Expression<String>? apiType,
    Expression<String>? baseUrl,
    Expression<String>? apiUrl,
    Expression<String>? extraConfigJson,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (apiType != null) 'api_type': apiType,
      if (baseUrl != null) 'base_url': baseUrl,
      if (apiUrl != null) 'api_url': apiUrl,
      if (extraConfigJson != null) 'extra_config_json': extraConfigJson,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  ServersCompanion copyWith(
      {Value<int>? id,
      Value<String>? name,
      Value<BooruApiType>? apiType,
      Value<String>? baseUrl,
      Value<String?>? apiUrl,
      Value<String?>? extraConfigJson,
      Value<DateTime>? createdAt,
      Value<DateTime>? updatedAt}) {
    return ServersCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      apiType: apiType ?? this.apiType,
      baseUrl: baseUrl ?? this.baseUrl,
      apiUrl: apiUrl ?? this.apiUrl,
      extraConfigJson: extraConfigJson ?? this.extraConfigJson,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (apiType.present) {
      map['api_type'] = Variable<String>(
          $ServersTable.$converterapiType.toSql(apiType.value));
    }
    if (baseUrl.present) {
      map['base_url'] = Variable<String>(baseUrl.value);
    }
    if (apiUrl.present) {
      map['api_url'] = Variable<String>(apiUrl.value);
    }
    if (extraConfigJson.present) {
      map['extra_config_json'] = Variable<String>(extraConfigJson.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ServersCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('apiType: $apiType, ')
          ..write('baseUrl: $baseUrl, ')
          ..write('apiUrl: $apiUrl, ')
          ..write('extraConfigJson: $extraConfigJson, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

class $ProfilesTable extends Profiles with TableInfo<$ProfilesTable, Profile> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ProfilesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _serverIdMeta =
      const VerificationMeta('serverId');
  @override
  late final GeneratedColumn<int> serverId = GeneratedColumn<int>(
      'server_id', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: true,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES servers (id) ON DELETE CASCADE'));
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
      'name', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _usernameMeta =
      const VerificationMeta('username');
  @override
  late final GeneratedColumn<String> username = GeneratedColumn<String>(
      'username', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _authTypeMeta =
      const VerificationMeta('authType');
  @override
  late final GeneratedColumnWithTypeConverter<AuthType, String> authType =
      GeneratedColumn<String>('auth_type', aliasedName, false,
              type: DriftSqlType.string,
              requiredDuringInsert: false,
              defaultValue: const Constant('anonymous'))
          .withConverter<AuthType>($ProfilesTable.$converterauthType);
  static const VerificationMeta _secureStorageKeyMeta =
      const VerificationMeta('secureStorageKey');
  @override
  late final GeneratedColumn<String> secureStorageKey = GeneratedColumn<String>(
      'secure_storage_key', aliasedName, true,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'));
  static const VerificationMeta _sortOrderMeta =
      const VerificationMeta('sortOrder');
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
      'sort_order', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(0));
  static const VerificationMeta _alwaysIncludeTagsJsonMeta =
      const VerificationMeta('alwaysIncludeTagsJson');
  @override
  late final GeneratedColumn<String> alwaysIncludeTagsJson =
      GeneratedColumn<String>('always_include_tags_json', aliasedName, true,
          type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _customSettingsJsonMeta =
      const VerificationMeta('customSettingsJson');
  @override
  late final GeneratedColumn<String> customSettingsJson =
      GeneratedColumn<String>('custom_settings_json', aliasedName, true,
          type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _sourceProfileIdMeta =
      const VerificationMeta('sourceProfileId');
  @override
  late final GeneratedColumn<int> sourceProfileId = GeneratedColumn<int>(
      'source_profile_id', aliasedName, true,
      type: DriftSqlType.int, requiredDuringInsert: false);
  static const VerificationMeta _createdAtMeta =
      const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
      'created_at', aliasedName, false,
      type: DriftSqlType.dateTime,
      requiredDuringInsert: false,
      defaultValue: currentDateAndTime);
  static const VerificationMeta _updatedAtMeta =
      const VerificationMeta('updatedAt');
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
      'updated_at', aliasedName, false,
      type: DriftSqlType.dateTime,
      requiredDuringInsert: false,
      defaultValue: currentDateAndTime);
  @override
  List<GeneratedColumn> get $columns => [
        id,
        serverId,
        name,
        username,
        authType,
        secureStorageKey,
        sortOrder,
        alwaysIncludeTagsJson,
        customSettingsJson,
        sourceProfileId,
        createdAt,
        updatedAt
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'profiles';
  @override
  VerificationContext validateIntegrity(Insertable<Profile> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('server_id')) {
      context.handle(_serverIdMeta,
          serverId.isAcceptableOrUnknown(data['server_id']!, _serverIdMeta));
    } else if (isInserting) {
      context.missing(_serverIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
          _nameMeta, name.isAcceptableOrUnknown(data['name']!, _nameMeta));
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('username')) {
      context.handle(_usernameMeta,
          username.isAcceptableOrUnknown(data['username']!, _usernameMeta));
    }
    context.handle(_authTypeMeta, const VerificationResult.success());
    if (data.containsKey('secure_storage_key')) {
      context.handle(
          _secureStorageKeyMeta,
          secureStorageKey.isAcceptableOrUnknown(
              data['secure_storage_key']!, _secureStorageKeyMeta));
    }
    if (data.containsKey('sort_order')) {
      context.handle(_sortOrderMeta,
          sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta));
    }
    if (data.containsKey('always_include_tags_json')) {
      context.handle(
          _alwaysIncludeTagsJsonMeta,
          alwaysIncludeTagsJson.isAcceptableOrUnknown(
              data['always_include_tags_json']!, _alwaysIncludeTagsJsonMeta));
    }
    if (data.containsKey('custom_settings_json')) {
      context.handle(
          _customSettingsJsonMeta,
          customSettingsJson.isAcceptableOrUnknown(
              data['custom_settings_json']!, _customSettingsJsonMeta));
    }
    if (data.containsKey('source_profile_id')) {
      context.handle(
          _sourceProfileIdMeta,
          sourceProfileId.isAcceptableOrUnknown(
              data['source_profile_id']!, _sourceProfileIdMeta));
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta,
          createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    }
    if (data.containsKey('updated_at')) {
      context.handle(_updatedAtMeta,
          updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Profile map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Profile(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      serverId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}server_id'])!,
      name: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}name'])!,
      username: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}username']),
      authType: $ProfilesTable.$converterauthType.fromSql(attachedDatabase
          .typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}auth_type'])!),
      secureStorageKey: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}secure_storage_key']),
      sortOrder: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}sort_order'])!,
      alwaysIncludeTagsJson: attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}always_include_tags_json']),
      customSettingsJson: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}custom_settings_json']),
      sourceProfileId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}source_profile_id']),
      createdAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
      updatedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}updated_at'])!,
    );
  }

  @override
  $ProfilesTable createAlias(String alias) {
    return $ProfilesTable(attachedDatabase, alias);
  }

  static TypeConverter<AuthType, String> $converterauthType =
      const AuthTypeConverter();
}

class Profile extends DataClass implements Insertable<Profile> {
  final int id;
  final int serverId;
  final String name;

  /// Non-secret display username (if applicable).
  final String? username;
  final AuthType authType;

  /// Reference key into `SecureCredentialStore`. UNIQUE when non-null.
  final String? secureStorageKey;
  final int sortOrder;
  final String? alwaysIncludeTagsJson;

  /// Non-secret per-profile settings overrides (e.g. ratingFilter, gestures,
  /// listing, non-secret proxy host/port/type/enabled). NEVER stores passwords.
  final String? customSettingsJson;

  /// Original Boorusama profile ID for idempotent re-import mapping.
  final int? sourceProfileId;
  final DateTime createdAt;
  final DateTime updatedAt;
  const Profile(
      {required this.id,
      required this.serverId,
      required this.name,
      this.username,
      required this.authType,
      this.secureStorageKey,
      required this.sortOrder,
      this.alwaysIncludeTagsJson,
      this.customSettingsJson,
      this.sourceProfileId,
      required this.createdAt,
      required this.updatedAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['server_id'] = Variable<int>(serverId);
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || username != null) {
      map['username'] = Variable<String>(username);
    }
    {
      map['auth_type'] =
          Variable<String>($ProfilesTable.$converterauthType.toSql(authType));
    }
    if (!nullToAbsent || secureStorageKey != null) {
      map['secure_storage_key'] = Variable<String>(secureStorageKey);
    }
    map['sort_order'] = Variable<int>(sortOrder);
    if (!nullToAbsent || alwaysIncludeTagsJson != null) {
      map['always_include_tags_json'] = Variable<String>(alwaysIncludeTagsJson);
    }
    if (!nullToAbsent || customSettingsJson != null) {
      map['custom_settings_json'] = Variable<String>(customSettingsJson);
    }
    if (!nullToAbsent || sourceProfileId != null) {
      map['source_profile_id'] = Variable<int>(sourceProfileId);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  ProfilesCompanion toCompanion(bool nullToAbsent) {
    return ProfilesCompanion(
      id: Value(id),
      serverId: Value(serverId),
      name: Value(name),
      username: username == null && nullToAbsent
          ? const Value.absent()
          : Value(username),
      authType: Value(authType),
      secureStorageKey: secureStorageKey == null && nullToAbsent
          ? const Value.absent()
          : Value(secureStorageKey),
      sortOrder: Value(sortOrder),
      alwaysIncludeTagsJson: alwaysIncludeTagsJson == null && nullToAbsent
          ? const Value.absent()
          : Value(alwaysIncludeTagsJson),
      customSettingsJson: customSettingsJson == null && nullToAbsent
          ? const Value.absent()
          : Value(customSettingsJson),
      sourceProfileId: sourceProfileId == null && nullToAbsent
          ? const Value.absent()
          : Value(sourceProfileId),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory Profile.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Profile(
      id: serializer.fromJson<int>(json['id']),
      serverId: serializer.fromJson<int>(json['serverId']),
      name: serializer.fromJson<String>(json['name']),
      username: serializer.fromJson<String?>(json['username']),
      authType: serializer.fromJson<AuthType>(json['authType']),
      secureStorageKey: serializer.fromJson<String?>(json['secureStorageKey']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      alwaysIncludeTagsJson:
          serializer.fromJson<String?>(json['alwaysIncludeTagsJson']),
      customSettingsJson:
          serializer.fromJson<String?>(json['customSettingsJson']),
      sourceProfileId: serializer.fromJson<int?>(json['sourceProfileId']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'serverId': serializer.toJson<int>(serverId),
      'name': serializer.toJson<String>(name),
      'username': serializer.toJson<String?>(username),
      'authType': serializer.toJson<AuthType>(authType),
      'secureStorageKey': serializer.toJson<String?>(secureStorageKey),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'alwaysIncludeTagsJson':
          serializer.toJson<String?>(alwaysIncludeTagsJson),
      'customSettingsJson': serializer.toJson<String?>(customSettingsJson),
      'sourceProfileId': serializer.toJson<int?>(sourceProfileId),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  Profile copyWith(
          {int? id,
          int? serverId,
          String? name,
          Value<String?> username = const Value.absent(),
          AuthType? authType,
          Value<String?> secureStorageKey = const Value.absent(),
          int? sortOrder,
          Value<String?> alwaysIncludeTagsJson = const Value.absent(),
          Value<String?> customSettingsJson = const Value.absent(),
          Value<int?> sourceProfileId = const Value.absent(),
          DateTime? createdAt,
          DateTime? updatedAt}) =>
      Profile(
        id: id ?? this.id,
        serverId: serverId ?? this.serverId,
        name: name ?? this.name,
        username: username.present ? username.value : this.username,
        authType: authType ?? this.authType,
        secureStorageKey: secureStorageKey.present
            ? secureStorageKey.value
            : this.secureStorageKey,
        sortOrder: sortOrder ?? this.sortOrder,
        alwaysIncludeTagsJson: alwaysIncludeTagsJson.present
            ? alwaysIncludeTagsJson.value
            : this.alwaysIncludeTagsJson,
        customSettingsJson: customSettingsJson.present
            ? customSettingsJson.value
            : this.customSettingsJson,
        sourceProfileId: sourceProfileId.present
            ? sourceProfileId.value
            : this.sourceProfileId,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );
  Profile copyWithCompanion(ProfilesCompanion data) {
    return Profile(
      id: data.id.present ? data.id.value : this.id,
      serverId: data.serverId.present ? data.serverId.value : this.serverId,
      name: data.name.present ? data.name.value : this.name,
      username: data.username.present ? data.username.value : this.username,
      authType: data.authType.present ? data.authType.value : this.authType,
      secureStorageKey: data.secureStorageKey.present
          ? data.secureStorageKey.value
          : this.secureStorageKey,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      alwaysIncludeTagsJson: data.alwaysIncludeTagsJson.present
          ? data.alwaysIncludeTagsJson.value
          : this.alwaysIncludeTagsJson,
      customSettingsJson: data.customSettingsJson.present
          ? data.customSettingsJson.value
          : this.customSettingsJson,
      sourceProfileId: data.sourceProfileId.present
          ? data.sourceProfileId.value
          : this.sourceProfileId,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Profile(')
          ..write('id: $id, ')
          ..write('serverId: $serverId, ')
          ..write('name: $name, ')
          ..write('username: $username, ')
          ..write('authType: $authType, ')
          ..write('secureStorageKey: $secureStorageKey, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('alwaysIncludeTagsJson: $alwaysIncludeTagsJson, ')
          ..write('customSettingsJson: $customSettingsJson, ')
          ..write('sourceProfileId: $sourceProfileId, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
      id,
      serverId,
      name,
      username,
      authType,
      secureStorageKey,
      sortOrder,
      alwaysIncludeTagsJson,
      customSettingsJson,
      sourceProfileId,
      createdAt,
      updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Profile &&
          other.id == this.id &&
          other.serverId == this.serverId &&
          other.name == this.name &&
          other.username == this.username &&
          other.authType == this.authType &&
          other.secureStorageKey == this.secureStorageKey &&
          other.sortOrder == this.sortOrder &&
          other.alwaysIncludeTagsJson == this.alwaysIncludeTagsJson &&
          other.customSettingsJson == this.customSettingsJson &&
          other.sourceProfileId == this.sourceProfileId &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class ProfilesCompanion extends UpdateCompanion<Profile> {
  final Value<int> id;
  final Value<int> serverId;
  final Value<String> name;
  final Value<String?> username;
  final Value<AuthType> authType;
  final Value<String?> secureStorageKey;
  final Value<int> sortOrder;
  final Value<String?> alwaysIncludeTagsJson;
  final Value<String?> customSettingsJson;
  final Value<int?> sourceProfileId;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  const ProfilesCompanion({
    this.id = const Value.absent(),
    this.serverId = const Value.absent(),
    this.name = const Value.absent(),
    this.username = const Value.absent(),
    this.authType = const Value.absent(),
    this.secureStorageKey = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.alwaysIncludeTagsJson = const Value.absent(),
    this.customSettingsJson = const Value.absent(),
    this.sourceProfileId = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  ProfilesCompanion.insert({
    this.id = const Value.absent(),
    required int serverId,
    required String name,
    this.username = const Value.absent(),
    this.authType = const Value.absent(),
    this.secureStorageKey = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.alwaysIncludeTagsJson = const Value.absent(),
    this.customSettingsJson = const Value.absent(),
    this.sourceProfileId = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  })  : serverId = Value(serverId),
        name = Value(name);
  static Insertable<Profile> custom({
    Expression<int>? id,
    Expression<int>? serverId,
    Expression<String>? name,
    Expression<String>? username,
    Expression<String>? authType,
    Expression<String>? secureStorageKey,
    Expression<int>? sortOrder,
    Expression<String>? alwaysIncludeTagsJson,
    Expression<String>? customSettingsJson,
    Expression<int>? sourceProfileId,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (serverId != null) 'server_id': serverId,
      if (name != null) 'name': name,
      if (username != null) 'username': username,
      if (authType != null) 'auth_type': authType,
      if (secureStorageKey != null) 'secure_storage_key': secureStorageKey,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (alwaysIncludeTagsJson != null)
        'always_include_tags_json': alwaysIncludeTagsJson,
      if (customSettingsJson != null)
        'custom_settings_json': customSettingsJson,
      if (sourceProfileId != null) 'source_profile_id': sourceProfileId,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  ProfilesCompanion copyWith(
      {Value<int>? id,
      Value<int>? serverId,
      Value<String>? name,
      Value<String?>? username,
      Value<AuthType>? authType,
      Value<String?>? secureStorageKey,
      Value<int>? sortOrder,
      Value<String?>? alwaysIncludeTagsJson,
      Value<String?>? customSettingsJson,
      Value<int?>? sourceProfileId,
      Value<DateTime>? createdAt,
      Value<DateTime>? updatedAt}) {
    return ProfilesCompanion(
      id: id ?? this.id,
      serverId: serverId ?? this.serverId,
      name: name ?? this.name,
      username: username ?? this.username,
      authType: authType ?? this.authType,
      secureStorageKey: secureStorageKey ?? this.secureStorageKey,
      sortOrder: sortOrder ?? this.sortOrder,
      alwaysIncludeTagsJson:
          alwaysIncludeTagsJson ?? this.alwaysIncludeTagsJson,
      customSettingsJson: customSettingsJson ?? this.customSettingsJson,
      sourceProfileId: sourceProfileId ?? this.sourceProfileId,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (serverId.present) {
      map['server_id'] = Variable<int>(serverId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (username.present) {
      map['username'] = Variable<String>(username.value);
    }
    if (authType.present) {
      map['auth_type'] = Variable<String>(
          $ProfilesTable.$converterauthType.toSql(authType.value));
    }
    if (secureStorageKey.present) {
      map['secure_storage_key'] = Variable<String>(secureStorageKey.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (alwaysIncludeTagsJson.present) {
      map['always_include_tags_json'] =
          Variable<String>(alwaysIncludeTagsJson.value);
    }
    if (customSettingsJson.present) {
      map['custom_settings_json'] = Variable<String>(customSettingsJson.value);
    }
    if (sourceProfileId.present) {
      map['source_profile_id'] = Variable<int>(sourceProfileId.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ProfilesCompanion(')
          ..write('id: $id, ')
          ..write('serverId: $serverId, ')
          ..write('name: $name, ')
          ..write('username: $username, ')
          ..write('authType: $authType, ')
          ..write('secureStorageKey: $secureStorageKey, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('alwaysIncludeTagsJson: $alwaysIncludeTagsJson, ')
          ..write('customSettingsJson: $customSettingsJson, ')
          ..write('sourceProfileId: $sourceProfileId, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

class $BookmarksTable extends Bookmarks
    with TableInfo<$BookmarksTable, Bookmark> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $BookmarksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _profileIdMeta =
      const VerificationMeta('profileId');
  @override
  late final GeneratedColumn<int> profileId = GeneratedColumn<int>(
      'profile_id', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: true,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES profiles (id) ON DELETE CASCADE'));
  static const VerificationMeta _postIdMeta = const VerificationMeta('postId');
  @override
  late final GeneratedColumn<String> postId = GeneratedColumn<String>(
      'post_id', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _md5Meta = const VerificationMeta('md5');
  @override
  late final GeneratedColumn<String> md5 = GeneratedColumn<String>(
      'md5', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _sourceUrlMeta =
      const VerificationMeta('sourceUrl');
  @override
  late final GeneratedColumn<String> sourceUrl = GeneratedColumn<String>(
      'source_url', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _realSourceUrlMeta =
      const VerificationMeta('realSourceUrl');
  @override
  late final GeneratedColumn<String> realSourceUrl = GeneratedColumn<String>(
      'real_source_url', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _mediaFormatMeta =
      const VerificationMeta('mediaFormat');
  @override
  late final GeneratedColumn<String> mediaFormat = GeneratedColumn<String>(
      'media_format', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _widthMeta = const VerificationMeta('width');
  @override
  late final GeneratedColumn<double> width = GeneratedColumn<double>(
      'width', aliasedName, true,
      type: DriftSqlType.double, requiredDuringInsert: false);
  static const VerificationMeta _heightMeta = const VerificationMeta('height');
  @override
  late final GeneratedColumn<double> height = GeneratedColumn<double>(
      'height', aliasedName, true,
      type: DriftSqlType.double, requiredDuringInsert: false);
  static const VerificationMeta _tagsJsonMeta =
      const VerificationMeta('tagsJson');
  @override
  late final GeneratedColumn<String> tagsJson = GeneratedColumn<String>(
      'tags_json', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant('[]'));
  static const VerificationMeta _metadataJsonMeta =
      const VerificationMeta('metadataJson');
  @override
  late final GeneratedColumn<String> metadataJson = GeneratedColumn<String>(
      'metadata_json', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _cachedThumbnailUrlMeta =
      const VerificationMeta('cachedThumbnailUrl');
  @override
  late final GeneratedColumn<String> cachedThumbnailUrl =
      GeneratedColumn<String>('cached_thumbnail_url', aliasedName, true,
          type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _cachedSampleUrlMeta =
      const VerificationMeta('cachedSampleUrl');
  @override
  late final GeneratedColumn<String> cachedSampleUrl = GeneratedColumn<String>(
      'cached_sample_url', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _cachedOriginalUrlMeta =
      const VerificationMeta('cachedOriginalUrl');
  @override
  late final GeneratedColumn<String> cachedOriginalUrl =
      GeneratedColumn<String>('cached_original_url', aliasedName, true,
          type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _addedAtMeta =
      const VerificationMeta('addedAt');
  @override
  late final GeneratedColumn<DateTime> addedAt = GeneratedColumn<DateTime>(
      'added_at', aliasedName, false,
      type: DriftSqlType.dateTime,
      requiredDuringInsert: false,
      defaultValue: currentDateAndTime);
  static const VerificationMeta _updatedAtMeta =
      const VerificationMeta('updatedAt');
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
      'updated_at', aliasedName, false,
      type: DriftSqlType.dateTime,
      requiredDuringInsert: false,
      defaultValue: currentDateAndTime);
  @override
  List<GeneratedColumn> get $columns => [
        id,
        profileId,
        postId,
        md5,
        sourceUrl,
        realSourceUrl,
        mediaFormat,
        width,
        height,
        tagsJson,
        metadataJson,
        cachedThumbnailUrl,
        cachedSampleUrl,
        cachedOriginalUrl,
        addedAt,
        updatedAt
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'bookmarks';
  @override
  VerificationContext validateIntegrity(Insertable<Bookmark> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('profile_id')) {
      context.handle(_profileIdMeta,
          profileId.isAcceptableOrUnknown(data['profile_id']!, _profileIdMeta));
    } else if (isInserting) {
      context.missing(_profileIdMeta);
    }
    if (data.containsKey('post_id')) {
      context.handle(_postIdMeta,
          postId.isAcceptableOrUnknown(data['post_id']!, _postIdMeta));
    } else if (isInserting) {
      context.missing(_postIdMeta);
    }
    if (data.containsKey('md5')) {
      context.handle(
          _md5Meta, md5.isAcceptableOrUnknown(data['md5']!, _md5Meta));
    }
    if (data.containsKey('source_url')) {
      context.handle(_sourceUrlMeta,
          sourceUrl.isAcceptableOrUnknown(data['source_url']!, _sourceUrlMeta));
    }
    if (data.containsKey('real_source_url')) {
      context.handle(
          _realSourceUrlMeta,
          realSourceUrl.isAcceptableOrUnknown(
              data['real_source_url']!, _realSourceUrlMeta));
    }
    if (data.containsKey('media_format')) {
      context.handle(
          _mediaFormatMeta,
          mediaFormat.isAcceptableOrUnknown(
              data['media_format']!, _mediaFormatMeta));
    }
    if (data.containsKey('width')) {
      context.handle(
          _widthMeta, width.isAcceptableOrUnknown(data['width']!, _widthMeta));
    }
    if (data.containsKey('height')) {
      context.handle(_heightMeta,
          height.isAcceptableOrUnknown(data['height']!, _heightMeta));
    }
    if (data.containsKey('tags_json')) {
      context.handle(_tagsJsonMeta,
          tagsJson.isAcceptableOrUnknown(data['tags_json']!, _tagsJsonMeta));
    }
    if (data.containsKey('metadata_json')) {
      context.handle(
          _metadataJsonMeta,
          metadataJson.isAcceptableOrUnknown(
              data['metadata_json']!, _metadataJsonMeta));
    }
    if (data.containsKey('cached_thumbnail_url')) {
      context.handle(
          _cachedThumbnailUrlMeta,
          cachedThumbnailUrl.isAcceptableOrUnknown(
              data['cached_thumbnail_url']!, _cachedThumbnailUrlMeta));
    }
    if (data.containsKey('cached_sample_url')) {
      context.handle(
          _cachedSampleUrlMeta,
          cachedSampleUrl.isAcceptableOrUnknown(
              data['cached_sample_url']!, _cachedSampleUrlMeta));
    }
    if (data.containsKey('cached_original_url')) {
      context.handle(
          _cachedOriginalUrlMeta,
          cachedOriginalUrl.isAcceptableOrUnknown(
              data['cached_original_url']!, _cachedOriginalUrlMeta));
    }
    if (data.containsKey('added_at')) {
      context.handle(_addedAtMeta,
          addedAt.isAcceptableOrUnknown(data['added_at']!, _addedAtMeta));
    }
    if (data.containsKey('updated_at')) {
      context.handle(_updatedAtMeta,
          updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
        {profileId, postId},
      ];
  @override
  Bookmark map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Bookmark(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      profileId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}profile_id'])!,
      postId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}post_id'])!,
      md5: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}md5']),
      sourceUrl: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}source_url']),
      realSourceUrl: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}real_source_url']),
      mediaFormat: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}media_format']),
      width: attachedDatabase.typeMapping
          .read(DriftSqlType.double, data['${effectivePrefix}width']),
      height: attachedDatabase.typeMapping
          .read(DriftSqlType.double, data['${effectivePrefix}height']),
      tagsJson: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}tags_json'])!,
      metadataJson: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}metadata_json']),
      cachedThumbnailUrl: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}cached_thumbnail_url']),
      cachedSampleUrl: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}cached_sample_url']),
      cachedOriginalUrl: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}cached_original_url']),
      addedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}added_at'])!,
      updatedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}updated_at'])!,
    );
  }

  @override
  $BookmarksTable createAlias(String alias) {
    return $BookmarksTable(attachedDatabase, alias);
  }
}

class Bookmark extends DataClass implements Insertable<Bookmark> {
  final int id;
  final int profileId;

  /// Post identifier as text (supports numeric IDs, alphanumeric Sankaku hash
  /// IDs, and deterministic `md5:<md5>` fallback).
  final String postId;
  final String? md5;
  final String? sourceUrl;
  final String? realSourceUrl;

  /// Normalized file extension without leading dot (e.g. `png`, `jpg`, `mp4`,
  /// `avif`).
  final String? mediaFormat;
  final double? width;
  final double? height;

  /// JSON array of raw Booru tags.
  final String tagsJson;
  final String? metadataJson;

  /// Cached/ephemeral thumbnail URL (may expire on engines like Sankaku).
  final String? cachedThumbnailUrl;

  /// Cached/ephemeral sample URL (may expire on engines like Sankaku).
  final String? cachedSampleUrl;

  /// Cached/ephemeral original URL (may expire on engines like Sankaku).
  final String? cachedOriginalUrl;
  final DateTime addedAt;
  final DateTime updatedAt;
  const Bookmark(
      {required this.id,
      required this.profileId,
      required this.postId,
      this.md5,
      this.sourceUrl,
      this.realSourceUrl,
      this.mediaFormat,
      this.width,
      this.height,
      required this.tagsJson,
      this.metadataJson,
      this.cachedThumbnailUrl,
      this.cachedSampleUrl,
      this.cachedOriginalUrl,
      required this.addedAt,
      required this.updatedAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['profile_id'] = Variable<int>(profileId);
    map['post_id'] = Variable<String>(postId);
    if (!nullToAbsent || md5 != null) {
      map['md5'] = Variable<String>(md5);
    }
    if (!nullToAbsent || sourceUrl != null) {
      map['source_url'] = Variable<String>(sourceUrl);
    }
    if (!nullToAbsent || realSourceUrl != null) {
      map['real_source_url'] = Variable<String>(realSourceUrl);
    }
    if (!nullToAbsent || mediaFormat != null) {
      map['media_format'] = Variable<String>(mediaFormat);
    }
    if (!nullToAbsent || width != null) {
      map['width'] = Variable<double>(width);
    }
    if (!nullToAbsent || height != null) {
      map['height'] = Variable<double>(height);
    }
    map['tags_json'] = Variable<String>(tagsJson);
    if (!nullToAbsent || metadataJson != null) {
      map['metadata_json'] = Variable<String>(metadataJson);
    }
    if (!nullToAbsent || cachedThumbnailUrl != null) {
      map['cached_thumbnail_url'] = Variable<String>(cachedThumbnailUrl);
    }
    if (!nullToAbsent || cachedSampleUrl != null) {
      map['cached_sample_url'] = Variable<String>(cachedSampleUrl);
    }
    if (!nullToAbsent || cachedOriginalUrl != null) {
      map['cached_original_url'] = Variable<String>(cachedOriginalUrl);
    }
    map['added_at'] = Variable<DateTime>(addedAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  BookmarksCompanion toCompanion(bool nullToAbsent) {
    return BookmarksCompanion(
      id: Value(id),
      profileId: Value(profileId),
      postId: Value(postId),
      md5: md5 == null && nullToAbsent ? const Value.absent() : Value(md5),
      sourceUrl: sourceUrl == null && nullToAbsent
          ? const Value.absent()
          : Value(sourceUrl),
      realSourceUrl: realSourceUrl == null && nullToAbsent
          ? const Value.absent()
          : Value(realSourceUrl),
      mediaFormat: mediaFormat == null && nullToAbsent
          ? const Value.absent()
          : Value(mediaFormat),
      width:
          width == null && nullToAbsent ? const Value.absent() : Value(width),
      height:
          height == null && nullToAbsent ? const Value.absent() : Value(height),
      tagsJson: Value(tagsJson),
      metadataJson: metadataJson == null && nullToAbsent
          ? const Value.absent()
          : Value(metadataJson),
      cachedThumbnailUrl: cachedThumbnailUrl == null && nullToAbsent
          ? const Value.absent()
          : Value(cachedThumbnailUrl),
      cachedSampleUrl: cachedSampleUrl == null && nullToAbsent
          ? const Value.absent()
          : Value(cachedSampleUrl),
      cachedOriginalUrl: cachedOriginalUrl == null && nullToAbsent
          ? const Value.absent()
          : Value(cachedOriginalUrl),
      addedAt: Value(addedAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory Bookmark.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Bookmark(
      id: serializer.fromJson<int>(json['id']),
      profileId: serializer.fromJson<int>(json['profileId']),
      postId: serializer.fromJson<String>(json['postId']),
      md5: serializer.fromJson<String?>(json['md5']),
      sourceUrl: serializer.fromJson<String?>(json['sourceUrl']),
      realSourceUrl: serializer.fromJson<String?>(json['realSourceUrl']),
      mediaFormat: serializer.fromJson<String?>(json['mediaFormat']),
      width: serializer.fromJson<double?>(json['width']),
      height: serializer.fromJson<double?>(json['height']),
      tagsJson: serializer.fromJson<String>(json['tagsJson']),
      metadataJson: serializer.fromJson<String?>(json['metadataJson']),
      cachedThumbnailUrl:
          serializer.fromJson<String?>(json['cachedThumbnailUrl']),
      cachedSampleUrl: serializer.fromJson<String?>(json['cachedSampleUrl']),
      cachedOriginalUrl:
          serializer.fromJson<String?>(json['cachedOriginalUrl']),
      addedAt: serializer.fromJson<DateTime>(json['addedAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'profileId': serializer.toJson<int>(profileId),
      'postId': serializer.toJson<String>(postId),
      'md5': serializer.toJson<String?>(md5),
      'sourceUrl': serializer.toJson<String?>(sourceUrl),
      'realSourceUrl': serializer.toJson<String?>(realSourceUrl),
      'mediaFormat': serializer.toJson<String?>(mediaFormat),
      'width': serializer.toJson<double?>(width),
      'height': serializer.toJson<double?>(height),
      'tagsJson': serializer.toJson<String>(tagsJson),
      'metadataJson': serializer.toJson<String?>(metadataJson),
      'cachedThumbnailUrl': serializer.toJson<String?>(cachedThumbnailUrl),
      'cachedSampleUrl': serializer.toJson<String?>(cachedSampleUrl),
      'cachedOriginalUrl': serializer.toJson<String?>(cachedOriginalUrl),
      'addedAt': serializer.toJson<DateTime>(addedAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  Bookmark copyWith(
          {int? id,
          int? profileId,
          String? postId,
          Value<String?> md5 = const Value.absent(),
          Value<String?> sourceUrl = const Value.absent(),
          Value<String?> realSourceUrl = const Value.absent(),
          Value<String?> mediaFormat = const Value.absent(),
          Value<double?> width = const Value.absent(),
          Value<double?> height = const Value.absent(),
          String? tagsJson,
          Value<String?> metadataJson = const Value.absent(),
          Value<String?> cachedThumbnailUrl = const Value.absent(),
          Value<String?> cachedSampleUrl = const Value.absent(),
          Value<String?> cachedOriginalUrl = const Value.absent(),
          DateTime? addedAt,
          DateTime? updatedAt}) =>
      Bookmark(
        id: id ?? this.id,
        profileId: profileId ?? this.profileId,
        postId: postId ?? this.postId,
        md5: md5.present ? md5.value : this.md5,
        sourceUrl: sourceUrl.present ? sourceUrl.value : this.sourceUrl,
        realSourceUrl:
            realSourceUrl.present ? realSourceUrl.value : this.realSourceUrl,
        mediaFormat: mediaFormat.present ? mediaFormat.value : this.mediaFormat,
        width: width.present ? width.value : this.width,
        height: height.present ? height.value : this.height,
        tagsJson: tagsJson ?? this.tagsJson,
        metadataJson:
            metadataJson.present ? metadataJson.value : this.metadataJson,
        cachedThumbnailUrl: cachedThumbnailUrl.present
            ? cachedThumbnailUrl.value
            : this.cachedThumbnailUrl,
        cachedSampleUrl: cachedSampleUrl.present
            ? cachedSampleUrl.value
            : this.cachedSampleUrl,
        cachedOriginalUrl: cachedOriginalUrl.present
            ? cachedOriginalUrl.value
            : this.cachedOriginalUrl,
        addedAt: addedAt ?? this.addedAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );
  Bookmark copyWithCompanion(BookmarksCompanion data) {
    return Bookmark(
      id: data.id.present ? data.id.value : this.id,
      profileId: data.profileId.present ? data.profileId.value : this.profileId,
      postId: data.postId.present ? data.postId.value : this.postId,
      md5: data.md5.present ? data.md5.value : this.md5,
      sourceUrl: data.sourceUrl.present ? data.sourceUrl.value : this.sourceUrl,
      realSourceUrl: data.realSourceUrl.present
          ? data.realSourceUrl.value
          : this.realSourceUrl,
      mediaFormat:
          data.mediaFormat.present ? data.mediaFormat.value : this.mediaFormat,
      width: data.width.present ? data.width.value : this.width,
      height: data.height.present ? data.height.value : this.height,
      tagsJson: data.tagsJson.present ? data.tagsJson.value : this.tagsJson,
      metadataJson: data.metadataJson.present
          ? data.metadataJson.value
          : this.metadataJson,
      cachedThumbnailUrl: data.cachedThumbnailUrl.present
          ? data.cachedThumbnailUrl.value
          : this.cachedThumbnailUrl,
      cachedSampleUrl: data.cachedSampleUrl.present
          ? data.cachedSampleUrl.value
          : this.cachedSampleUrl,
      cachedOriginalUrl: data.cachedOriginalUrl.present
          ? data.cachedOriginalUrl.value
          : this.cachedOriginalUrl,
      addedAt: data.addedAt.present ? data.addedAt.value : this.addedAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Bookmark(')
          ..write('id: $id, ')
          ..write('profileId: $profileId, ')
          ..write('postId: $postId, ')
          ..write('md5: $md5, ')
          ..write('sourceUrl: $sourceUrl, ')
          ..write('realSourceUrl: $realSourceUrl, ')
          ..write('mediaFormat: $mediaFormat, ')
          ..write('width: $width, ')
          ..write('height: $height, ')
          ..write('tagsJson: $tagsJson, ')
          ..write('metadataJson: $metadataJson, ')
          ..write('cachedThumbnailUrl: $cachedThumbnailUrl, ')
          ..write('cachedSampleUrl: $cachedSampleUrl, ')
          ..write('cachedOriginalUrl: $cachedOriginalUrl, ')
          ..write('addedAt: $addedAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
      id,
      profileId,
      postId,
      md5,
      sourceUrl,
      realSourceUrl,
      mediaFormat,
      width,
      height,
      tagsJson,
      metadataJson,
      cachedThumbnailUrl,
      cachedSampleUrl,
      cachedOriginalUrl,
      addedAt,
      updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Bookmark &&
          other.id == this.id &&
          other.profileId == this.profileId &&
          other.postId == this.postId &&
          other.md5 == this.md5 &&
          other.sourceUrl == this.sourceUrl &&
          other.realSourceUrl == this.realSourceUrl &&
          other.mediaFormat == this.mediaFormat &&
          other.width == this.width &&
          other.height == this.height &&
          other.tagsJson == this.tagsJson &&
          other.metadataJson == this.metadataJson &&
          other.cachedThumbnailUrl == this.cachedThumbnailUrl &&
          other.cachedSampleUrl == this.cachedSampleUrl &&
          other.cachedOriginalUrl == this.cachedOriginalUrl &&
          other.addedAt == this.addedAt &&
          other.updatedAt == this.updatedAt);
}

class BookmarksCompanion extends UpdateCompanion<Bookmark> {
  final Value<int> id;
  final Value<int> profileId;
  final Value<String> postId;
  final Value<String?> md5;
  final Value<String?> sourceUrl;
  final Value<String?> realSourceUrl;
  final Value<String?> mediaFormat;
  final Value<double?> width;
  final Value<double?> height;
  final Value<String> tagsJson;
  final Value<String?> metadataJson;
  final Value<String?> cachedThumbnailUrl;
  final Value<String?> cachedSampleUrl;
  final Value<String?> cachedOriginalUrl;
  final Value<DateTime> addedAt;
  final Value<DateTime> updatedAt;
  const BookmarksCompanion({
    this.id = const Value.absent(),
    this.profileId = const Value.absent(),
    this.postId = const Value.absent(),
    this.md5 = const Value.absent(),
    this.sourceUrl = const Value.absent(),
    this.realSourceUrl = const Value.absent(),
    this.mediaFormat = const Value.absent(),
    this.width = const Value.absent(),
    this.height = const Value.absent(),
    this.tagsJson = const Value.absent(),
    this.metadataJson = const Value.absent(),
    this.cachedThumbnailUrl = const Value.absent(),
    this.cachedSampleUrl = const Value.absent(),
    this.cachedOriginalUrl = const Value.absent(),
    this.addedAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  BookmarksCompanion.insert({
    this.id = const Value.absent(),
    required int profileId,
    required String postId,
    this.md5 = const Value.absent(),
    this.sourceUrl = const Value.absent(),
    this.realSourceUrl = const Value.absent(),
    this.mediaFormat = const Value.absent(),
    this.width = const Value.absent(),
    this.height = const Value.absent(),
    this.tagsJson = const Value.absent(),
    this.metadataJson = const Value.absent(),
    this.cachedThumbnailUrl = const Value.absent(),
    this.cachedSampleUrl = const Value.absent(),
    this.cachedOriginalUrl = const Value.absent(),
    this.addedAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  })  : profileId = Value(profileId),
        postId = Value(postId);
  static Insertable<Bookmark> custom({
    Expression<int>? id,
    Expression<int>? profileId,
    Expression<String>? postId,
    Expression<String>? md5,
    Expression<String>? sourceUrl,
    Expression<String>? realSourceUrl,
    Expression<String>? mediaFormat,
    Expression<double>? width,
    Expression<double>? height,
    Expression<String>? tagsJson,
    Expression<String>? metadataJson,
    Expression<String>? cachedThumbnailUrl,
    Expression<String>? cachedSampleUrl,
    Expression<String>? cachedOriginalUrl,
    Expression<DateTime>? addedAt,
    Expression<DateTime>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (profileId != null) 'profile_id': profileId,
      if (postId != null) 'post_id': postId,
      if (md5 != null) 'md5': md5,
      if (sourceUrl != null) 'source_url': sourceUrl,
      if (realSourceUrl != null) 'real_source_url': realSourceUrl,
      if (mediaFormat != null) 'media_format': mediaFormat,
      if (width != null) 'width': width,
      if (height != null) 'height': height,
      if (tagsJson != null) 'tags_json': tagsJson,
      if (metadataJson != null) 'metadata_json': metadataJson,
      if (cachedThumbnailUrl != null)
        'cached_thumbnail_url': cachedThumbnailUrl,
      if (cachedSampleUrl != null) 'cached_sample_url': cachedSampleUrl,
      if (cachedOriginalUrl != null) 'cached_original_url': cachedOriginalUrl,
      if (addedAt != null) 'added_at': addedAt,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  BookmarksCompanion copyWith(
      {Value<int>? id,
      Value<int>? profileId,
      Value<String>? postId,
      Value<String?>? md5,
      Value<String?>? sourceUrl,
      Value<String?>? realSourceUrl,
      Value<String?>? mediaFormat,
      Value<double?>? width,
      Value<double?>? height,
      Value<String>? tagsJson,
      Value<String?>? metadataJson,
      Value<String?>? cachedThumbnailUrl,
      Value<String?>? cachedSampleUrl,
      Value<String?>? cachedOriginalUrl,
      Value<DateTime>? addedAt,
      Value<DateTime>? updatedAt}) {
    return BookmarksCompanion(
      id: id ?? this.id,
      profileId: profileId ?? this.profileId,
      postId: postId ?? this.postId,
      md5: md5 ?? this.md5,
      sourceUrl: sourceUrl ?? this.sourceUrl,
      realSourceUrl: realSourceUrl ?? this.realSourceUrl,
      mediaFormat: mediaFormat ?? this.mediaFormat,
      width: width ?? this.width,
      height: height ?? this.height,
      tagsJson: tagsJson ?? this.tagsJson,
      metadataJson: metadataJson ?? this.metadataJson,
      cachedThumbnailUrl: cachedThumbnailUrl ?? this.cachedThumbnailUrl,
      cachedSampleUrl: cachedSampleUrl ?? this.cachedSampleUrl,
      cachedOriginalUrl: cachedOriginalUrl ?? this.cachedOriginalUrl,
      addedAt: addedAt ?? this.addedAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (profileId.present) {
      map['profile_id'] = Variable<int>(profileId.value);
    }
    if (postId.present) {
      map['post_id'] = Variable<String>(postId.value);
    }
    if (md5.present) {
      map['md5'] = Variable<String>(md5.value);
    }
    if (sourceUrl.present) {
      map['source_url'] = Variable<String>(sourceUrl.value);
    }
    if (realSourceUrl.present) {
      map['real_source_url'] = Variable<String>(realSourceUrl.value);
    }
    if (mediaFormat.present) {
      map['media_format'] = Variable<String>(mediaFormat.value);
    }
    if (width.present) {
      map['width'] = Variable<double>(width.value);
    }
    if (height.present) {
      map['height'] = Variable<double>(height.value);
    }
    if (tagsJson.present) {
      map['tags_json'] = Variable<String>(tagsJson.value);
    }
    if (metadataJson.present) {
      map['metadata_json'] = Variable<String>(metadataJson.value);
    }
    if (cachedThumbnailUrl.present) {
      map['cached_thumbnail_url'] = Variable<String>(cachedThumbnailUrl.value);
    }
    if (cachedSampleUrl.present) {
      map['cached_sample_url'] = Variable<String>(cachedSampleUrl.value);
    }
    if (cachedOriginalUrl.present) {
      map['cached_original_url'] = Variable<String>(cachedOriginalUrl.value);
    }
    if (addedAt.present) {
      map['added_at'] = Variable<DateTime>(addedAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BookmarksCompanion(')
          ..write('id: $id, ')
          ..write('profileId: $profileId, ')
          ..write('postId: $postId, ')
          ..write('md5: $md5, ')
          ..write('sourceUrl: $sourceUrl, ')
          ..write('realSourceUrl: $realSourceUrl, ')
          ..write('mediaFormat: $mediaFormat, ')
          ..write('width: $width, ')
          ..write('height: $height, ')
          ..write('tagsJson: $tagsJson, ')
          ..write('metadataJson: $metadataJson, ')
          ..write('cachedThumbnailUrl: $cachedThumbnailUrl, ')
          ..write('cachedSampleUrl: $cachedSampleUrl, ')
          ..write('cachedOriginalUrl: $cachedOriginalUrl, ')
          ..write('addedAt: $addedAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

class $BookmarkFoldersTable extends BookmarkFolders
    with TableInfo<$BookmarkFoldersTable, BookmarkFolder> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $BookmarkFoldersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
      'name', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: true,
      defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'));
  static const VerificationMeta _sortOrderMeta =
      const VerificationMeta('sortOrder');
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
      'sort_order', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(0));
  static const VerificationMeta _createdAtMeta =
      const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
      'created_at', aliasedName, false,
      type: DriftSqlType.dateTime,
      requiredDuringInsert: false,
      defaultValue: currentDateAndTime);
  static const VerificationMeta _updatedAtMeta =
      const VerificationMeta('updatedAt');
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
      'updated_at', aliasedName, false,
      type: DriftSqlType.dateTime,
      requiredDuringInsert: false,
      defaultValue: currentDateAndTime);
  @override
  List<GeneratedColumn> get $columns =>
      [id, name, sortOrder, createdAt, updatedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'bookmark_folders';
  @override
  VerificationContext validateIntegrity(Insertable<BookmarkFolder> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('name')) {
      context.handle(
          _nameMeta, name.isAcceptableOrUnknown(data['name']!, _nameMeta));
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('sort_order')) {
      context.handle(_sortOrderMeta,
          sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta));
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta,
          createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    }
    if (data.containsKey('updated_at')) {
      context.handle(_updatedAtMeta,
          updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  BookmarkFolder map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return BookmarkFolder(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      name: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}name'])!,
      sortOrder: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}sort_order'])!,
      createdAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
      updatedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}updated_at'])!,
    );
  }

  @override
  $BookmarkFoldersTable createAlias(String alias) {
    return $BookmarkFoldersTable(attachedDatabase, alias);
  }
}

class BookmarkFolder extends DataClass implements Insertable<BookmarkFolder> {
  final int id;
  final String name;
  final int sortOrder;
  final DateTime createdAt;
  final DateTime updatedAt;
  const BookmarkFolder(
      {required this.id,
      required this.name,
      required this.sortOrder,
      required this.createdAt,
      required this.updatedAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['name'] = Variable<String>(name);
    map['sort_order'] = Variable<int>(sortOrder);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  BookmarkFoldersCompanion toCompanion(bool nullToAbsent) {
    return BookmarkFoldersCompanion(
      id: Value(id),
      name: Value(name),
      sortOrder: Value(sortOrder),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory BookmarkFolder.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return BookmarkFolder(
      id: serializer.fromJson<int>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'name': serializer.toJson<String>(name),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  BookmarkFolder copyWith(
          {int? id,
          String? name,
          int? sortOrder,
          DateTime? createdAt,
          DateTime? updatedAt}) =>
      BookmarkFolder(
        id: id ?? this.id,
        name: name ?? this.name,
        sortOrder: sortOrder ?? this.sortOrder,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );
  BookmarkFolder copyWithCompanion(BookmarkFoldersCompanion data) {
    return BookmarkFolder(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('BookmarkFolder(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, sortOrder, createdAt, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is BookmarkFolder &&
          other.id == this.id &&
          other.name == this.name &&
          other.sortOrder == this.sortOrder &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class BookmarkFoldersCompanion extends UpdateCompanion<BookmarkFolder> {
  final Value<int> id;
  final Value<String> name;
  final Value<int> sortOrder;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  const BookmarkFoldersCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  BookmarkFoldersCompanion.insert({
    this.id = const Value.absent(),
    required String name,
    this.sortOrder = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  }) : name = Value(name);
  static Insertable<BookmarkFolder> custom({
    Expression<int>? id,
    Expression<String>? name,
    Expression<int>? sortOrder,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  BookmarkFoldersCompanion copyWith(
      {Value<int>? id,
      Value<String>? name,
      Value<int>? sortOrder,
      Value<DateTime>? createdAt,
      Value<DateTime>? updatedAt}) {
    return BookmarkFoldersCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BookmarkFoldersCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

class $BookmarkFolderItemsTable extends BookmarkFolderItems
    with TableInfo<$BookmarkFolderItemsTable, BookmarkFolderItem> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $BookmarkFolderItemsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _folderIdMeta =
      const VerificationMeta('folderId');
  @override
  late final GeneratedColumn<int> folderId = GeneratedColumn<int>(
      'folder_id', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: true,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES bookmark_folders (id) ON DELETE CASCADE'));
  static const VerificationMeta _bookmarkIdMeta =
      const VerificationMeta('bookmarkId');
  @override
  late final GeneratedColumn<int> bookmarkId = GeneratedColumn<int>(
      'bookmark_id', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: true,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES bookmarks (id) ON DELETE CASCADE'));
  static const VerificationMeta _addedAtMeta =
      const VerificationMeta('addedAt');
  @override
  late final GeneratedColumn<DateTime> addedAt = GeneratedColumn<DateTime>(
      'added_at', aliasedName, false,
      type: DriftSqlType.dateTime,
      requiredDuringInsert: false,
      defaultValue: currentDateAndTime);
  @override
  List<GeneratedColumn> get $columns => [folderId, bookmarkId, addedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'bookmark_folder_items';
  @override
  VerificationContext validateIntegrity(Insertable<BookmarkFolderItem> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('folder_id')) {
      context.handle(_folderIdMeta,
          folderId.isAcceptableOrUnknown(data['folder_id']!, _folderIdMeta));
    } else if (isInserting) {
      context.missing(_folderIdMeta);
    }
    if (data.containsKey('bookmark_id')) {
      context.handle(
          _bookmarkIdMeta,
          bookmarkId.isAcceptableOrUnknown(
              data['bookmark_id']!, _bookmarkIdMeta));
    } else if (isInserting) {
      context.missing(_bookmarkIdMeta);
    }
    if (data.containsKey('added_at')) {
      context.handle(_addedAtMeta,
          addedAt.isAcceptableOrUnknown(data['added_at']!, _addedAtMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {folderId, bookmarkId};
  @override
  BookmarkFolderItem map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return BookmarkFolderItem(
      folderId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}folder_id'])!,
      bookmarkId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}bookmark_id'])!,
      addedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}added_at'])!,
    );
  }

  @override
  $BookmarkFolderItemsTable createAlias(String alias) {
    return $BookmarkFolderItemsTable(attachedDatabase, alias);
  }
}

class BookmarkFolderItem extends DataClass
    implements Insertable<BookmarkFolderItem> {
  final int folderId;
  final int bookmarkId;
  final DateTime addedAt;
  const BookmarkFolderItem(
      {required this.folderId,
      required this.bookmarkId,
      required this.addedAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['folder_id'] = Variable<int>(folderId);
    map['bookmark_id'] = Variable<int>(bookmarkId);
    map['added_at'] = Variable<DateTime>(addedAt);
    return map;
  }

  BookmarkFolderItemsCompanion toCompanion(bool nullToAbsent) {
    return BookmarkFolderItemsCompanion(
      folderId: Value(folderId),
      bookmarkId: Value(bookmarkId),
      addedAt: Value(addedAt),
    );
  }

  factory BookmarkFolderItem.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return BookmarkFolderItem(
      folderId: serializer.fromJson<int>(json['folderId']),
      bookmarkId: serializer.fromJson<int>(json['bookmarkId']),
      addedAt: serializer.fromJson<DateTime>(json['addedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'folderId': serializer.toJson<int>(folderId),
      'bookmarkId': serializer.toJson<int>(bookmarkId),
      'addedAt': serializer.toJson<DateTime>(addedAt),
    };
  }

  BookmarkFolderItem copyWith(
          {int? folderId, int? bookmarkId, DateTime? addedAt}) =>
      BookmarkFolderItem(
        folderId: folderId ?? this.folderId,
        bookmarkId: bookmarkId ?? this.bookmarkId,
        addedAt: addedAt ?? this.addedAt,
      );
  BookmarkFolderItem copyWithCompanion(BookmarkFolderItemsCompanion data) {
    return BookmarkFolderItem(
      folderId: data.folderId.present ? data.folderId.value : this.folderId,
      bookmarkId:
          data.bookmarkId.present ? data.bookmarkId.value : this.bookmarkId,
      addedAt: data.addedAt.present ? data.addedAt.value : this.addedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('BookmarkFolderItem(')
          ..write('folderId: $folderId, ')
          ..write('bookmarkId: $bookmarkId, ')
          ..write('addedAt: $addedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(folderId, bookmarkId, addedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is BookmarkFolderItem &&
          other.folderId == this.folderId &&
          other.bookmarkId == this.bookmarkId &&
          other.addedAt == this.addedAt);
}

class BookmarkFolderItemsCompanion extends UpdateCompanion<BookmarkFolderItem> {
  final Value<int> folderId;
  final Value<int> bookmarkId;
  final Value<DateTime> addedAt;
  final Value<int> rowid;
  const BookmarkFolderItemsCompanion({
    this.folderId = const Value.absent(),
    this.bookmarkId = const Value.absent(),
    this.addedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  BookmarkFolderItemsCompanion.insert({
    required int folderId,
    required int bookmarkId,
    this.addedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  })  : folderId = Value(folderId),
        bookmarkId = Value(bookmarkId);
  static Insertable<BookmarkFolderItem> custom({
    Expression<int>? folderId,
    Expression<int>? bookmarkId,
    Expression<DateTime>? addedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (folderId != null) 'folder_id': folderId,
      if (bookmarkId != null) 'bookmark_id': bookmarkId,
      if (addedAt != null) 'added_at': addedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  BookmarkFolderItemsCompanion copyWith(
      {Value<int>? folderId,
      Value<int>? bookmarkId,
      Value<DateTime>? addedAt,
      Value<int>? rowid}) {
    return BookmarkFolderItemsCompanion(
      folderId: folderId ?? this.folderId,
      bookmarkId: bookmarkId ?? this.bookmarkId,
      addedAt: addedAt ?? this.addedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (folderId.present) {
      map['folder_id'] = Variable<int>(folderId.value);
    }
    if (bookmarkId.present) {
      map['bookmark_id'] = Variable<int>(bookmarkId.value);
    }
    if (addedAt.present) {
      map['added_at'] = Variable<DateTime>(addedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BookmarkFolderItemsCompanion(')
          ..write('folderId: $folderId, ')
          ..write('bookmarkId: $bookmarkId, ')
          ..write('addedAt: $addedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AppSettingsTable extends AppSettings
    with TableInfo<$AppSettingsTable, AppSetting> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AppSettingsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(1));
  static const VerificationMeta _themeModeMeta =
      const VerificationMeta('themeMode');
  @override
  late final GeneratedColumn<String> themeMode = GeneratedColumn<String>(
      'theme_mode', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant('system'));
  static const VerificationMeta _colorPaletteMeta =
      const VerificationMeta('colorPalette');
  @override
  late final GeneratedColumn<String> colorPalette = GeneratedColumn<String>(
      'color_palette', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant('fox_orange'));
  static const VerificationMeta _activeProfileIdMeta =
      const VerificationMeta('activeProfileId');
  @override
  late final GeneratedColumn<int> activeProfileId = GeneratedColumn<int>(
      'active_profile_id', aliasedName, true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES profiles (id) ON DELETE SET NULL'));
  static const VerificationMeta _activeIconSkinMeta =
      const VerificationMeta('activeIconSkin');
  @override
  late final GeneratedColumn<String> activeIconSkin = GeneratedColumn<String>(
      'active_icon_skin', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant('default'));
  static const VerificationMeta _feedSettingsJsonMeta =
      const VerificationMeta('feedSettingsJson');
  @override
  late final GeneratedColumn<String> feedSettingsJson = GeneratedColumn<String>(
      'feed_settings_json', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant('{}'));
  static const VerificationMeta _viewerSettingsJsonMeta =
      const VerificationMeta('viewerSettingsJson');
  @override
  late final GeneratedColumn<String> viewerSettingsJson =
      GeneratedColumn<String>('viewer_settings_json', aliasedName, false,
          type: DriftSqlType.string,
          requiredDuringInsert: false,
          defaultValue: const Constant('{}'));
  static const VerificationMeta _searchSettingsJsonMeta =
      const VerificationMeta('searchSettingsJson');
  @override
  late final GeneratedColumn<String> searchSettingsJson =
      GeneratedColumn<String>('search_settings_json', aliasedName, false,
          type: DriftSqlType.string,
          requiredDuringInsert: false,
          defaultValue: const Constant('{}'));
  static const VerificationMeta _cacheSettingsJsonMeta =
      const VerificationMeta('cacheSettingsJson');
  @override
  late final GeneratedColumn<String> cacheSettingsJson =
      GeneratedColumn<String>('cache_settings_json', aliasedName, false,
          type: DriftSqlType.string,
          requiredDuringInsert: false,
          defaultValue: const Constant('{}'));
  static const VerificationMeta _downloadSettingsJsonMeta =
      const VerificationMeta('downloadSettingsJson');
  @override
  late final GeneratedColumn<String> downloadSettingsJson =
      GeneratedColumn<String>('download_settings_json', aliasedName, false,
          type: DriftSqlType.string,
          requiredDuringInsert: false,
          defaultValue: const Constant('{}'));
  static const VerificationMeta _localeCodeMeta =
      const VerificationMeta('localeCode');
  @override
  late final GeneratedColumn<String> localeCode = GeneratedColumn<String>(
      'locale_code', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _updatedAtMeta =
      const VerificationMeta('updatedAt');
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
      'updated_at', aliasedName, false,
      type: DriftSqlType.dateTime,
      requiredDuringInsert: false,
      defaultValue: currentDateAndTime);
  @override
  List<GeneratedColumn> get $columns => [
        id,
        themeMode,
        colorPalette,
        activeProfileId,
        activeIconSkin,
        feedSettingsJson,
        viewerSettingsJson,
        searchSettingsJson,
        cacheSettingsJson,
        downloadSettingsJson,
        localeCode,
        updatedAt
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'settings';
  @override
  VerificationContext validateIntegrity(Insertable<AppSetting> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('theme_mode')) {
      context.handle(_themeModeMeta,
          themeMode.isAcceptableOrUnknown(data['theme_mode']!, _themeModeMeta));
    }
    if (data.containsKey('color_palette')) {
      context.handle(
          _colorPaletteMeta,
          colorPalette.isAcceptableOrUnknown(
              data['color_palette']!, _colorPaletteMeta));
    }
    if (data.containsKey('active_profile_id')) {
      context.handle(
          _activeProfileIdMeta,
          activeProfileId.isAcceptableOrUnknown(
              data['active_profile_id']!, _activeProfileIdMeta));
    }
    if (data.containsKey('active_icon_skin')) {
      context.handle(
          _activeIconSkinMeta,
          activeIconSkin.isAcceptableOrUnknown(
              data['active_icon_skin']!, _activeIconSkinMeta));
    }
    if (data.containsKey('feed_settings_json')) {
      context.handle(
          _feedSettingsJsonMeta,
          feedSettingsJson.isAcceptableOrUnknown(
              data['feed_settings_json']!, _feedSettingsJsonMeta));
    }
    if (data.containsKey('viewer_settings_json')) {
      context.handle(
          _viewerSettingsJsonMeta,
          viewerSettingsJson.isAcceptableOrUnknown(
              data['viewer_settings_json']!, _viewerSettingsJsonMeta));
    }
    if (data.containsKey('search_settings_json')) {
      context.handle(
          _searchSettingsJsonMeta,
          searchSettingsJson.isAcceptableOrUnknown(
              data['search_settings_json']!, _searchSettingsJsonMeta));
    }
    if (data.containsKey('cache_settings_json')) {
      context.handle(
          _cacheSettingsJsonMeta,
          cacheSettingsJson.isAcceptableOrUnknown(
              data['cache_settings_json']!, _cacheSettingsJsonMeta));
    }
    if (data.containsKey('download_settings_json')) {
      context.handle(
          _downloadSettingsJsonMeta,
          downloadSettingsJson.isAcceptableOrUnknown(
              data['download_settings_json']!, _downloadSettingsJsonMeta));
    }
    if (data.containsKey('locale_code')) {
      context.handle(
          _localeCodeMeta,
          localeCode.isAcceptableOrUnknown(
              data['locale_code']!, _localeCodeMeta));
    }
    if (data.containsKey('updated_at')) {
      context.handle(_updatedAtMeta,
          updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AppSetting map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AppSetting(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      themeMode: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}theme_mode'])!,
      colorPalette: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}color_palette'])!,
      activeProfileId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}active_profile_id']),
      activeIconSkin: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}active_icon_skin'])!,
      feedSettingsJson: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}feed_settings_json'])!,
      viewerSettingsJson: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}viewer_settings_json'])!,
      searchSettingsJson: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}search_settings_json'])!,
      cacheSettingsJson: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}cache_settings_json'])!,
      downloadSettingsJson: attachedDatabase.typeMapping.read(
          DriftSqlType.string,
          data['${effectivePrefix}download_settings_json'])!,
      localeCode: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}locale_code']),
      updatedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}updated_at'])!,
    );
  }

  @override
  $AppSettingsTable createAlias(String alias) {
    return $AppSettingsTable(attachedDatabase, alias);
  }
}

class AppSetting extends DataClass implements Insertable<AppSetting> {
  final int id;

  /// Theme mode: `system`, `light`, `dark`, or `amoled`.
  final String themeMode;
  final String colorPalette;
  final int? activeProfileId;

  /// Reserved for future Android `activity-alias` icon skin switching.
  final String activeIconSkin;
  final String feedSettingsJson;
  final String viewerSettingsJson;
  final String searchSettingsJson;
  final String cacheSettingsJson;
  final String downloadSettingsJson;

  /// User-selected locale override (`en`, `ru`), or null for system locale.
  final String? localeCode;
  final DateTime updatedAt;
  const AppSetting(
      {required this.id,
      required this.themeMode,
      required this.colorPalette,
      this.activeProfileId,
      required this.activeIconSkin,
      required this.feedSettingsJson,
      required this.viewerSettingsJson,
      required this.searchSettingsJson,
      required this.cacheSettingsJson,
      required this.downloadSettingsJson,
      this.localeCode,
      required this.updatedAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['theme_mode'] = Variable<String>(themeMode);
    map['color_palette'] = Variable<String>(colorPalette);
    if (!nullToAbsent || activeProfileId != null) {
      map['active_profile_id'] = Variable<int>(activeProfileId);
    }
    map['active_icon_skin'] = Variable<String>(activeIconSkin);
    map['feed_settings_json'] = Variable<String>(feedSettingsJson);
    map['viewer_settings_json'] = Variable<String>(viewerSettingsJson);
    map['search_settings_json'] = Variable<String>(searchSettingsJson);
    map['cache_settings_json'] = Variable<String>(cacheSettingsJson);
    map['download_settings_json'] = Variable<String>(downloadSettingsJson);
    if (!nullToAbsent || localeCode != null) {
      map['locale_code'] = Variable<String>(localeCode);
    }
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  AppSettingsCompanion toCompanion(bool nullToAbsent) {
    return AppSettingsCompanion(
      id: Value(id),
      themeMode: Value(themeMode),
      colorPalette: Value(colorPalette),
      activeProfileId: activeProfileId == null && nullToAbsent
          ? const Value.absent()
          : Value(activeProfileId),
      activeIconSkin: Value(activeIconSkin),
      feedSettingsJson: Value(feedSettingsJson),
      viewerSettingsJson: Value(viewerSettingsJson),
      searchSettingsJson: Value(searchSettingsJson),
      cacheSettingsJson: Value(cacheSettingsJson),
      downloadSettingsJson: Value(downloadSettingsJson),
      localeCode: localeCode == null && nullToAbsent
          ? const Value.absent()
          : Value(localeCode),
      updatedAt: Value(updatedAt),
    );
  }

  factory AppSetting.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AppSetting(
      id: serializer.fromJson<int>(json['id']),
      themeMode: serializer.fromJson<String>(json['themeMode']),
      colorPalette: serializer.fromJson<String>(json['colorPalette']),
      activeProfileId: serializer.fromJson<int?>(json['activeProfileId']),
      activeIconSkin: serializer.fromJson<String>(json['activeIconSkin']),
      feedSettingsJson: serializer.fromJson<String>(json['feedSettingsJson']),
      viewerSettingsJson:
          serializer.fromJson<String>(json['viewerSettingsJson']),
      searchSettingsJson:
          serializer.fromJson<String>(json['searchSettingsJson']),
      cacheSettingsJson: serializer.fromJson<String>(json['cacheSettingsJson']),
      downloadSettingsJson:
          serializer.fromJson<String>(json['downloadSettingsJson']),
      localeCode: serializer.fromJson<String?>(json['localeCode']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'themeMode': serializer.toJson<String>(themeMode),
      'colorPalette': serializer.toJson<String>(colorPalette),
      'activeProfileId': serializer.toJson<int?>(activeProfileId),
      'activeIconSkin': serializer.toJson<String>(activeIconSkin),
      'feedSettingsJson': serializer.toJson<String>(feedSettingsJson),
      'viewerSettingsJson': serializer.toJson<String>(viewerSettingsJson),
      'searchSettingsJson': serializer.toJson<String>(searchSettingsJson),
      'cacheSettingsJson': serializer.toJson<String>(cacheSettingsJson),
      'downloadSettingsJson': serializer.toJson<String>(downloadSettingsJson),
      'localeCode': serializer.toJson<String?>(localeCode),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  AppSetting copyWith(
          {int? id,
          String? themeMode,
          String? colorPalette,
          Value<int?> activeProfileId = const Value.absent(),
          String? activeIconSkin,
          String? feedSettingsJson,
          String? viewerSettingsJson,
          String? searchSettingsJson,
          String? cacheSettingsJson,
          String? downloadSettingsJson,
          Value<String?> localeCode = const Value.absent(),
          DateTime? updatedAt}) =>
      AppSetting(
        id: id ?? this.id,
        themeMode: themeMode ?? this.themeMode,
        colorPalette: colorPalette ?? this.colorPalette,
        activeProfileId: activeProfileId.present
            ? activeProfileId.value
            : this.activeProfileId,
        activeIconSkin: activeIconSkin ?? this.activeIconSkin,
        feedSettingsJson: feedSettingsJson ?? this.feedSettingsJson,
        viewerSettingsJson: viewerSettingsJson ?? this.viewerSettingsJson,
        searchSettingsJson: searchSettingsJson ?? this.searchSettingsJson,
        cacheSettingsJson: cacheSettingsJson ?? this.cacheSettingsJson,
        downloadSettingsJson: downloadSettingsJson ?? this.downloadSettingsJson,
        localeCode: localeCode.present ? localeCode.value : this.localeCode,
        updatedAt: updatedAt ?? this.updatedAt,
      );
  AppSetting copyWithCompanion(AppSettingsCompanion data) {
    return AppSetting(
      id: data.id.present ? data.id.value : this.id,
      themeMode: data.themeMode.present ? data.themeMode.value : this.themeMode,
      colorPalette: data.colorPalette.present
          ? data.colorPalette.value
          : this.colorPalette,
      activeProfileId: data.activeProfileId.present
          ? data.activeProfileId.value
          : this.activeProfileId,
      activeIconSkin: data.activeIconSkin.present
          ? data.activeIconSkin.value
          : this.activeIconSkin,
      feedSettingsJson: data.feedSettingsJson.present
          ? data.feedSettingsJson.value
          : this.feedSettingsJson,
      viewerSettingsJson: data.viewerSettingsJson.present
          ? data.viewerSettingsJson.value
          : this.viewerSettingsJson,
      searchSettingsJson: data.searchSettingsJson.present
          ? data.searchSettingsJson.value
          : this.searchSettingsJson,
      cacheSettingsJson: data.cacheSettingsJson.present
          ? data.cacheSettingsJson.value
          : this.cacheSettingsJson,
      downloadSettingsJson: data.downloadSettingsJson.present
          ? data.downloadSettingsJson.value
          : this.downloadSettingsJson,
      localeCode:
          data.localeCode.present ? data.localeCode.value : this.localeCode,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AppSetting(')
          ..write('id: $id, ')
          ..write('themeMode: $themeMode, ')
          ..write('colorPalette: $colorPalette, ')
          ..write('activeProfileId: $activeProfileId, ')
          ..write('activeIconSkin: $activeIconSkin, ')
          ..write('feedSettingsJson: $feedSettingsJson, ')
          ..write('viewerSettingsJson: $viewerSettingsJson, ')
          ..write('searchSettingsJson: $searchSettingsJson, ')
          ..write('cacheSettingsJson: $cacheSettingsJson, ')
          ..write('downloadSettingsJson: $downloadSettingsJson, ')
          ..write('localeCode: $localeCode, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
      id,
      themeMode,
      colorPalette,
      activeProfileId,
      activeIconSkin,
      feedSettingsJson,
      viewerSettingsJson,
      searchSettingsJson,
      cacheSettingsJson,
      downloadSettingsJson,
      localeCode,
      updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AppSetting &&
          other.id == this.id &&
          other.themeMode == this.themeMode &&
          other.colorPalette == this.colorPalette &&
          other.activeProfileId == this.activeProfileId &&
          other.activeIconSkin == this.activeIconSkin &&
          other.feedSettingsJson == this.feedSettingsJson &&
          other.viewerSettingsJson == this.viewerSettingsJson &&
          other.searchSettingsJson == this.searchSettingsJson &&
          other.cacheSettingsJson == this.cacheSettingsJson &&
          other.downloadSettingsJson == this.downloadSettingsJson &&
          other.localeCode == this.localeCode &&
          other.updatedAt == this.updatedAt);
}

class AppSettingsCompanion extends UpdateCompanion<AppSetting> {
  final Value<int> id;
  final Value<String> themeMode;
  final Value<String> colorPalette;
  final Value<int?> activeProfileId;
  final Value<String> activeIconSkin;
  final Value<String> feedSettingsJson;
  final Value<String> viewerSettingsJson;
  final Value<String> searchSettingsJson;
  final Value<String> cacheSettingsJson;
  final Value<String> downloadSettingsJson;
  final Value<String?> localeCode;
  final Value<DateTime> updatedAt;
  const AppSettingsCompanion({
    this.id = const Value.absent(),
    this.themeMode = const Value.absent(),
    this.colorPalette = const Value.absent(),
    this.activeProfileId = const Value.absent(),
    this.activeIconSkin = const Value.absent(),
    this.feedSettingsJson = const Value.absent(),
    this.viewerSettingsJson = const Value.absent(),
    this.searchSettingsJson = const Value.absent(),
    this.cacheSettingsJson = const Value.absent(),
    this.downloadSettingsJson = const Value.absent(),
    this.localeCode = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  AppSettingsCompanion.insert({
    this.id = const Value.absent(),
    this.themeMode = const Value.absent(),
    this.colorPalette = const Value.absent(),
    this.activeProfileId = const Value.absent(),
    this.activeIconSkin = const Value.absent(),
    this.feedSettingsJson = const Value.absent(),
    this.viewerSettingsJson = const Value.absent(),
    this.searchSettingsJson = const Value.absent(),
    this.cacheSettingsJson = const Value.absent(),
    this.downloadSettingsJson = const Value.absent(),
    this.localeCode = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  static Insertable<AppSetting> custom({
    Expression<int>? id,
    Expression<String>? themeMode,
    Expression<String>? colorPalette,
    Expression<int>? activeProfileId,
    Expression<String>? activeIconSkin,
    Expression<String>? feedSettingsJson,
    Expression<String>? viewerSettingsJson,
    Expression<String>? searchSettingsJson,
    Expression<String>? cacheSettingsJson,
    Expression<String>? downloadSettingsJson,
    Expression<String>? localeCode,
    Expression<DateTime>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (themeMode != null) 'theme_mode': themeMode,
      if (colorPalette != null) 'color_palette': colorPalette,
      if (activeProfileId != null) 'active_profile_id': activeProfileId,
      if (activeIconSkin != null) 'active_icon_skin': activeIconSkin,
      if (feedSettingsJson != null) 'feed_settings_json': feedSettingsJson,
      if (viewerSettingsJson != null)
        'viewer_settings_json': viewerSettingsJson,
      if (searchSettingsJson != null)
        'search_settings_json': searchSettingsJson,
      if (cacheSettingsJson != null) 'cache_settings_json': cacheSettingsJson,
      if (downloadSettingsJson != null)
        'download_settings_json': downloadSettingsJson,
      if (localeCode != null) 'locale_code': localeCode,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  AppSettingsCompanion copyWith(
      {Value<int>? id,
      Value<String>? themeMode,
      Value<String>? colorPalette,
      Value<int?>? activeProfileId,
      Value<String>? activeIconSkin,
      Value<String>? feedSettingsJson,
      Value<String>? viewerSettingsJson,
      Value<String>? searchSettingsJson,
      Value<String>? cacheSettingsJson,
      Value<String>? downloadSettingsJson,
      Value<String?>? localeCode,
      Value<DateTime>? updatedAt}) {
    return AppSettingsCompanion(
      id: id ?? this.id,
      themeMode: themeMode ?? this.themeMode,
      colorPalette: colorPalette ?? this.colorPalette,
      activeProfileId: activeProfileId ?? this.activeProfileId,
      activeIconSkin: activeIconSkin ?? this.activeIconSkin,
      feedSettingsJson: feedSettingsJson ?? this.feedSettingsJson,
      viewerSettingsJson: viewerSettingsJson ?? this.viewerSettingsJson,
      searchSettingsJson: searchSettingsJson ?? this.searchSettingsJson,
      cacheSettingsJson: cacheSettingsJson ?? this.cacheSettingsJson,
      downloadSettingsJson: downloadSettingsJson ?? this.downloadSettingsJson,
      localeCode: localeCode ?? this.localeCode,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (themeMode.present) {
      map['theme_mode'] = Variable<String>(themeMode.value);
    }
    if (colorPalette.present) {
      map['color_palette'] = Variable<String>(colorPalette.value);
    }
    if (activeProfileId.present) {
      map['active_profile_id'] = Variable<int>(activeProfileId.value);
    }
    if (activeIconSkin.present) {
      map['active_icon_skin'] = Variable<String>(activeIconSkin.value);
    }
    if (feedSettingsJson.present) {
      map['feed_settings_json'] = Variable<String>(feedSettingsJson.value);
    }
    if (viewerSettingsJson.present) {
      map['viewer_settings_json'] = Variable<String>(viewerSettingsJson.value);
    }
    if (searchSettingsJson.present) {
      map['search_settings_json'] = Variable<String>(searchSettingsJson.value);
    }
    if (cacheSettingsJson.present) {
      map['cache_settings_json'] = Variable<String>(cacheSettingsJson.value);
    }
    if (downloadSettingsJson.present) {
      map['download_settings_json'] =
          Variable<String>(downloadSettingsJson.value);
    }
    if (localeCode.present) {
      map['locale_code'] = Variable<String>(localeCode.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AppSettingsCompanion(')
          ..write('id: $id, ')
          ..write('themeMode: $themeMode, ')
          ..write('colorPalette: $colorPalette, ')
          ..write('activeProfileId: $activeProfileId, ')
          ..write('activeIconSkin: $activeIconSkin, ')
          ..write('feedSettingsJson: $feedSettingsJson, ')
          ..write('viewerSettingsJson: $viewerSettingsJson, ')
          ..write('searchSettingsJson: $searchSettingsJson, ')
          ..write('cacheSettingsJson: $cacheSettingsJson, ')
          ..write('downloadSettingsJson: $downloadSettingsJson, ')
          ..write('localeCode: $localeCode, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

class $BlacklistsTable extends Blacklists
    with TableInfo<$BlacklistsTable, Blacklist> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $BlacklistsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _scopeMeta = const VerificationMeta('scope');
  @override
  late final GeneratedColumnWithTypeConverter<BlacklistScope, String> scope =
      GeneratedColumn<String>('scope', aliasedName, false,
              type: DriftSqlType.string, requiredDuringInsert: true)
          .withConverter<BlacklistScope>($BlacklistsTable.$converterscope);
  static const VerificationMeta _serverIdMeta =
      const VerificationMeta('serverId');
  @override
  late final GeneratedColumn<int> serverId = GeneratedColumn<int>(
      'server_id', aliasedName, true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES servers (id) ON DELETE CASCADE'));
  static const VerificationMeta _profileIdMeta =
      const VerificationMeta('profileId');
  @override
  late final GeneratedColumn<int> profileId = GeneratedColumn<int>(
      'profile_id', aliasedName, true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES profiles (id) ON DELETE CASCADE'));
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
      'name', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _isEnabledMeta =
      const VerificationMeta('isEnabled');
  @override
  late final GeneratedColumn<bool> isEnabled = GeneratedColumn<bool>(
      'is_enabled', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('CHECK ("is_enabled" IN (0, 1))'),
      defaultValue: const Constant(true));
  static const VerificationMeta _combinationModeMeta =
      const VerificationMeta('combinationMode');
  @override
  late final GeneratedColumn<String> combinationMode = GeneratedColumn<String>(
      'combination_mode', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant('merge'));
  static const VerificationMeta _createdAtMeta =
      const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
      'created_at', aliasedName, false,
      type: DriftSqlType.dateTime,
      requiredDuringInsert: false,
      defaultValue: currentDateAndTime);
  static const VerificationMeta _updatedAtMeta =
      const VerificationMeta('updatedAt');
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
      'updated_at', aliasedName, false,
      type: DriftSqlType.dateTime,
      requiredDuringInsert: false,
      defaultValue: currentDateAndTime);
  @override
  List<GeneratedColumn> get $columns => [
        id,
        scope,
        serverId,
        profileId,
        name,
        isEnabled,
        combinationMode,
        createdAt,
        updatedAt
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'blacklists';
  @override
  VerificationContext validateIntegrity(Insertable<Blacklist> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    context.handle(_scopeMeta, const VerificationResult.success());
    if (data.containsKey('server_id')) {
      context.handle(_serverIdMeta,
          serverId.isAcceptableOrUnknown(data['server_id']!, _serverIdMeta));
    }
    if (data.containsKey('profile_id')) {
      context.handle(_profileIdMeta,
          profileId.isAcceptableOrUnknown(data['profile_id']!, _profileIdMeta));
    }
    if (data.containsKey('name')) {
      context.handle(
          _nameMeta, name.isAcceptableOrUnknown(data['name']!, _nameMeta));
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('is_enabled')) {
      context.handle(_isEnabledMeta,
          isEnabled.isAcceptableOrUnknown(data['is_enabled']!, _isEnabledMeta));
    }
    if (data.containsKey('combination_mode')) {
      context.handle(
          _combinationModeMeta,
          combinationMode.isAcceptableOrUnknown(
              data['combination_mode']!, _combinationModeMeta));
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta,
          createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    }
    if (data.containsKey('updated_at')) {
      context.handle(_updatedAtMeta,
          updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Blacklist map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Blacklist(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      scope: $BlacklistsTable.$converterscope.fromSql(attachedDatabase
          .typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}scope'])!),
      serverId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}server_id']),
      profileId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}profile_id']),
      name: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}name'])!,
      isEnabled: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}is_enabled'])!,
      combinationMode: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}combination_mode'])!,
      createdAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
      updatedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}updated_at'])!,
    );
  }

  @override
  $BlacklistsTable createAlias(String alias) {
    return $BlacklistsTable(attachedDatabase, alias);
  }

  static TypeConverter<BlacklistScope, String> $converterscope =
      const BlacklistScopeConverter();
}

class Blacklist extends DataClass implements Insertable<Blacklist> {
  final int id;
  final BlacklistScope scope;
  final int? serverId;
  final int? profileId;
  final String name;
  final bool isEnabled;

  /// How this blacklist combines with parent levels (`merge` or `replace`).
  final String combinationMode;
  final DateTime createdAt;
  final DateTime updatedAt;
  const Blacklist(
      {required this.id,
      required this.scope,
      this.serverId,
      this.profileId,
      required this.name,
      required this.isEnabled,
      required this.combinationMode,
      required this.createdAt,
      required this.updatedAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    {
      map['scope'] =
          Variable<String>($BlacklistsTable.$converterscope.toSql(scope));
    }
    if (!nullToAbsent || serverId != null) {
      map['server_id'] = Variable<int>(serverId);
    }
    if (!nullToAbsent || profileId != null) {
      map['profile_id'] = Variable<int>(profileId);
    }
    map['name'] = Variable<String>(name);
    map['is_enabled'] = Variable<bool>(isEnabled);
    map['combination_mode'] = Variable<String>(combinationMode);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  BlacklistsCompanion toCompanion(bool nullToAbsent) {
    return BlacklistsCompanion(
      id: Value(id),
      scope: Value(scope),
      serverId: serverId == null && nullToAbsent
          ? const Value.absent()
          : Value(serverId),
      profileId: profileId == null && nullToAbsent
          ? const Value.absent()
          : Value(profileId),
      name: Value(name),
      isEnabled: Value(isEnabled),
      combinationMode: Value(combinationMode),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory Blacklist.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Blacklist(
      id: serializer.fromJson<int>(json['id']),
      scope: serializer.fromJson<BlacklistScope>(json['scope']),
      serverId: serializer.fromJson<int?>(json['serverId']),
      profileId: serializer.fromJson<int?>(json['profileId']),
      name: serializer.fromJson<String>(json['name']),
      isEnabled: serializer.fromJson<bool>(json['isEnabled']),
      combinationMode: serializer.fromJson<String>(json['combinationMode']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'scope': serializer.toJson<BlacklistScope>(scope),
      'serverId': serializer.toJson<int?>(serverId),
      'profileId': serializer.toJson<int?>(profileId),
      'name': serializer.toJson<String>(name),
      'isEnabled': serializer.toJson<bool>(isEnabled),
      'combinationMode': serializer.toJson<String>(combinationMode),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  Blacklist copyWith(
          {int? id,
          BlacklistScope? scope,
          Value<int?> serverId = const Value.absent(),
          Value<int?> profileId = const Value.absent(),
          String? name,
          bool? isEnabled,
          String? combinationMode,
          DateTime? createdAt,
          DateTime? updatedAt}) =>
      Blacklist(
        id: id ?? this.id,
        scope: scope ?? this.scope,
        serverId: serverId.present ? serverId.value : this.serverId,
        profileId: profileId.present ? profileId.value : this.profileId,
        name: name ?? this.name,
        isEnabled: isEnabled ?? this.isEnabled,
        combinationMode: combinationMode ?? this.combinationMode,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );
  Blacklist copyWithCompanion(BlacklistsCompanion data) {
    return Blacklist(
      id: data.id.present ? data.id.value : this.id,
      scope: data.scope.present ? data.scope.value : this.scope,
      serverId: data.serverId.present ? data.serverId.value : this.serverId,
      profileId: data.profileId.present ? data.profileId.value : this.profileId,
      name: data.name.present ? data.name.value : this.name,
      isEnabled: data.isEnabled.present ? data.isEnabled.value : this.isEnabled,
      combinationMode: data.combinationMode.present
          ? data.combinationMode.value
          : this.combinationMode,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Blacklist(')
          ..write('id: $id, ')
          ..write('scope: $scope, ')
          ..write('serverId: $serverId, ')
          ..write('profileId: $profileId, ')
          ..write('name: $name, ')
          ..write('isEnabled: $isEnabled, ')
          ..write('combinationMode: $combinationMode, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, scope, serverId, profileId, name,
      isEnabled, combinationMode, createdAt, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Blacklist &&
          other.id == this.id &&
          other.scope == this.scope &&
          other.serverId == this.serverId &&
          other.profileId == this.profileId &&
          other.name == this.name &&
          other.isEnabled == this.isEnabled &&
          other.combinationMode == this.combinationMode &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class BlacklistsCompanion extends UpdateCompanion<Blacklist> {
  final Value<int> id;
  final Value<BlacklistScope> scope;
  final Value<int?> serverId;
  final Value<int?> profileId;
  final Value<String> name;
  final Value<bool> isEnabled;
  final Value<String> combinationMode;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  const BlacklistsCompanion({
    this.id = const Value.absent(),
    this.scope = const Value.absent(),
    this.serverId = const Value.absent(),
    this.profileId = const Value.absent(),
    this.name = const Value.absent(),
    this.isEnabled = const Value.absent(),
    this.combinationMode = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  BlacklistsCompanion.insert({
    this.id = const Value.absent(),
    required BlacklistScope scope,
    this.serverId = const Value.absent(),
    this.profileId = const Value.absent(),
    required String name,
    this.isEnabled = const Value.absent(),
    this.combinationMode = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  })  : scope = Value(scope),
        name = Value(name);
  static Insertable<Blacklist> custom({
    Expression<int>? id,
    Expression<String>? scope,
    Expression<int>? serverId,
    Expression<int>? profileId,
    Expression<String>? name,
    Expression<bool>? isEnabled,
    Expression<String>? combinationMode,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (scope != null) 'scope': scope,
      if (serverId != null) 'server_id': serverId,
      if (profileId != null) 'profile_id': profileId,
      if (name != null) 'name': name,
      if (isEnabled != null) 'is_enabled': isEnabled,
      if (combinationMode != null) 'combination_mode': combinationMode,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  BlacklistsCompanion copyWith(
      {Value<int>? id,
      Value<BlacklistScope>? scope,
      Value<int?>? serverId,
      Value<int?>? profileId,
      Value<String>? name,
      Value<bool>? isEnabled,
      Value<String>? combinationMode,
      Value<DateTime>? createdAt,
      Value<DateTime>? updatedAt}) {
    return BlacklistsCompanion(
      id: id ?? this.id,
      scope: scope ?? this.scope,
      serverId: serverId ?? this.serverId,
      profileId: profileId ?? this.profileId,
      name: name ?? this.name,
      isEnabled: isEnabled ?? this.isEnabled,
      combinationMode: combinationMode ?? this.combinationMode,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (scope.present) {
      map['scope'] =
          Variable<String>($BlacklistsTable.$converterscope.toSql(scope.value));
    }
    if (serverId.present) {
      map['server_id'] = Variable<int>(serverId.value);
    }
    if (profileId.present) {
      map['profile_id'] = Variable<int>(profileId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (isEnabled.present) {
      map['is_enabled'] = Variable<bool>(isEnabled.value);
    }
    if (combinationMode.present) {
      map['combination_mode'] = Variable<String>(combinationMode.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BlacklistsCompanion(')
          ..write('id: $id, ')
          ..write('scope: $scope, ')
          ..write('serverId: $serverId, ')
          ..write('profileId: $profileId, ')
          ..write('name: $name, ')
          ..write('isEnabled: $isEnabled, ')
          ..write('combinationMode: $combinationMode, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

class $BlacklistRulesTable extends BlacklistRules
    with TableInfo<$BlacklistRulesTable, BlacklistRule> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $BlacklistRulesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _blacklistIdMeta =
      const VerificationMeta('blacklistId');
  @override
  late final GeneratedColumn<int> blacklistId = GeneratedColumn<int>(
      'blacklist_id', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: true,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'REFERENCES blacklists (id) ON DELETE CASCADE'));
  static const VerificationMeta _expressionMeta =
      const VerificationMeta('expression');
  @override
  late final GeneratedColumn<String> expression = GeneratedColumn<String>(
      'expression', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _isEnabledMeta =
      const VerificationMeta('isEnabled');
  @override
  late final GeneratedColumn<bool> isEnabled = GeneratedColumn<bool>(
      'is_enabled', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('CHECK ("is_enabled" IN (0, 1))'),
      defaultValue: const Constant(true));
  static const VerificationMeta _sortOrderMeta =
      const VerificationMeta('sortOrder');
  @override
  late final GeneratedColumn<int> sortOrder = GeneratedColumn<int>(
      'sort_order', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultValue: const Constant(0));
  static const VerificationMeta _createdAtMeta =
      const VerificationMeta('createdAt');
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
      'created_at', aliasedName, false,
      type: DriftSqlType.dateTime,
      requiredDuringInsert: false,
      defaultValue: currentDateAndTime);
  static const VerificationMeta _updatedAtMeta =
      const VerificationMeta('updatedAt');
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
      'updated_at', aliasedName, false,
      type: DriftSqlType.dateTime,
      requiredDuringInsert: false,
      defaultValue: currentDateAndTime);
  @override
  List<GeneratedColumn> get $columns =>
      [id, blacklistId, expression, isEnabled, sortOrder, createdAt, updatedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'blacklist_rules';
  @override
  VerificationContext validateIntegrity(Insertable<BlacklistRule> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('blacklist_id')) {
      context.handle(
          _blacklistIdMeta,
          blacklistId.isAcceptableOrUnknown(
              data['blacklist_id']!, _blacklistIdMeta));
    } else if (isInserting) {
      context.missing(_blacklistIdMeta);
    }
    if (data.containsKey('expression')) {
      context.handle(
          _expressionMeta,
          expression.isAcceptableOrUnknown(
              data['expression']!, _expressionMeta));
    } else if (isInserting) {
      context.missing(_expressionMeta);
    }
    if (data.containsKey('is_enabled')) {
      context.handle(_isEnabledMeta,
          isEnabled.isAcceptableOrUnknown(data['is_enabled']!, _isEnabledMeta));
    }
    if (data.containsKey('sort_order')) {
      context.handle(_sortOrderMeta,
          sortOrder.isAcceptableOrUnknown(data['sort_order']!, _sortOrderMeta));
    }
    if (data.containsKey('created_at')) {
      context.handle(_createdAtMeta,
          createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta));
    }
    if (data.containsKey('updated_at')) {
      context.handle(_updatedAtMeta,
          updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
        {blacklistId, expression},
      ];
  @override
  BlacklistRule map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return BlacklistRule(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      blacklistId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}blacklist_id'])!,
      expression: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}expression'])!,
      isEnabled: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}is_enabled'])!,
      sortOrder: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}sort_order'])!,
      createdAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}created_at'])!,
      updatedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}updated_at'])!,
    );
  }

  @override
  $BlacklistRulesTable createAlias(String alias) {
    return $BlacklistRulesTable(attachedDatabase, alias);
  }
}

class BlacklistRule extends DataClass implements Insertable<BlacklistRule> {
  final int id;
  final int blacklistId;

  /// Raw Booru blacklist rule expression (never translated).
  final String expression;
  final bool isEnabled;
  final int sortOrder;
  final DateTime createdAt;
  final DateTime updatedAt;
  const BlacklistRule(
      {required this.id,
      required this.blacklistId,
      required this.expression,
      required this.isEnabled,
      required this.sortOrder,
      required this.createdAt,
      required this.updatedAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['blacklist_id'] = Variable<int>(blacklistId);
    map['expression'] = Variable<String>(expression);
    map['is_enabled'] = Variable<bool>(isEnabled);
    map['sort_order'] = Variable<int>(sortOrder);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  BlacklistRulesCompanion toCompanion(bool nullToAbsent) {
    return BlacklistRulesCompanion(
      id: Value(id),
      blacklistId: Value(blacklistId),
      expression: Value(expression),
      isEnabled: Value(isEnabled),
      sortOrder: Value(sortOrder),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory BlacklistRule.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return BlacklistRule(
      id: serializer.fromJson<int>(json['id']),
      blacklistId: serializer.fromJson<int>(json['blacklistId']),
      expression: serializer.fromJson<String>(json['expression']),
      isEnabled: serializer.fromJson<bool>(json['isEnabled']),
      sortOrder: serializer.fromJson<int>(json['sortOrder']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'blacklistId': serializer.toJson<int>(blacklistId),
      'expression': serializer.toJson<String>(expression),
      'isEnabled': serializer.toJson<bool>(isEnabled),
      'sortOrder': serializer.toJson<int>(sortOrder),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  BlacklistRule copyWith(
          {int? id,
          int? blacklistId,
          String? expression,
          bool? isEnabled,
          int? sortOrder,
          DateTime? createdAt,
          DateTime? updatedAt}) =>
      BlacklistRule(
        id: id ?? this.id,
        blacklistId: blacklistId ?? this.blacklistId,
        expression: expression ?? this.expression,
        isEnabled: isEnabled ?? this.isEnabled,
        sortOrder: sortOrder ?? this.sortOrder,
        createdAt: createdAt ?? this.createdAt,
        updatedAt: updatedAt ?? this.updatedAt,
      );
  BlacklistRule copyWithCompanion(BlacklistRulesCompanion data) {
    return BlacklistRule(
      id: data.id.present ? data.id.value : this.id,
      blacklistId:
          data.blacklistId.present ? data.blacklistId.value : this.blacklistId,
      expression:
          data.expression.present ? data.expression.value : this.expression,
      isEnabled: data.isEnabled.present ? data.isEnabled.value : this.isEnabled,
      sortOrder: data.sortOrder.present ? data.sortOrder.value : this.sortOrder,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('BlacklistRule(')
          ..write('id: $id, ')
          ..write('blacklistId: $blacklistId, ')
          ..write('expression: $expression, ')
          ..write('isEnabled: $isEnabled, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
      id, blacklistId, expression, isEnabled, sortOrder, createdAt, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is BlacklistRule &&
          other.id == this.id &&
          other.blacklistId == this.blacklistId &&
          other.expression == this.expression &&
          other.isEnabled == this.isEnabled &&
          other.sortOrder == this.sortOrder &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class BlacklistRulesCompanion extends UpdateCompanion<BlacklistRule> {
  final Value<int> id;
  final Value<int> blacklistId;
  final Value<String> expression;
  final Value<bool> isEnabled;
  final Value<int> sortOrder;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  const BlacklistRulesCompanion({
    this.id = const Value.absent(),
    this.blacklistId = const Value.absent(),
    this.expression = const Value.absent(),
    this.isEnabled = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  BlacklistRulesCompanion.insert({
    this.id = const Value.absent(),
    required int blacklistId,
    required String expression,
    this.isEnabled = const Value.absent(),
    this.sortOrder = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  })  : blacklistId = Value(blacklistId),
        expression = Value(expression);
  static Insertable<BlacklistRule> custom({
    Expression<int>? id,
    Expression<int>? blacklistId,
    Expression<String>? expression,
    Expression<bool>? isEnabled,
    Expression<int>? sortOrder,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (blacklistId != null) 'blacklist_id': blacklistId,
      if (expression != null) 'expression': expression,
      if (isEnabled != null) 'is_enabled': isEnabled,
      if (sortOrder != null) 'sort_order': sortOrder,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  BlacklistRulesCompanion copyWith(
      {Value<int>? id,
      Value<int>? blacklistId,
      Value<String>? expression,
      Value<bool>? isEnabled,
      Value<int>? sortOrder,
      Value<DateTime>? createdAt,
      Value<DateTime>? updatedAt}) {
    return BlacklistRulesCompanion(
      id: id ?? this.id,
      blacklistId: blacklistId ?? this.blacklistId,
      expression: expression ?? this.expression,
      isEnabled: isEnabled ?? this.isEnabled,
      sortOrder: sortOrder ?? this.sortOrder,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (blacklistId.present) {
      map['blacklist_id'] = Variable<int>(blacklistId.value);
    }
    if (expression.present) {
      map['expression'] = Variable<String>(expression.value);
    }
    if (isEnabled.present) {
      map['is_enabled'] = Variable<bool>(isEnabled.value);
    }
    if (sortOrder.present) {
      map['sort_order'] = Variable<int>(sortOrder.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BlacklistRulesCompanion(')
          ..write('id: $id, ')
          ..write('blacklistId: $blacklistId, ')
          ..write('expression: $expression, ')
          ..write('isEnabled: $isEnabled, ')
          ..write('sortOrder: $sortOrder, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

class $FeedSessionsTable extends FeedSessions
    with TableInfo<$FeedSessionsTable, FeedSession> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $FeedSessionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _profileIdMeta =
      const VerificationMeta('profileId');
  @override
  late final GeneratedColumn<int> profileId = GeneratedColumn<int>(
      'profile_id', aliasedName, false,
      type: DriftSqlType.int,
      requiredDuringInsert: true,
      defaultConstraints: GeneratedColumn.constraintIsAlways(
          'UNIQUE REFERENCES profiles (id) ON DELETE CASCADE'));
  static const VerificationMeta _searchQueryMeta =
      const VerificationMeta('searchQuery');
  @override
  late final GeneratedColumn<String> searchQuery = GeneratedColumn<String>(
      'search_query', aliasedName, false,
      type: DriftSqlType.string,
      requiredDuringInsert: false,
      defaultValue: const Constant(''));
  static const VerificationMeta _sortModeMeta =
      const VerificationMeta('sortMode');
  @override
  late final GeneratedColumn<String> sortMode = GeneratedColumn<String>(
      'sort_mode', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _filtersJsonMeta =
      const VerificationMeta('filtersJson');
  @override
  late final GeneratedColumn<String> filtersJson = GeneratedColumn<String>(
      'filters_json', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _paginationCursorMeta =
      const VerificationMeta('paginationCursor');
  @override
  late final GeneratedColumn<String> paginationCursor = GeneratedColumn<String>(
      'pagination_cursor', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _visiblePostIdMeta =
      const VerificationMeta('visiblePostId');
  @override
  late final GeneratedColumn<String> visiblePostId = GeneratedColumn<String>(
      'visible_post_id', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _scrollOffsetMeta =
      const VerificationMeta('scrollOffset');
  @override
  late final GeneratedColumn<double> scrollOffset = GeneratedColumn<double>(
      'scroll_offset', aliasedName, false,
      type: DriftSqlType.double,
      requiredDuringInsert: false,
      defaultValue: const Constant(0.0));
  static const VerificationMeta _snapshotPostsJsonMeta =
      const VerificationMeta('snapshotPostsJson');
  @override
  late final GeneratedColumn<String> snapshotPostsJson =
      GeneratedColumn<String>('snapshot_posts_json', aliasedName, true,
          type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _updatedAtMeta =
      const VerificationMeta('updatedAt');
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
      'updated_at', aliasedName, false,
      type: DriftSqlType.dateTime,
      requiredDuringInsert: false,
      defaultValue: currentDateAndTime);
  @override
  List<GeneratedColumn> get $columns => [
        id,
        profileId,
        searchQuery,
        sortMode,
        filtersJson,
        paginationCursor,
        visiblePostId,
        scrollOffset,
        snapshotPostsJson,
        updatedAt
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'feed_sessions';
  @override
  VerificationContext validateIntegrity(Insertable<FeedSession> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('profile_id')) {
      context.handle(_profileIdMeta,
          profileId.isAcceptableOrUnknown(data['profile_id']!, _profileIdMeta));
    } else if (isInserting) {
      context.missing(_profileIdMeta);
    }
    if (data.containsKey('search_query')) {
      context.handle(
          _searchQueryMeta,
          searchQuery.isAcceptableOrUnknown(
              data['search_query']!, _searchQueryMeta));
    }
    if (data.containsKey('sort_mode')) {
      context.handle(_sortModeMeta,
          sortMode.isAcceptableOrUnknown(data['sort_mode']!, _sortModeMeta));
    }
    if (data.containsKey('filters_json')) {
      context.handle(
          _filtersJsonMeta,
          filtersJson.isAcceptableOrUnknown(
              data['filters_json']!, _filtersJsonMeta));
    }
    if (data.containsKey('pagination_cursor')) {
      context.handle(
          _paginationCursorMeta,
          paginationCursor.isAcceptableOrUnknown(
              data['pagination_cursor']!, _paginationCursorMeta));
    }
    if (data.containsKey('visible_post_id')) {
      context.handle(
          _visiblePostIdMeta,
          visiblePostId.isAcceptableOrUnknown(
              data['visible_post_id']!, _visiblePostIdMeta));
    }
    if (data.containsKey('scroll_offset')) {
      context.handle(
          _scrollOffsetMeta,
          scrollOffset.isAcceptableOrUnknown(
              data['scroll_offset']!, _scrollOffsetMeta));
    }
    if (data.containsKey('snapshot_posts_json')) {
      context.handle(
          _snapshotPostsJsonMeta,
          snapshotPostsJson.isAcceptableOrUnknown(
              data['snapshot_posts_json']!, _snapshotPostsJsonMeta));
    }
    if (data.containsKey('updated_at')) {
      context.handle(_updatedAtMeta,
          updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  FeedSession map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return FeedSession(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      profileId: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}profile_id'])!,
      searchQuery: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}search_query'])!,
      sortMode: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}sort_mode']),
      filtersJson: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}filters_json']),
      paginationCursor: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}pagination_cursor']),
      visiblePostId: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}visible_post_id']),
      scrollOffset: attachedDatabase.typeMapping
          .read(DriftSqlType.double, data['${effectivePrefix}scroll_offset'])!,
      snapshotPostsJson: attachedDatabase.typeMapping.read(
          DriftSqlType.string, data['${effectivePrefix}snapshot_posts_json']),
      updatedAt: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}updated_at'])!,
    );
  }

  @override
  $FeedSessionsTable createAlias(String alias) {
    return $FeedSessionsTable(attachedDatabase, alias);
  }
}

class FeedSession extends DataClass implements Insertable<FeedSession> {
  final int id;
  final int profileId;
  final String searchQuery;
  final String? sortMode;
  final String? filtersJson;
  final String? paginationCursor;
  final String? visiblePostId;
  final double scrollOffset;

  /// Bounded snapshot of recently loaded posts encoded as JSON.
  final String? snapshotPostsJson;
  final DateTime updatedAt;
  const FeedSession(
      {required this.id,
      required this.profileId,
      required this.searchQuery,
      this.sortMode,
      this.filtersJson,
      this.paginationCursor,
      this.visiblePostId,
      required this.scrollOffset,
      this.snapshotPostsJson,
      required this.updatedAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['profile_id'] = Variable<int>(profileId);
    map['search_query'] = Variable<String>(searchQuery);
    if (!nullToAbsent || sortMode != null) {
      map['sort_mode'] = Variable<String>(sortMode);
    }
    if (!nullToAbsent || filtersJson != null) {
      map['filters_json'] = Variable<String>(filtersJson);
    }
    if (!nullToAbsent || paginationCursor != null) {
      map['pagination_cursor'] = Variable<String>(paginationCursor);
    }
    if (!nullToAbsent || visiblePostId != null) {
      map['visible_post_id'] = Variable<String>(visiblePostId);
    }
    map['scroll_offset'] = Variable<double>(scrollOffset);
    if (!nullToAbsent || snapshotPostsJson != null) {
      map['snapshot_posts_json'] = Variable<String>(snapshotPostsJson);
    }
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  FeedSessionsCompanion toCompanion(bool nullToAbsent) {
    return FeedSessionsCompanion(
      id: Value(id),
      profileId: Value(profileId),
      searchQuery: Value(searchQuery),
      sortMode: sortMode == null && nullToAbsent
          ? const Value.absent()
          : Value(sortMode),
      filtersJson: filtersJson == null && nullToAbsent
          ? const Value.absent()
          : Value(filtersJson),
      paginationCursor: paginationCursor == null && nullToAbsent
          ? const Value.absent()
          : Value(paginationCursor),
      visiblePostId: visiblePostId == null && nullToAbsent
          ? const Value.absent()
          : Value(visiblePostId),
      scrollOffset: Value(scrollOffset),
      snapshotPostsJson: snapshotPostsJson == null && nullToAbsent
          ? const Value.absent()
          : Value(snapshotPostsJson),
      updatedAt: Value(updatedAt),
    );
  }

  factory FeedSession.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return FeedSession(
      id: serializer.fromJson<int>(json['id']),
      profileId: serializer.fromJson<int>(json['profileId']),
      searchQuery: serializer.fromJson<String>(json['searchQuery']),
      sortMode: serializer.fromJson<String?>(json['sortMode']),
      filtersJson: serializer.fromJson<String?>(json['filtersJson']),
      paginationCursor: serializer.fromJson<String?>(json['paginationCursor']),
      visiblePostId: serializer.fromJson<String?>(json['visiblePostId']),
      scrollOffset: serializer.fromJson<double>(json['scrollOffset']),
      snapshotPostsJson:
          serializer.fromJson<String?>(json['snapshotPostsJson']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'profileId': serializer.toJson<int>(profileId),
      'searchQuery': serializer.toJson<String>(searchQuery),
      'sortMode': serializer.toJson<String?>(sortMode),
      'filtersJson': serializer.toJson<String?>(filtersJson),
      'paginationCursor': serializer.toJson<String?>(paginationCursor),
      'visiblePostId': serializer.toJson<String?>(visiblePostId),
      'scrollOffset': serializer.toJson<double>(scrollOffset),
      'snapshotPostsJson': serializer.toJson<String?>(snapshotPostsJson),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  FeedSession copyWith(
          {int? id,
          int? profileId,
          String? searchQuery,
          Value<String?> sortMode = const Value.absent(),
          Value<String?> filtersJson = const Value.absent(),
          Value<String?> paginationCursor = const Value.absent(),
          Value<String?> visiblePostId = const Value.absent(),
          double? scrollOffset,
          Value<String?> snapshotPostsJson = const Value.absent(),
          DateTime? updatedAt}) =>
      FeedSession(
        id: id ?? this.id,
        profileId: profileId ?? this.profileId,
        searchQuery: searchQuery ?? this.searchQuery,
        sortMode: sortMode.present ? sortMode.value : this.sortMode,
        filtersJson: filtersJson.present ? filtersJson.value : this.filtersJson,
        paginationCursor: paginationCursor.present
            ? paginationCursor.value
            : this.paginationCursor,
        visiblePostId:
            visiblePostId.present ? visiblePostId.value : this.visiblePostId,
        scrollOffset: scrollOffset ?? this.scrollOffset,
        snapshotPostsJson: snapshotPostsJson.present
            ? snapshotPostsJson.value
            : this.snapshotPostsJson,
        updatedAt: updatedAt ?? this.updatedAt,
      );
  FeedSession copyWithCompanion(FeedSessionsCompanion data) {
    return FeedSession(
      id: data.id.present ? data.id.value : this.id,
      profileId: data.profileId.present ? data.profileId.value : this.profileId,
      searchQuery:
          data.searchQuery.present ? data.searchQuery.value : this.searchQuery,
      sortMode: data.sortMode.present ? data.sortMode.value : this.sortMode,
      filtersJson:
          data.filtersJson.present ? data.filtersJson.value : this.filtersJson,
      paginationCursor: data.paginationCursor.present
          ? data.paginationCursor.value
          : this.paginationCursor,
      visiblePostId: data.visiblePostId.present
          ? data.visiblePostId.value
          : this.visiblePostId,
      scrollOffset: data.scrollOffset.present
          ? data.scrollOffset.value
          : this.scrollOffset,
      snapshotPostsJson: data.snapshotPostsJson.present
          ? data.snapshotPostsJson.value
          : this.snapshotPostsJson,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('FeedSession(')
          ..write('id: $id, ')
          ..write('profileId: $profileId, ')
          ..write('searchQuery: $searchQuery, ')
          ..write('sortMode: $sortMode, ')
          ..write('filtersJson: $filtersJson, ')
          ..write('paginationCursor: $paginationCursor, ')
          ..write('visiblePostId: $visiblePostId, ')
          ..write('scrollOffset: $scrollOffset, ')
          ..write('snapshotPostsJson: $snapshotPostsJson, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
      id,
      profileId,
      searchQuery,
      sortMode,
      filtersJson,
      paginationCursor,
      visiblePostId,
      scrollOffset,
      snapshotPostsJson,
      updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is FeedSession &&
          other.id == this.id &&
          other.profileId == this.profileId &&
          other.searchQuery == this.searchQuery &&
          other.sortMode == this.sortMode &&
          other.filtersJson == this.filtersJson &&
          other.paginationCursor == this.paginationCursor &&
          other.visiblePostId == this.visiblePostId &&
          other.scrollOffset == this.scrollOffset &&
          other.snapshotPostsJson == this.snapshotPostsJson &&
          other.updatedAt == this.updatedAt);
}

class FeedSessionsCompanion extends UpdateCompanion<FeedSession> {
  final Value<int> id;
  final Value<int> profileId;
  final Value<String> searchQuery;
  final Value<String?> sortMode;
  final Value<String?> filtersJson;
  final Value<String?> paginationCursor;
  final Value<String?> visiblePostId;
  final Value<double> scrollOffset;
  final Value<String?> snapshotPostsJson;
  final Value<DateTime> updatedAt;
  const FeedSessionsCompanion({
    this.id = const Value.absent(),
    this.profileId = const Value.absent(),
    this.searchQuery = const Value.absent(),
    this.sortMode = const Value.absent(),
    this.filtersJson = const Value.absent(),
    this.paginationCursor = const Value.absent(),
    this.visiblePostId = const Value.absent(),
    this.scrollOffset = const Value.absent(),
    this.snapshotPostsJson = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  FeedSessionsCompanion.insert({
    this.id = const Value.absent(),
    required int profileId,
    this.searchQuery = const Value.absent(),
    this.sortMode = const Value.absent(),
    this.filtersJson = const Value.absent(),
    this.paginationCursor = const Value.absent(),
    this.visiblePostId = const Value.absent(),
    this.scrollOffset = const Value.absent(),
    this.snapshotPostsJson = const Value.absent(),
    this.updatedAt = const Value.absent(),
  }) : profileId = Value(profileId);
  static Insertable<FeedSession> custom({
    Expression<int>? id,
    Expression<int>? profileId,
    Expression<String>? searchQuery,
    Expression<String>? sortMode,
    Expression<String>? filtersJson,
    Expression<String>? paginationCursor,
    Expression<String>? visiblePostId,
    Expression<double>? scrollOffset,
    Expression<String>? snapshotPostsJson,
    Expression<DateTime>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (profileId != null) 'profile_id': profileId,
      if (searchQuery != null) 'search_query': searchQuery,
      if (sortMode != null) 'sort_mode': sortMode,
      if (filtersJson != null) 'filters_json': filtersJson,
      if (paginationCursor != null) 'pagination_cursor': paginationCursor,
      if (visiblePostId != null) 'visible_post_id': visiblePostId,
      if (scrollOffset != null) 'scroll_offset': scrollOffset,
      if (snapshotPostsJson != null) 'snapshot_posts_json': snapshotPostsJson,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  FeedSessionsCompanion copyWith(
      {Value<int>? id,
      Value<int>? profileId,
      Value<String>? searchQuery,
      Value<String?>? sortMode,
      Value<String?>? filtersJson,
      Value<String?>? paginationCursor,
      Value<String?>? visiblePostId,
      Value<double>? scrollOffset,
      Value<String?>? snapshotPostsJson,
      Value<DateTime>? updatedAt}) {
    return FeedSessionsCompanion(
      id: id ?? this.id,
      profileId: profileId ?? this.profileId,
      searchQuery: searchQuery ?? this.searchQuery,
      sortMode: sortMode ?? this.sortMode,
      filtersJson: filtersJson ?? this.filtersJson,
      paginationCursor: paginationCursor ?? this.paginationCursor,
      visiblePostId: visiblePostId ?? this.visiblePostId,
      scrollOffset: scrollOffset ?? this.scrollOffset,
      snapshotPostsJson: snapshotPostsJson ?? this.snapshotPostsJson,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (profileId.present) {
      map['profile_id'] = Variable<int>(profileId.value);
    }
    if (searchQuery.present) {
      map['search_query'] = Variable<String>(searchQuery.value);
    }
    if (sortMode.present) {
      map['sort_mode'] = Variable<String>(sortMode.value);
    }
    if (filtersJson.present) {
      map['filters_json'] = Variable<String>(filtersJson.value);
    }
    if (paginationCursor.present) {
      map['pagination_cursor'] = Variable<String>(paginationCursor.value);
    }
    if (visiblePostId.present) {
      map['visible_post_id'] = Variable<String>(visiblePostId.value);
    }
    if (scrollOffset.present) {
      map['scroll_offset'] = Variable<double>(scrollOffset.value);
    }
    if (snapshotPostsJson.present) {
      map['snapshot_posts_json'] = Variable<String>(snapshotPostsJson.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('FeedSessionsCompanion(')
          ..write('id: $id, ')
          ..write('profileId: $profileId, ')
          ..write('searchQuery: $searchQuery, ')
          ..write('sortMode: $sortMode, ')
          ..write('filtersJson: $filtersJson, ')
          ..write('paginationCursor: $paginationCursor, ')
          ..write('visiblePostId: $visiblePostId, ')
          ..write('scrollOffset: $scrollOffset, ')
          ..write('snapshotPostsJson: $snapshotPostsJson, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

abstract class _$KitsuDatabase extends GeneratedDatabase {
  _$KitsuDatabase(QueryExecutor e) : super(e);
  $KitsuDatabaseManager get managers => $KitsuDatabaseManager(this);
  late final $ServersTable servers = $ServersTable(this);
  late final $ProfilesTable profiles = $ProfilesTable(this);
  late final $BookmarksTable bookmarks = $BookmarksTable(this);
  late final $BookmarkFoldersTable bookmarkFolders =
      $BookmarkFoldersTable(this);
  late final $BookmarkFolderItemsTable bookmarkFolderItems =
      $BookmarkFolderItemsTable(this);
  late final $AppSettingsTable appSettings = $AppSettingsTable(this);
  late final $BlacklistsTable blacklists = $BlacklistsTable(this);
  late final $BlacklistRulesTable blacklistRules = $BlacklistRulesTable(this);
  late final $FeedSessionsTable feedSessions = $FeedSessionsTable(this);
  late final Index idxProfilesServerId = Index('idx_profiles_server_id',
      'CREATE INDEX idx_profiles_server_id ON profiles (server_id)');
  late final Index idxProfilesSourceProfileId = Index(
      'idx_profiles_source_profile_id',
      'CREATE INDEX idx_profiles_source_profile_id ON profiles (source_profile_id)');
  late final Index idxBookmarksProfileId = Index('idx_bookmarks_profile_id',
      'CREATE INDEX idx_bookmarks_profile_id ON bookmarks (profile_id)');
  late final Index idxBookmarksProfileAddedAt = Index(
      'idx_bookmarks_profile_added_at',
      'CREATE INDEX idx_bookmarks_profile_added_at ON bookmarks (profile_id, added_at)');
  late final Index idxBookmarksMd5 = Index(
      'idx_bookmarks_md5', 'CREATE INDEX idx_bookmarks_md5 ON bookmarks (md5)');
  late final Index idxBookmarkFolderItemsBookmarkId = Index(
      'idx_bookmark_folder_items_bookmark_id',
      'CREATE INDEX idx_bookmark_folder_items_bookmark_id ON bookmark_folder_items (bookmark_id)');
  late final Index idxBlacklistsScope = Index('idx_blacklists_scope',
      'CREATE INDEX idx_blacklists_scope ON blacklists (scope)');
  late final Index idxBlacklistsServerId = Index('idx_blacklists_server_id',
      'CREATE INDEX idx_blacklists_server_id ON blacklists (server_id)');
  late final Index idxBlacklistsProfileId = Index('idx_blacklists_profile_id',
      'CREATE INDEX idx_blacklists_profile_id ON blacklists (profile_id)');
  late final Index idxBlacklistRulesBlacklistId = Index(
      'idx_blacklist_rules_blacklist_id',
      'CREATE INDEX idx_blacklist_rules_blacklist_id ON blacklist_rules (blacklist_id)');
  late final ServersDao serversDao = ServersDao(this as KitsuDatabase);
  late final ProfilesDao profilesDao = ProfilesDao(this as KitsuDatabase);
  late final BookmarksDao bookmarksDao = BookmarksDao(this as KitsuDatabase);
  late final BlacklistsDao blacklistsDao = BlacklistsDao(this as KitsuDatabase);
  late final SettingsDao settingsDao = SettingsDao(this as KitsuDatabase);
  late final FeedSessionsDao feedSessionsDao =
      FeedSessionsDao(this as KitsuDatabase);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
        servers,
        profiles,
        bookmarks,
        bookmarkFolders,
        bookmarkFolderItems,
        appSettings,
        blacklists,
        blacklistRules,
        feedSessions,
        idxProfilesServerId,
        idxProfilesSourceProfileId,
        idxBookmarksProfileId,
        idxBookmarksProfileAddedAt,
        idxBookmarksMd5,
        idxBookmarkFolderItemsBookmarkId,
        idxBlacklistsScope,
        idxBlacklistsServerId,
        idxBlacklistsProfileId,
        idxBlacklistRulesBlacklistId
      ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules(
        [
          WritePropagation(
            on: TableUpdateQuery.onTableName('servers',
                limitUpdateKind: UpdateKind.delete),
            result: [
              TableUpdate('profiles', kind: UpdateKind.delete),
            ],
          ),
          WritePropagation(
            on: TableUpdateQuery.onTableName('profiles',
                limitUpdateKind: UpdateKind.delete),
            result: [
              TableUpdate('bookmarks', kind: UpdateKind.delete),
            ],
          ),
          WritePropagation(
            on: TableUpdateQuery.onTableName('bookmark_folders',
                limitUpdateKind: UpdateKind.delete),
            result: [
              TableUpdate('bookmark_folder_items', kind: UpdateKind.delete),
            ],
          ),
          WritePropagation(
            on: TableUpdateQuery.onTableName('bookmarks',
                limitUpdateKind: UpdateKind.delete),
            result: [
              TableUpdate('bookmark_folder_items', kind: UpdateKind.delete),
            ],
          ),
          WritePropagation(
            on: TableUpdateQuery.onTableName('profiles',
                limitUpdateKind: UpdateKind.delete),
            result: [
              TableUpdate('settings', kind: UpdateKind.update),
            ],
          ),
          WritePropagation(
            on: TableUpdateQuery.onTableName('servers',
                limitUpdateKind: UpdateKind.delete),
            result: [
              TableUpdate('blacklists', kind: UpdateKind.delete),
            ],
          ),
          WritePropagation(
            on: TableUpdateQuery.onTableName('profiles',
                limitUpdateKind: UpdateKind.delete),
            result: [
              TableUpdate('blacklists', kind: UpdateKind.delete),
            ],
          ),
          WritePropagation(
            on: TableUpdateQuery.onTableName('blacklists',
                limitUpdateKind: UpdateKind.delete),
            result: [
              TableUpdate('blacklist_rules', kind: UpdateKind.delete),
            ],
          ),
          WritePropagation(
            on: TableUpdateQuery.onTableName('profiles',
                limitUpdateKind: UpdateKind.delete),
            result: [
              TableUpdate('feed_sessions', kind: UpdateKind.delete),
            ],
          ),
        ],
      );
}

typedef $$ServersTableCreateCompanionBuilder = ServersCompanion Function({
  Value<int> id,
  required String name,
  required BooruApiType apiType,
  required String baseUrl,
  Value<String?> apiUrl,
  Value<String?> extraConfigJson,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
});
typedef $$ServersTableUpdateCompanionBuilder = ServersCompanion Function({
  Value<int> id,
  Value<String> name,
  Value<BooruApiType> apiType,
  Value<String> baseUrl,
  Value<String?> apiUrl,
  Value<String?> extraConfigJson,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
});

final class $$ServersTableReferences
    extends BaseReferences<_$KitsuDatabase, $ServersTable, Server> {
  $$ServersTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$ProfilesTable, List<Profile>> _profilesRefsTable(
          _$KitsuDatabase db) =>
      MultiTypedResultKey.fromTable(db.profiles,
          aliasName: $_aliasNameGenerator(db.servers.id, db.profiles.serverId));

  $$ProfilesTableProcessedTableManager get profilesRefs {
    final manager = $$ProfilesTableTableManager($_db, $_db.profiles)
        .filter((f) => f.serverId.id($_item.id));

    final cache = $_typedResult.readTableOrNull(_profilesRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$BlacklistsTable, List<Blacklist>>
      _blacklistsRefsTable(_$KitsuDatabase db) =>
          MultiTypedResultKey.fromTable(db.blacklists,
              aliasName:
                  $_aliasNameGenerator(db.servers.id, db.blacklists.serverId));

  $$BlacklistsTableProcessedTableManager get blacklistsRefs {
    final manager = $$BlacklistsTableTableManager($_db, $_db.blacklists)
        .filter((f) => f.serverId.id($_item.id));

    final cache = $_typedResult.readTableOrNull(_blacklistsRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }
}

class $$ServersTableFilterComposer
    extends Composer<_$KitsuDatabase, $ServersTable> {
  $$ServersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnFilters(column));

  ColumnWithTypeConverterFilters<BooruApiType, BooruApiType, String>
      get apiType => $composableBuilder(
          column: $table.apiType,
          builder: (column) => ColumnWithTypeConverterFilters(column));

  ColumnFilters<String> get baseUrl => $composableBuilder(
      column: $table.baseUrl, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get apiUrl => $composableBuilder(
      column: $table.apiUrl, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get extraConfigJson => $composableBuilder(
      column: $table.extraConfigJson,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnFilters(column));

  Expression<bool> profilesRefs(
      Expression<bool> Function($$ProfilesTableFilterComposer f) f) {
    final $$ProfilesTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.profiles,
        getReferencedColumn: (t) => t.serverId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ProfilesTableFilterComposer(
              $db: $db,
              $table: $db.profiles,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }

  Expression<bool> blacklistsRefs(
      Expression<bool> Function($$BlacklistsTableFilterComposer f) f) {
    final $$BlacklistsTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.blacklists,
        getReferencedColumn: (t) => t.serverId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BlacklistsTableFilterComposer(
              $db: $db,
              $table: $db.blacklists,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$ServersTableOrderingComposer
    extends Composer<_$KitsuDatabase, $ServersTable> {
  $$ServersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get apiType => $composableBuilder(
      column: $table.apiType, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get baseUrl => $composableBuilder(
      column: $table.baseUrl, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get apiUrl => $composableBuilder(
      column: $table.apiUrl, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get extraConfigJson => $composableBuilder(
      column: $table.extraConfigJson,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnOrderings(column));
}

class $$ServersTableAnnotationComposer
    extends Composer<_$KitsuDatabase, $ServersTable> {
  $$ServersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumnWithTypeConverter<BooruApiType, String> get apiType =>
      $composableBuilder(column: $table.apiType, builder: (column) => column);

  GeneratedColumn<String> get baseUrl =>
      $composableBuilder(column: $table.baseUrl, builder: (column) => column);

  GeneratedColumn<String> get apiUrl =>
      $composableBuilder(column: $table.apiUrl, builder: (column) => column);

  GeneratedColumn<String> get extraConfigJson => $composableBuilder(
      column: $table.extraConfigJson, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  Expression<T> profilesRefs<T extends Object>(
      Expression<T> Function($$ProfilesTableAnnotationComposer a) f) {
    final $$ProfilesTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.profiles,
        getReferencedColumn: (t) => t.serverId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ProfilesTableAnnotationComposer(
              $db: $db,
              $table: $db.profiles,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }

  Expression<T> blacklistsRefs<T extends Object>(
      Expression<T> Function($$BlacklistsTableAnnotationComposer a) f) {
    final $$BlacklistsTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.blacklists,
        getReferencedColumn: (t) => t.serverId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BlacklistsTableAnnotationComposer(
              $db: $db,
              $table: $db.blacklists,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$ServersTableTableManager extends RootTableManager<
    _$KitsuDatabase,
    $ServersTable,
    Server,
    $$ServersTableFilterComposer,
    $$ServersTableOrderingComposer,
    $$ServersTableAnnotationComposer,
    $$ServersTableCreateCompanionBuilder,
    $$ServersTableUpdateCompanionBuilder,
    (Server, $$ServersTableReferences),
    Server,
    PrefetchHooks Function({bool profilesRefs, bool blacklistsRefs})> {
  $$ServersTableTableManager(_$KitsuDatabase db, $ServersTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ServersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ServersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ServersTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<String> name = const Value.absent(),
            Value<BooruApiType> apiType = const Value.absent(),
            Value<String> baseUrl = const Value.absent(),
            Value<String?> apiUrl = const Value.absent(),
            Value<String?> extraConfigJson = const Value.absent(),
            Value<DateTime> createdAt = const Value.absent(),
            Value<DateTime> updatedAt = const Value.absent(),
          }) =>
              ServersCompanion(
            id: id,
            name: name,
            apiType: apiType,
            baseUrl: baseUrl,
            apiUrl: apiUrl,
            extraConfigJson: extraConfigJson,
            createdAt: createdAt,
            updatedAt: updatedAt,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required String name,
            required BooruApiType apiType,
            required String baseUrl,
            Value<String?> apiUrl = const Value.absent(),
            Value<String?> extraConfigJson = const Value.absent(),
            Value<DateTime> createdAt = const Value.absent(),
            Value<DateTime> updatedAt = const Value.absent(),
          }) =>
              ServersCompanion.insert(
            id: id,
            name: name,
            apiType: apiType,
            baseUrl: baseUrl,
            apiUrl: apiUrl,
            extraConfigJson: extraConfigJson,
            createdAt: createdAt,
            updatedAt: updatedAt,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) =>
                  (e.readTable(table), $$ServersTableReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: (
              {profilesRefs = false, blacklistsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (profilesRefs) db.profiles,
                if (blacklistsRefs) db.blacklists
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (profilesRefs)
                    await $_getPrefetchedData(
                        currentTable: table,
                        referencedTable:
                            $$ServersTableReferences._profilesRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$ServersTableReferences(db, table, p0)
                                .profilesRefs,
                        referencedItemsForCurrentItem: (item,
                                referencedItems) =>
                            referencedItems.where((e) => e.serverId == item.id),
                        typedResults: items),
                  if (blacklistsRefs)
                    await $_getPrefetchedData(
                        currentTable: table,
                        referencedTable:
                            $$ServersTableReferences._blacklistsRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$ServersTableReferences(db, table, p0)
                                .blacklistsRefs,
                        referencedItemsForCurrentItem: (item,
                                referencedItems) =>
                            referencedItems.where((e) => e.serverId == item.id),
                        typedResults: items)
                ];
              },
            );
          },
        ));
}

typedef $$ServersTableProcessedTableManager = ProcessedTableManager<
    _$KitsuDatabase,
    $ServersTable,
    Server,
    $$ServersTableFilterComposer,
    $$ServersTableOrderingComposer,
    $$ServersTableAnnotationComposer,
    $$ServersTableCreateCompanionBuilder,
    $$ServersTableUpdateCompanionBuilder,
    (Server, $$ServersTableReferences),
    Server,
    PrefetchHooks Function({bool profilesRefs, bool blacklistsRefs})>;
typedef $$ProfilesTableCreateCompanionBuilder = ProfilesCompanion Function({
  Value<int> id,
  required int serverId,
  required String name,
  Value<String?> username,
  Value<AuthType> authType,
  Value<String?> secureStorageKey,
  Value<int> sortOrder,
  Value<String?> alwaysIncludeTagsJson,
  Value<String?> customSettingsJson,
  Value<int?> sourceProfileId,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
});
typedef $$ProfilesTableUpdateCompanionBuilder = ProfilesCompanion Function({
  Value<int> id,
  Value<int> serverId,
  Value<String> name,
  Value<String?> username,
  Value<AuthType> authType,
  Value<String?> secureStorageKey,
  Value<int> sortOrder,
  Value<String?> alwaysIncludeTagsJson,
  Value<String?> customSettingsJson,
  Value<int?> sourceProfileId,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
});

final class $$ProfilesTableReferences
    extends BaseReferences<_$KitsuDatabase, $ProfilesTable, Profile> {
  $$ProfilesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ServersTable _serverIdTable(_$KitsuDatabase db) => db.servers
      .createAlias($_aliasNameGenerator(db.profiles.serverId, db.servers.id));

  $$ServersTableProcessedTableManager get serverId {
    final manager = $$ServersTableTableManager($_db, $_db.servers)
        .filter((f) => f.id($_item.serverId));
    final item = $_typedResult.readTableOrNull(_serverIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }

  static MultiTypedResultKey<$BookmarksTable, List<Bookmark>>
      _bookmarksRefsTable(_$KitsuDatabase db) =>
          MultiTypedResultKey.fromTable(db.bookmarks,
              aliasName:
                  $_aliasNameGenerator(db.profiles.id, db.bookmarks.profileId));

  $$BookmarksTableProcessedTableManager get bookmarksRefs {
    final manager = $$BookmarksTableTableManager($_db, $_db.bookmarks)
        .filter((f) => f.profileId.id($_item.id));

    final cache = $_typedResult.readTableOrNull(_bookmarksRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$AppSettingsTable, List<AppSetting>>
      _appSettingsRefsTable(_$KitsuDatabase db) =>
          MultiTypedResultKey.fromTable(db.appSettings,
              aliasName: $_aliasNameGenerator(
                  db.profiles.id, db.appSettings.activeProfileId));

  $$AppSettingsTableProcessedTableManager get appSettingsRefs {
    final manager = $$AppSettingsTableTableManager($_db, $_db.appSettings)
        .filter((f) => f.activeProfileId.id($_item.id));

    final cache = $_typedResult.readTableOrNull(_appSettingsRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$BlacklistsTable, List<Blacklist>>
      _blacklistsRefsTable(_$KitsuDatabase db) => MultiTypedResultKey.fromTable(
          db.blacklists,
          aliasName:
              $_aliasNameGenerator(db.profiles.id, db.blacklists.profileId));

  $$BlacklistsTableProcessedTableManager get blacklistsRefs {
    final manager = $$BlacklistsTableTableManager($_db, $_db.blacklists)
        .filter((f) => f.profileId.id($_item.id));

    final cache = $_typedResult.readTableOrNull(_blacklistsRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }

  static MultiTypedResultKey<$FeedSessionsTable, List<FeedSession>>
      _feedSessionsRefsTable(_$KitsuDatabase db) =>
          MultiTypedResultKey.fromTable(db.feedSessions,
              aliasName: $_aliasNameGenerator(
                  db.profiles.id, db.feedSessions.profileId));

  $$FeedSessionsTableProcessedTableManager get feedSessionsRefs {
    final manager = $$FeedSessionsTableTableManager($_db, $_db.feedSessions)
        .filter((f) => f.profileId.id($_item.id));

    final cache = $_typedResult.readTableOrNull(_feedSessionsRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }
}

class $$ProfilesTableFilterComposer
    extends Composer<_$KitsuDatabase, $ProfilesTable> {
  $$ProfilesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get username => $composableBuilder(
      column: $table.username, builder: (column) => ColumnFilters(column));

  ColumnWithTypeConverterFilters<AuthType, AuthType, String> get authType =>
      $composableBuilder(
          column: $table.authType,
          builder: (column) => ColumnWithTypeConverterFilters(column));

  ColumnFilters<String> get secureStorageKey => $composableBuilder(
      column: $table.secureStorageKey,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get sortOrder => $composableBuilder(
      column: $table.sortOrder, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get alwaysIncludeTagsJson => $composableBuilder(
      column: $table.alwaysIncludeTagsJson,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get customSettingsJson => $composableBuilder(
      column: $table.customSettingsJson,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get sourceProfileId => $composableBuilder(
      column: $table.sourceProfileId,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnFilters(column));

  $$ServersTableFilterComposer get serverId {
    final $$ServersTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.serverId,
        referencedTable: $db.servers,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ServersTableFilterComposer(
              $db: $db,
              $table: $db.servers,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  Expression<bool> bookmarksRefs(
      Expression<bool> Function($$BookmarksTableFilterComposer f) f) {
    final $$BookmarksTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.bookmarks,
        getReferencedColumn: (t) => t.profileId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BookmarksTableFilterComposer(
              $db: $db,
              $table: $db.bookmarks,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }

  Expression<bool> appSettingsRefs(
      Expression<bool> Function($$AppSettingsTableFilterComposer f) f) {
    final $$AppSettingsTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.appSettings,
        getReferencedColumn: (t) => t.activeProfileId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$AppSettingsTableFilterComposer(
              $db: $db,
              $table: $db.appSettings,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }

  Expression<bool> blacklistsRefs(
      Expression<bool> Function($$BlacklistsTableFilterComposer f) f) {
    final $$BlacklistsTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.blacklists,
        getReferencedColumn: (t) => t.profileId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BlacklistsTableFilterComposer(
              $db: $db,
              $table: $db.blacklists,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }

  Expression<bool> feedSessionsRefs(
      Expression<bool> Function($$FeedSessionsTableFilterComposer f) f) {
    final $$FeedSessionsTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.feedSessions,
        getReferencedColumn: (t) => t.profileId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$FeedSessionsTableFilterComposer(
              $db: $db,
              $table: $db.feedSessions,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$ProfilesTableOrderingComposer
    extends Composer<_$KitsuDatabase, $ProfilesTable> {
  $$ProfilesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get username => $composableBuilder(
      column: $table.username, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get authType => $composableBuilder(
      column: $table.authType, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get secureStorageKey => $composableBuilder(
      column: $table.secureStorageKey,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get sortOrder => $composableBuilder(
      column: $table.sortOrder, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get alwaysIncludeTagsJson => $composableBuilder(
      column: $table.alwaysIncludeTagsJson,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get customSettingsJson => $composableBuilder(
      column: $table.customSettingsJson,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get sourceProfileId => $composableBuilder(
      column: $table.sourceProfileId,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnOrderings(column));

  $$ServersTableOrderingComposer get serverId {
    final $$ServersTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.serverId,
        referencedTable: $db.servers,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ServersTableOrderingComposer(
              $db: $db,
              $table: $db.servers,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$ProfilesTableAnnotationComposer
    extends Composer<_$KitsuDatabase, $ProfilesTable> {
  $$ProfilesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get username =>
      $composableBuilder(column: $table.username, builder: (column) => column);

  GeneratedColumnWithTypeConverter<AuthType, String> get authType =>
      $composableBuilder(column: $table.authType, builder: (column) => column);

  GeneratedColumn<String> get secureStorageKey => $composableBuilder(
      column: $table.secureStorageKey, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<String> get alwaysIncludeTagsJson => $composableBuilder(
      column: $table.alwaysIncludeTagsJson, builder: (column) => column);

  GeneratedColumn<String> get customSettingsJson => $composableBuilder(
      column: $table.customSettingsJson, builder: (column) => column);

  GeneratedColumn<int> get sourceProfileId => $composableBuilder(
      column: $table.sourceProfileId, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  $$ServersTableAnnotationComposer get serverId {
    final $$ServersTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.serverId,
        referencedTable: $db.servers,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ServersTableAnnotationComposer(
              $db: $db,
              $table: $db.servers,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  Expression<T> bookmarksRefs<T extends Object>(
      Expression<T> Function($$BookmarksTableAnnotationComposer a) f) {
    final $$BookmarksTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.bookmarks,
        getReferencedColumn: (t) => t.profileId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BookmarksTableAnnotationComposer(
              $db: $db,
              $table: $db.bookmarks,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }

  Expression<T> appSettingsRefs<T extends Object>(
      Expression<T> Function($$AppSettingsTableAnnotationComposer a) f) {
    final $$AppSettingsTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.appSettings,
        getReferencedColumn: (t) => t.activeProfileId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$AppSettingsTableAnnotationComposer(
              $db: $db,
              $table: $db.appSettings,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }

  Expression<T> blacklistsRefs<T extends Object>(
      Expression<T> Function($$BlacklistsTableAnnotationComposer a) f) {
    final $$BlacklistsTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.blacklists,
        getReferencedColumn: (t) => t.profileId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BlacklistsTableAnnotationComposer(
              $db: $db,
              $table: $db.blacklists,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }

  Expression<T> feedSessionsRefs<T extends Object>(
      Expression<T> Function($$FeedSessionsTableAnnotationComposer a) f) {
    final $$FeedSessionsTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.feedSessions,
        getReferencedColumn: (t) => t.profileId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$FeedSessionsTableAnnotationComposer(
              $db: $db,
              $table: $db.feedSessions,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$ProfilesTableTableManager extends RootTableManager<
    _$KitsuDatabase,
    $ProfilesTable,
    Profile,
    $$ProfilesTableFilterComposer,
    $$ProfilesTableOrderingComposer,
    $$ProfilesTableAnnotationComposer,
    $$ProfilesTableCreateCompanionBuilder,
    $$ProfilesTableUpdateCompanionBuilder,
    (Profile, $$ProfilesTableReferences),
    Profile,
    PrefetchHooks Function(
        {bool serverId,
        bool bookmarksRefs,
        bool appSettingsRefs,
        bool blacklistsRefs,
        bool feedSessionsRefs})> {
  $$ProfilesTableTableManager(_$KitsuDatabase db, $ProfilesTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ProfilesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ProfilesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ProfilesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<int> serverId = const Value.absent(),
            Value<String> name = const Value.absent(),
            Value<String?> username = const Value.absent(),
            Value<AuthType> authType = const Value.absent(),
            Value<String?> secureStorageKey = const Value.absent(),
            Value<int> sortOrder = const Value.absent(),
            Value<String?> alwaysIncludeTagsJson = const Value.absent(),
            Value<String?> customSettingsJson = const Value.absent(),
            Value<int?> sourceProfileId = const Value.absent(),
            Value<DateTime> createdAt = const Value.absent(),
            Value<DateTime> updatedAt = const Value.absent(),
          }) =>
              ProfilesCompanion(
            id: id,
            serverId: serverId,
            name: name,
            username: username,
            authType: authType,
            secureStorageKey: secureStorageKey,
            sortOrder: sortOrder,
            alwaysIncludeTagsJson: alwaysIncludeTagsJson,
            customSettingsJson: customSettingsJson,
            sourceProfileId: sourceProfileId,
            createdAt: createdAt,
            updatedAt: updatedAt,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required int serverId,
            required String name,
            Value<String?> username = const Value.absent(),
            Value<AuthType> authType = const Value.absent(),
            Value<String?> secureStorageKey = const Value.absent(),
            Value<int> sortOrder = const Value.absent(),
            Value<String?> alwaysIncludeTagsJson = const Value.absent(),
            Value<String?> customSettingsJson = const Value.absent(),
            Value<int?> sourceProfileId = const Value.absent(),
            Value<DateTime> createdAt = const Value.absent(),
            Value<DateTime> updatedAt = const Value.absent(),
          }) =>
              ProfilesCompanion.insert(
            id: id,
            serverId: serverId,
            name: name,
            username: username,
            authType: authType,
            secureStorageKey: secureStorageKey,
            sortOrder: sortOrder,
            alwaysIncludeTagsJson: alwaysIncludeTagsJson,
            customSettingsJson: customSettingsJson,
            sourceProfileId: sourceProfileId,
            createdAt: createdAt,
            updatedAt: updatedAt,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) =>
                  (e.readTable(table), $$ProfilesTableReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: (
              {serverId = false,
              bookmarksRefs = false,
              appSettingsRefs = false,
              blacklistsRefs = false,
              feedSessionsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (bookmarksRefs) db.bookmarks,
                if (appSettingsRefs) db.appSettings,
                if (blacklistsRefs) db.blacklists,
                if (feedSessionsRefs) db.feedSessions
              ],
              addJoins: <
                  T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic>>(state) {
                if (serverId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.serverId,
                    referencedTable:
                        $$ProfilesTableReferences._serverIdTable(db),
                    referencedColumn:
                        $$ProfilesTableReferences._serverIdTable(db).id,
                  ) as T;
                }

                return state;
              },
              getPrefetchedDataCallback: (items) async {
                return [
                  if (bookmarksRefs)
                    await $_getPrefetchedData(
                        currentTable: table,
                        referencedTable:
                            $$ProfilesTableReferences._bookmarksRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$ProfilesTableReferences(db, table, p0)
                                .bookmarksRefs,
                        referencedItemsForCurrentItem:
                            (item, referencedItems) => referencedItems
                                .where((e) => e.profileId == item.id),
                        typedResults: items),
                  if (appSettingsRefs)
                    await $_getPrefetchedData(
                        currentTable: table,
                        referencedTable:
                            $$ProfilesTableReferences._appSettingsRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$ProfilesTableReferences(db, table, p0)
                                .appSettingsRefs,
                        referencedItemsForCurrentItem:
                            (item, referencedItems) => referencedItems
                                .where((e) => e.activeProfileId == item.id),
                        typedResults: items),
                  if (blacklistsRefs)
                    await $_getPrefetchedData(
                        currentTable: table,
                        referencedTable:
                            $$ProfilesTableReferences._blacklistsRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$ProfilesTableReferences(db, table, p0)
                                .blacklistsRefs,
                        referencedItemsForCurrentItem:
                            (item, referencedItems) => referencedItems
                                .where((e) => e.profileId == item.id),
                        typedResults: items),
                  if (feedSessionsRefs)
                    await $_getPrefetchedData(
                        currentTable: table,
                        referencedTable: $$ProfilesTableReferences
                            ._feedSessionsRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$ProfilesTableReferences(db, table, p0)
                                .feedSessionsRefs,
                        referencedItemsForCurrentItem:
                            (item, referencedItems) => referencedItems
                                .where((e) => e.profileId == item.id),
                        typedResults: items)
                ];
              },
            );
          },
        ));
}

typedef $$ProfilesTableProcessedTableManager = ProcessedTableManager<
    _$KitsuDatabase,
    $ProfilesTable,
    Profile,
    $$ProfilesTableFilterComposer,
    $$ProfilesTableOrderingComposer,
    $$ProfilesTableAnnotationComposer,
    $$ProfilesTableCreateCompanionBuilder,
    $$ProfilesTableUpdateCompanionBuilder,
    (Profile, $$ProfilesTableReferences),
    Profile,
    PrefetchHooks Function(
        {bool serverId,
        bool bookmarksRefs,
        bool appSettingsRefs,
        bool blacklistsRefs,
        bool feedSessionsRefs})>;
typedef $$BookmarksTableCreateCompanionBuilder = BookmarksCompanion Function({
  Value<int> id,
  required int profileId,
  required String postId,
  Value<String?> md5,
  Value<String?> sourceUrl,
  Value<String?> realSourceUrl,
  Value<String?> mediaFormat,
  Value<double?> width,
  Value<double?> height,
  Value<String> tagsJson,
  Value<String?> metadataJson,
  Value<String?> cachedThumbnailUrl,
  Value<String?> cachedSampleUrl,
  Value<String?> cachedOriginalUrl,
  Value<DateTime> addedAt,
  Value<DateTime> updatedAt,
});
typedef $$BookmarksTableUpdateCompanionBuilder = BookmarksCompanion Function({
  Value<int> id,
  Value<int> profileId,
  Value<String> postId,
  Value<String?> md5,
  Value<String?> sourceUrl,
  Value<String?> realSourceUrl,
  Value<String?> mediaFormat,
  Value<double?> width,
  Value<double?> height,
  Value<String> tagsJson,
  Value<String?> metadataJson,
  Value<String?> cachedThumbnailUrl,
  Value<String?> cachedSampleUrl,
  Value<String?> cachedOriginalUrl,
  Value<DateTime> addedAt,
  Value<DateTime> updatedAt,
});

final class $$BookmarksTableReferences
    extends BaseReferences<_$KitsuDatabase, $BookmarksTable, Bookmark> {
  $$BookmarksTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ProfilesTable _profileIdTable(_$KitsuDatabase db) =>
      db.profiles.createAlias(
          $_aliasNameGenerator(db.bookmarks.profileId, db.profiles.id));

  $$ProfilesTableProcessedTableManager get profileId {
    final manager = $$ProfilesTableTableManager($_db, $_db.profiles)
        .filter((f) => f.id($_item.profileId));
    final item = $_typedResult.readTableOrNull(_profileIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }

  static MultiTypedResultKey<$BookmarkFolderItemsTable,
      List<BookmarkFolderItem>> _bookmarkFolderItemsRefsTable(
          _$KitsuDatabase db) =>
      MultiTypedResultKey.fromTable(db.bookmarkFolderItems,
          aliasName: $_aliasNameGenerator(
              db.bookmarks.id, db.bookmarkFolderItems.bookmarkId));

  $$BookmarkFolderItemsTableProcessedTableManager get bookmarkFolderItemsRefs {
    final manager =
        $$BookmarkFolderItemsTableTableManager($_db, $_db.bookmarkFolderItems)
            .filter((f) => f.bookmarkId.id($_item.id));

    final cache =
        $_typedResult.readTableOrNull(_bookmarkFolderItemsRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }
}

class $$BookmarksTableFilterComposer
    extends Composer<_$KitsuDatabase, $BookmarksTable> {
  $$BookmarksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get postId => $composableBuilder(
      column: $table.postId, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get md5 => $composableBuilder(
      column: $table.md5, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get sourceUrl => $composableBuilder(
      column: $table.sourceUrl, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get realSourceUrl => $composableBuilder(
      column: $table.realSourceUrl, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get mediaFormat => $composableBuilder(
      column: $table.mediaFormat, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get width => $composableBuilder(
      column: $table.width, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get height => $composableBuilder(
      column: $table.height, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get tagsJson => $composableBuilder(
      column: $table.tagsJson, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get metadataJson => $composableBuilder(
      column: $table.metadataJson, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get cachedThumbnailUrl => $composableBuilder(
      column: $table.cachedThumbnailUrl,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get cachedSampleUrl => $composableBuilder(
      column: $table.cachedSampleUrl,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get cachedOriginalUrl => $composableBuilder(
      column: $table.cachedOriginalUrl,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get addedAt => $composableBuilder(
      column: $table.addedAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnFilters(column));

  $$ProfilesTableFilterComposer get profileId {
    final $$ProfilesTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.profileId,
        referencedTable: $db.profiles,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ProfilesTableFilterComposer(
              $db: $db,
              $table: $db.profiles,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  Expression<bool> bookmarkFolderItemsRefs(
      Expression<bool> Function($$BookmarkFolderItemsTableFilterComposer f) f) {
    final $$BookmarkFolderItemsTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.bookmarkFolderItems,
        getReferencedColumn: (t) => t.bookmarkId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BookmarkFolderItemsTableFilterComposer(
              $db: $db,
              $table: $db.bookmarkFolderItems,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$BookmarksTableOrderingComposer
    extends Composer<_$KitsuDatabase, $BookmarksTable> {
  $$BookmarksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get postId => $composableBuilder(
      column: $table.postId, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get md5 => $composableBuilder(
      column: $table.md5, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get sourceUrl => $composableBuilder(
      column: $table.sourceUrl, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get realSourceUrl => $composableBuilder(
      column: $table.realSourceUrl,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get mediaFormat => $composableBuilder(
      column: $table.mediaFormat, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get width => $composableBuilder(
      column: $table.width, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get height => $composableBuilder(
      column: $table.height, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get tagsJson => $composableBuilder(
      column: $table.tagsJson, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get metadataJson => $composableBuilder(
      column: $table.metadataJson,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get cachedThumbnailUrl => $composableBuilder(
      column: $table.cachedThumbnailUrl,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get cachedSampleUrl => $composableBuilder(
      column: $table.cachedSampleUrl,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get cachedOriginalUrl => $composableBuilder(
      column: $table.cachedOriginalUrl,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get addedAt => $composableBuilder(
      column: $table.addedAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnOrderings(column));

  $$ProfilesTableOrderingComposer get profileId {
    final $$ProfilesTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.profileId,
        referencedTable: $db.profiles,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ProfilesTableOrderingComposer(
              $db: $db,
              $table: $db.profiles,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$BookmarksTableAnnotationComposer
    extends Composer<_$KitsuDatabase, $BookmarksTable> {
  $$BookmarksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get postId =>
      $composableBuilder(column: $table.postId, builder: (column) => column);

  GeneratedColumn<String> get md5 =>
      $composableBuilder(column: $table.md5, builder: (column) => column);

  GeneratedColumn<String> get sourceUrl =>
      $composableBuilder(column: $table.sourceUrl, builder: (column) => column);

  GeneratedColumn<String> get realSourceUrl => $composableBuilder(
      column: $table.realSourceUrl, builder: (column) => column);

  GeneratedColumn<String> get mediaFormat => $composableBuilder(
      column: $table.mediaFormat, builder: (column) => column);

  GeneratedColumn<double> get width =>
      $composableBuilder(column: $table.width, builder: (column) => column);

  GeneratedColumn<double> get height =>
      $composableBuilder(column: $table.height, builder: (column) => column);

  GeneratedColumn<String> get tagsJson =>
      $composableBuilder(column: $table.tagsJson, builder: (column) => column);

  GeneratedColumn<String> get metadataJson => $composableBuilder(
      column: $table.metadataJson, builder: (column) => column);

  GeneratedColumn<String> get cachedThumbnailUrl => $composableBuilder(
      column: $table.cachedThumbnailUrl, builder: (column) => column);

  GeneratedColumn<String> get cachedSampleUrl => $composableBuilder(
      column: $table.cachedSampleUrl, builder: (column) => column);

  GeneratedColumn<String> get cachedOriginalUrl => $composableBuilder(
      column: $table.cachedOriginalUrl, builder: (column) => column);

  GeneratedColumn<DateTime> get addedAt =>
      $composableBuilder(column: $table.addedAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  $$ProfilesTableAnnotationComposer get profileId {
    final $$ProfilesTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.profileId,
        referencedTable: $db.profiles,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ProfilesTableAnnotationComposer(
              $db: $db,
              $table: $db.profiles,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  Expression<T> bookmarkFolderItemsRefs<T extends Object>(
      Expression<T> Function($$BookmarkFolderItemsTableAnnotationComposer a)
          f) {
    final $$BookmarkFolderItemsTableAnnotationComposer composer =
        $composerBuilder(
            composer: this,
            getCurrentColumn: (t) => t.id,
            referencedTable: $db.bookmarkFolderItems,
            getReferencedColumn: (t) => t.bookmarkId,
            builder: (joinBuilder,
                    {$addJoinBuilderToRootComposer,
                    $removeJoinBuilderFromRootComposer}) =>
                $$BookmarkFolderItemsTableAnnotationComposer(
                  $db: $db,
                  $table: $db.bookmarkFolderItems,
                  $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                  joinBuilder: joinBuilder,
                  $removeJoinBuilderFromRootComposer:
                      $removeJoinBuilderFromRootComposer,
                ));
    return f(composer);
  }
}

class $$BookmarksTableTableManager extends RootTableManager<
    _$KitsuDatabase,
    $BookmarksTable,
    Bookmark,
    $$BookmarksTableFilterComposer,
    $$BookmarksTableOrderingComposer,
    $$BookmarksTableAnnotationComposer,
    $$BookmarksTableCreateCompanionBuilder,
    $$BookmarksTableUpdateCompanionBuilder,
    (Bookmark, $$BookmarksTableReferences),
    Bookmark,
    PrefetchHooks Function({bool profileId, bool bookmarkFolderItemsRefs})> {
  $$BookmarksTableTableManager(_$KitsuDatabase db, $BookmarksTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$BookmarksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$BookmarksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$BookmarksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<int> profileId = const Value.absent(),
            Value<String> postId = const Value.absent(),
            Value<String?> md5 = const Value.absent(),
            Value<String?> sourceUrl = const Value.absent(),
            Value<String?> realSourceUrl = const Value.absent(),
            Value<String?> mediaFormat = const Value.absent(),
            Value<double?> width = const Value.absent(),
            Value<double?> height = const Value.absent(),
            Value<String> tagsJson = const Value.absent(),
            Value<String?> metadataJson = const Value.absent(),
            Value<String?> cachedThumbnailUrl = const Value.absent(),
            Value<String?> cachedSampleUrl = const Value.absent(),
            Value<String?> cachedOriginalUrl = const Value.absent(),
            Value<DateTime> addedAt = const Value.absent(),
            Value<DateTime> updatedAt = const Value.absent(),
          }) =>
              BookmarksCompanion(
            id: id,
            profileId: profileId,
            postId: postId,
            md5: md5,
            sourceUrl: sourceUrl,
            realSourceUrl: realSourceUrl,
            mediaFormat: mediaFormat,
            width: width,
            height: height,
            tagsJson: tagsJson,
            metadataJson: metadataJson,
            cachedThumbnailUrl: cachedThumbnailUrl,
            cachedSampleUrl: cachedSampleUrl,
            cachedOriginalUrl: cachedOriginalUrl,
            addedAt: addedAt,
            updatedAt: updatedAt,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required int profileId,
            required String postId,
            Value<String?> md5 = const Value.absent(),
            Value<String?> sourceUrl = const Value.absent(),
            Value<String?> realSourceUrl = const Value.absent(),
            Value<String?> mediaFormat = const Value.absent(),
            Value<double?> width = const Value.absent(),
            Value<double?> height = const Value.absent(),
            Value<String> tagsJson = const Value.absent(),
            Value<String?> metadataJson = const Value.absent(),
            Value<String?> cachedThumbnailUrl = const Value.absent(),
            Value<String?> cachedSampleUrl = const Value.absent(),
            Value<String?> cachedOriginalUrl = const Value.absent(),
            Value<DateTime> addedAt = const Value.absent(),
            Value<DateTime> updatedAt = const Value.absent(),
          }) =>
              BookmarksCompanion.insert(
            id: id,
            profileId: profileId,
            postId: postId,
            md5: md5,
            sourceUrl: sourceUrl,
            realSourceUrl: realSourceUrl,
            mediaFormat: mediaFormat,
            width: width,
            height: height,
            tagsJson: tagsJson,
            metadataJson: metadataJson,
            cachedThumbnailUrl: cachedThumbnailUrl,
            cachedSampleUrl: cachedSampleUrl,
            cachedOriginalUrl: cachedOriginalUrl,
            addedAt: addedAt,
            updatedAt: updatedAt,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable(table),
                    $$BookmarksTableReferences(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: (
              {profileId = false, bookmarkFolderItemsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (bookmarkFolderItemsRefs) db.bookmarkFolderItems
              ],
              addJoins: <
                  T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic>>(state) {
                if (profileId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.profileId,
                    referencedTable:
                        $$BookmarksTableReferences._profileIdTable(db),
                    referencedColumn:
                        $$BookmarksTableReferences._profileIdTable(db).id,
                  ) as T;
                }

                return state;
              },
              getPrefetchedDataCallback: (items) async {
                return [
                  if (bookmarkFolderItemsRefs)
                    await $_getPrefetchedData(
                        currentTable: table,
                        referencedTable: $$BookmarksTableReferences
                            ._bookmarkFolderItemsRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$BookmarksTableReferences(db, table, p0)
                                .bookmarkFolderItemsRefs,
                        referencedItemsForCurrentItem:
                            (item, referencedItems) => referencedItems
                                .where((e) => e.bookmarkId == item.id),
                        typedResults: items)
                ];
              },
            );
          },
        ));
}

typedef $$BookmarksTableProcessedTableManager = ProcessedTableManager<
    _$KitsuDatabase,
    $BookmarksTable,
    Bookmark,
    $$BookmarksTableFilterComposer,
    $$BookmarksTableOrderingComposer,
    $$BookmarksTableAnnotationComposer,
    $$BookmarksTableCreateCompanionBuilder,
    $$BookmarksTableUpdateCompanionBuilder,
    (Bookmark, $$BookmarksTableReferences),
    Bookmark,
    PrefetchHooks Function({bool profileId, bool bookmarkFolderItemsRefs})>;
typedef $$BookmarkFoldersTableCreateCompanionBuilder = BookmarkFoldersCompanion
    Function({
  Value<int> id,
  required String name,
  Value<int> sortOrder,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
});
typedef $$BookmarkFoldersTableUpdateCompanionBuilder = BookmarkFoldersCompanion
    Function({
  Value<int> id,
  Value<String> name,
  Value<int> sortOrder,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
});

final class $$BookmarkFoldersTableReferences extends BaseReferences<
    _$KitsuDatabase, $BookmarkFoldersTable, BookmarkFolder> {
  $$BookmarkFoldersTableReferences(
      super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$BookmarkFolderItemsTable,
      List<BookmarkFolderItem>> _bookmarkFolderItemsRefsTable(
          _$KitsuDatabase db) =>
      MultiTypedResultKey.fromTable(db.bookmarkFolderItems,
          aliasName: $_aliasNameGenerator(
              db.bookmarkFolders.id, db.bookmarkFolderItems.folderId));

  $$BookmarkFolderItemsTableProcessedTableManager get bookmarkFolderItemsRefs {
    final manager =
        $$BookmarkFolderItemsTableTableManager($_db, $_db.bookmarkFolderItems)
            .filter((f) => f.folderId.id($_item.id));

    final cache =
        $_typedResult.readTableOrNull(_bookmarkFolderItemsRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }
}

class $$BookmarkFoldersTableFilterComposer
    extends Composer<_$KitsuDatabase, $BookmarkFoldersTable> {
  $$BookmarkFoldersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get sortOrder => $composableBuilder(
      column: $table.sortOrder, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnFilters(column));

  Expression<bool> bookmarkFolderItemsRefs(
      Expression<bool> Function($$BookmarkFolderItemsTableFilterComposer f) f) {
    final $$BookmarkFolderItemsTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.bookmarkFolderItems,
        getReferencedColumn: (t) => t.folderId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BookmarkFolderItemsTableFilterComposer(
              $db: $db,
              $table: $db.bookmarkFolderItems,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$BookmarkFoldersTableOrderingComposer
    extends Composer<_$KitsuDatabase, $BookmarkFoldersTable> {
  $$BookmarkFoldersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get sortOrder => $composableBuilder(
      column: $table.sortOrder, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnOrderings(column));
}

class $$BookmarkFoldersTableAnnotationComposer
    extends Composer<_$KitsuDatabase, $BookmarkFoldersTable> {
  $$BookmarkFoldersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  Expression<T> bookmarkFolderItemsRefs<T extends Object>(
      Expression<T> Function($$BookmarkFolderItemsTableAnnotationComposer a)
          f) {
    final $$BookmarkFolderItemsTableAnnotationComposer composer =
        $composerBuilder(
            composer: this,
            getCurrentColumn: (t) => t.id,
            referencedTable: $db.bookmarkFolderItems,
            getReferencedColumn: (t) => t.folderId,
            builder: (joinBuilder,
                    {$addJoinBuilderToRootComposer,
                    $removeJoinBuilderFromRootComposer}) =>
                $$BookmarkFolderItemsTableAnnotationComposer(
                  $db: $db,
                  $table: $db.bookmarkFolderItems,
                  $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                  joinBuilder: joinBuilder,
                  $removeJoinBuilderFromRootComposer:
                      $removeJoinBuilderFromRootComposer,
                ));
    return f(composer);
  }
}

class $$BookmarkFoldersTableTableManager extends RootTableManager<
    _$KitsuDatabase,
    $BookmarkFoldersTable,
    BookmarkFolder,
    $$BookmarkFoldersTableFilterComposer,
    $$BookmarkFoldersTableOrderingComposer,
    $$BookmarkFoldersTableAnnotationComposer,
    $$BookmarkFoldersTableCreateCompanionBuilder,
    $$BookmarkFoldersTableUpdateCompanionBuilder,
    (BookmarkFolder, $$BookmarkFoldersTableReferences),
    BookmarkFolder,
    PrefetchHooks Function({bool bookmarkFolderItemsRefs})> {
  $$BookmarkFoldersTableTableManager(
      _$KitsuDatabase db, $BookmarkFoldersTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$BookmarkFoldersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$BookmarkFoldersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$BookmarkFoldersTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<String> name = const Value.absent(),
            Value<int> sortOrder = const Value.absent(),
            Value<DateTime> createdAt = const Value.absent(),
            Value<DateTime> updatedAt = const Value.absent(),
          }) =>
              BookmarkFoldersCompanion(
            id: id,
            name: name,
            sortOrder: sortOrder,
            createdAt: createdAt,
            updatedAt: updatedAt,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required String name,
            Value<int> sortOrder = const Value.absent(),
            Value<DateTime> createdAt = const Value.absent(),
            Value<DateTime> updatedAt = const Value.absent(),
          }) =>
              BookmarkFoldersCompanion.insert(
            id: id,
            name: name,
            sortOrder: sortOrder,
            createdAt: createdAt,
            updatedAt: updatedAt,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable(table),
                    $$BookmarkFoldersTableReferences(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: ({bookmarkFolderItemsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (bookmarkFolderItemsRefs) db.bookmarkFolderItems
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (bookmarkFolderItemsRefs)
                    await $_getPrefetchedData(
                        currentTable: table,
                        referencedTable: $$BookmarkFoldersTableReferences
                            ._bookmarkFolderItemsRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$BookmarkFoldersTableReferences(db, table, p0)
                                .bookmarkFolderItemsRefs,
                        referencedItemsForCurrentItem: (item,
                                referencedItems) =>
                            referencedItems.where((e) => e.folderId == item.id),
                        typedResults: items)
                ];
              },
            );
          },
        ));
}

typedef $$BookmarkFoldersTableProcessedTableManager = ProcessedTableManager<
    _$KitsuDatabase,
    $BookmarkFoldersTable,
    BookmarkFolder,
    $$BookmarkFoldersTableFilterComposer,
    $$BookmarkFoldersTableOrderingComposer,
    $$BookmarkFoldersTableAnnotationComposer,
    $$BookmarkFoldersTableCreateCompanionBuilder,
    $$BookmarkFoldersTableUpdateCompanionBuilder,
    (BookmarkFolder, $$BookmarkFoldersTableReferences),
    BookmarkFolder,
    PrefetchHooks Function({bool bookmarkFolderItemsRefs})>;
typedef $$BookmarkFolderItemsTableCreateCompanionBuilder
    = BookmarkFolderItemsCompanion Function({
  required int folderId,
  required int bookmarkId,
  Value<DateTime> addedAt,
  Value<int> rowid,
});
typedef $$BookmarkFolderItemsTableUpdateCompanionBuilder
    = BookmarkFolderItemsCompanion Function({
  Value<int> folderId,
  Value<int> bookmarkId,
  Value<DateTime> addedAt,
  Value<int> rowid,
});

final class $$BookmarkFolderItemsTableReferences extends BaseReferences<
    _$KitsuDatabase, $BookmarkFolderItemsTable, BookmarkFolderItem> {
  $$BookmarkFolderItemsTableReferences(
      super.$_db, super.$_table, super.$_typedResult);

  static $BookmarkFoldersTable _folderIdTable(_$KitsuDatabase db) =>
      db.bookmarkFolders.createAlias($_aliasNameGenerator(
          db.bookmarkFolderItems.folderId, db.bookmarkFolders.id));

  $$BookmarkFoldersTableProcessedTableManager get folderId {
    final manager =
        $$BookmarkFoldersTableTableManager($_db, $_db.bookmarkFolders)
            .filter((f) => f.id($_item.folderId));
    final item = $_typedResult.readTableOrNull(_folderIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }

  static $BookmarksTable _bookmarkIdTable(_$KitsuDatabase db) =>
      db.bookmarks.createAlias($_aliasNameGenerator(
          db.bookmarkFolderItems.bookmarkId, db.bookmarks.id));

  $$BookmarksTableProcessedTableManager get bookmarkId {
    final manager = $$BookmarksTableTableManager($_db, $_db.bookmarks)
        .filter((f) => f.id($_item.bookmarkId));
    final item = $_typedResult.readTableOrNull(_bookmarkIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$BookmarkFolderItemsTableFilterComposer
    extends Composer<_$KitsuDatabase, $BookmarkFolderItemsTable> {
  $$BookmarkFolderItemsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<DateTime> get addedAt => $composableBuilder(
      column: $table.addedAt, builder: (column) => ColumnFilters(column));

  $$BookmarkFoldersTableFilterComposer get folderId {
    final $$BookmarkFoldersTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.folderId,
        referencedTable: $db.bookmarkFolders,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BookmarkFoldersTableFilterComposer(
              $db: $db,
              $table: $db.bookmarkFolders,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  $$BookmarksTableFilterComposer get bookmarkId {
    final $$BookmarksTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.bookmarkId,
        referencedTable: $db.bookmarks,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BookmarksTableFilterComposer(
              $db: $db,
              $table: $db.bookmarks,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$BookmarkFolderItemsTableOrderingComposer
    extends Composer<_$KitsuDatabase, $BookmarkFolderItemsTable> {
  $$BookmarkFolderItemsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<DateTime> get addedAt => $composableBuilder(
      column: $table.addedAt, builder: (column) => ColumnOrderings(column));

  $$BookmarkFoldersTableOrderingComposer get folderId {
    final $$BookmarkFoldersTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.folderId,
        referencedTable: $db.bookmarkFolders,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BookmarkFoldersTableOrderingComposer(
              $db: $db,
              $table: $db.bookmarkFolders,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  $$BookmarksTableOrderingComposer get bookmarkId {
    final $$BookmarksTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.bookmarkId,
        referencedTable: $db.bookmarks,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BookmarksTableOrderingComposer(
              $db: $db,
              $table: $db.bookmarks,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$BookmarkFolderItemsTableAnnotationComposer
    extends Composer<_$KitsuDatabase, $BookmarkFolderItemsTable> {
  $$BookmarkFolderItemsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<DateTime> get addedAt =>
      $composableBuilder(column: $table.addedAt, builder: (column) => column);

  $$BookmarkFoldersTableAnnotationComposer get folderId {
    final $$BookmarkFoldersTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.folderId,
        referencedTable: $db.bookmarkFolders,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BookmarkFoldersTableAnnotationComposer(
              $db: $db,
              $table: $db.bookmarkFolders,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  $$BookmarksTableAnnotationComposer get bookmarkId {
    final $$BookmarksTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.bookmarkId,
        referencedTable: $db.bookmarks,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BookmarksTableAnnotationComposer(
              $db: $db,
              $table: $db.bookmarks,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$BookmarkFolderItemsTableTableManager extends RootTableManager<
    _$KitsuDatabase,
    $BookmarkFolderItemsTable,
    BookmarkFolderItem,
    $$BookmarkFolderItemsTableFilterComposer,
    $$BookmarkFolderItemsTableOrderingComposer,
    $$BookmarkFolderItemsTableAnnotationComposer,
    $$BookmarkFolderItemsTableCreateCompanionBuilder,
    $$BookmarkFolderItemsTableUpdateCompanionBuilder,
    (BookmarkFolderItem, $$BookmarkFolderItemsTableReferences),
    BookmarkFolderItem,
    PrefetchHooks Function({bool folderId, bool bookmarkId})> {
  $$BookmarkFolderItemsTableTableManager(
      _$KitsuDatabase db, $BookmarkFolderItemsTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$BookmarkFolderItemsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$BookmarkFolderItemsTableOrderingComposer(
                  $db: db, $table: table),
          createComputedFieldComposer: () =>
              $$BookmarkFolderItemsTableAnnotationComposer(
                  $db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> folderId = const Value.absent(),
            Value<int> bookmarkId = const Value.absent(),
            Value<DateTime> addedAt = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              BookmarkFolderItemsCompanion(
            folderId: folderId,
            bookmarkId: bookmarkId,
            addedAt: addedAt,
            rowid: rowid,
          ),
          createCompanionCallback: ({
            required int folderId,
            required int bookmarkId,
            Value<DateTime> addedAt = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) =>
              BookmarkFolderItemsCompanion.insert(
            folderId: folderId,
            bookmarkId: bookmarkId,
            addedAt: addedAt,
            rowid: rowid,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable(table),
                    $$BookmarkFolderItemsTableReferences(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: ({folderId = false, bookmarkId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins: <
                  T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic>>(state) {
                if (folderId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.folderId,
                    referencedTable:
                        $$BookmarkFolderItemsTableReferences._folderIdTable(db),
                    referencedColumn: $$BookmarkFolderItemsTableReferences
                        ._folderIdTable(db)
                        .id,
                  ) as T;
                }
                if (bookmarkId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.bookmarkId,
                    referencedTable: $$BookmarkFolderItemsTableReferences
                        ._bookmarkIdTable(db),
                    referencedColumn: $$BookmarkFolderItemsTableReferences
                        ._bookmarkIdTable(db)
                        .id,
                  ) as T;
                }

                return state;
              },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ));
}

typedef $$BookmarkFolderItemsTableProcessedTableManager = ProcessedTableManager<
    _$KitsuDatabase,
    $BookmarkFolderItemsTable,
    BookmarkFolderItem,
    $$BookmarkFolderItemsTableFilterComposer,
    $$BookmarkFolderItemsTableOrderingComposer,
    $$BookmarkFolderItemsTableAnnotationComposer,
    $$BookmarkFolderItemsTableCreateCompanionBuilder,
    $$BookmarkFolderItemsTableUpdateCompanionBuilder,
    (BookmarkFolderItem, $$BookmarkFolderItemsTableReferences),
    BookmarkFolderItem,
    PrefetchHooks Function({bool folderId, bool bookmarkId})>;
typedef $$AppSettingsTableCreateCompanionBuilder = AppSettingsCompanion
    Function({
  Value<int> id,
  Value<String> themeMode,
  Value<String> colorPalette,
  Value<int?> activeProfileId,
  Value<String> activeIconSkin,
  Value<String> feedSettingsJson,
  Value<String> viewerSettingsJson,
  Value<String> searchSettingsJson,
  Value<String> cacheSettingsJson,
  Value<String> downloadSettingsJson,
  Value<String?> localeCode,
  Value<DateTime> updatedAt,
});
typedef $$AppSettingsTableUpdateCompanionBuilder = AppSettingsCompanion
    Function({
  Value<int> id,
  Value<String> themeMode,
  Value<String> colorPalette,
  Value<int?> activeProfileId,
  Value<String> activeIconSkin,
  Value<String> feedSettingsJson,
  Value<String> viewerSettingsJson,
  Value<String> searchSettingsJson,
  Value<String> cacheSettingsJson,
  Value<String> downloadSettingsJson,
  Value<String?> localeCode,
  Value<DateTime> updatedAt,
});

final class $$AppSettingsTableReferences
    extends BaseReferences<_$KitsuDatabase, $AppSettingsTable, AppSetting> {
  $$AppSettingsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ProfilesTable _activeProfileIdTable(_$KitsuDatabase db) =>
      db.profiles.createAlias(
          $_aliasNameGenerator(db.appSettings.activeProfileId, db.profiles.id));

  $$ProfilesTableProcessedTableManager? get activeProfileId {
    if ($_item.activeProfileId == null) return null;
    final manager = $$ProfilesTableTableManager($_db, $_db.profiles)
        .filter((f) => f.id($_item.activeProfileId!));
    final item = $_typedResult.readTableOrNull(_activeProfileIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$AppSettingsTableFilterComposer
    extends Composer<_$KitsuDatabase, $AppSettingsTable> {
  $$AppSettingsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get themeMode => $composableBuilder(
      column: $table.themeMode, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get colorPalette => $composableBuilder(
      column: $table.colorPalette, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get activeIconSkin => $composableBuilder(
      column: $table.activeIconSkin,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get feedSettingsJson => $composableBuilder(
      column: $table.feedSettingsJson,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get viewerSettingsJson => $composableBuilder(
      column: $table.viewerSettingsJson,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get searchSettingsJson => $composableBuilder(
      column: $table.searchSettingsJson,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get cacheSettingsJson => $composableBuilder(
      column: $table.cacheSettingsJson,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get downloadSettingsJson => $composableBuilder(
      column: $table.downloadSettingsJson,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get localeCode => $composableBuilder(
      column: $table.localeCode, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnFilters(column));

  $$ProfilesTableFilterComposer get activeProfileId {
    final $$ProfilesTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.activeProfileId,
        referencedTable: $db.profiles,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ProfilesTableFilterComposer(
              $db: $db,
              $table: $db.profiles,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$AppSettingsTableOrderingComposer
    extends Composer<_$KitsuDatabase, $AppSettingsTable> {
  $$AppSettingsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get themeMode => $composableBuilder(
      column: $table.themeMode, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get colorPalette => $composableBuilder(
      column: $table.colorPalette,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get activeIconSkin => $composableBuilder(
      column: $table.activeIconSkin,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get feedSettingsJson => $composableBuilder(
      column: $table.feedSettingsJson,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get viewerSettingsJson => $composableBuilder(
      column: $table.viewerSettingsJson,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get searchSettingsJson => $composableBuilder(
      column: $table.searchSettingsJson,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get cacheSettingsJson => $composableBuilder(
      column: $table.cacheSettingsJson,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get downloadSettingsJson => $composableBuilder(
      column: $table.downloadSettingsJson,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get localeCode => $composableBuilder(
      column: $table.localeCode, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnOrderings(column));

  $$ProfilesTableOrderingComposer get activeProfileId {
    final $$ProfilesTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.activeProfileId,
        referencedTable: $db.profiles,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ProfilesTableOrderingComposer(
              $db: $db,
              $table: $db.profiles,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$AppSettingsTableAnnotationComposer
    extends Composer<_$KitsuDatabase, $AppSettingsTable> {
  $$AppSettingsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get themeMode =>
      $composableBuilder(column: $table.themeMode, builder: (column) => column);

  GeneratedColumn<String> get colorPalette => $composableBuilder(
      column: $table.colorPalette, builder: (column) => column);

  GeneratedColumn<String> get activeIconSkin => $composableBuilder(
      column: $table.activeIconSkin, builder: (column) => column);

  GeneratedColumn<String> get feedSettingsJson => $composableBuilder(
      column: $table.feedSettingsJson, builder: (column) => column);

  GeneratedColumn<String> get viewerSettingsJson => $composableBuilder(
      column: $table.viewerSettingsJson, builder: (column) => column);

  GeneratedColumn<String> get searchSettingsJson => $composableBuilder(
      column: $table.searchSettingsJson, builder: (column) => column);

  GeneratedColumn<String> get cacheSettingsJson => $composableBuilder(
      column: $table.cacheSettingsJson, builder: (column) => column);

  GeneratedColumn<String> get downloadSettingsJson => $composableBuilder(
      column: $table.downloadSettingsJson, builder: (column) => column);

  GeneratedColumn<String> get localeCode => $composableBuilder(
      column: $table.localeCode, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  $$ProfilesTableAnnotationComposer get activeProfileId {
    final $$ProfilesTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.activeProfileId,
        referencedTable: $db.profiles,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ProfilesTableAnnotationComposer(
              $db: $db,
              $table: $db.profiles,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$AppSettingsTableTableManager extends RootTableManager<
    _$KitsuDatabase,
    $AppSettingsTable,
    AppSetting,
    $$AppSettingsTableFilterComposer,
    $$AppSettingsTableOrderingComposer,
    $$AppSettingsTableAnnotationComposer,
    $$AppSettingsTableCreateCompanionBuilder,
    $$AppSettingsTableUpdateCompanionBuilder,
    (AppSetting, $$AppSettingsTableReferences),
    AppSetting,
    PrefetchHooks Function({bool activeProfileId})> {
  $$AppSettingsTableTableManager(_$KitsuDatabase db, $AppSettingsTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AppSettingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AppSettingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AppSettingsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<String> themeMode = const Value.absent(),
            Value<String> colorPalette = const Value.absent(),
            Value<int?> activeProfileId = const Value.absent(),
            Value<String> activeIconSkin = const Value.absent(),
            Value<String> feedSettingsJson = const Value.absent(),
            Value<String> viewerSettingsJson = const Value.absent(),
            Value<String> searchSettingsJson = const Value.absent(),
            Value<String> cacheSettingsJson = const Value.absent(),
            Value<String> downloadSettingsJson = const Value.absent(),
            Value<String?> localeCode = const Value.absent(),
            Value<DateTime> updatedAt = const Value.absent(),
          }) =>
              AppSettingsCompanion(
            id: id,
            themeMode: themeMode,
            colorPalette: colorPalette,
            activeProfileId: activeProfileId,
            activeIconSkin: activeIconSkin,
            feedSettingsJson: feedSettingsJson,
            viewerSettingsJson: viewerSettingsJson,
            searchSettingsJson: searchSettingsJson,
            cacheSettingsJson: cacheSettingsJson,
            downloadSettingsJson: downloadSettingsJson,
            localeCode: localeCode,
            updatedAt: updatedAt,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<String> themeMode = const Value.absent(),
            Value<String> colorPalette = const Value.absent(),
            Value<int?> activeProfileId = const Value.absent(),
            Value<String> activeIconSkin = const Value.absent(),
            Value<String> feedSettingsJson = const Value.absent(),
            Value<String> viewerSettingsJson = const Value.absent(),
            Value<String> searchSettingsJson = const Value.absent(),
            Value<String> cacheSettingsJson = const Value.absent(),
            Value<String> downloadSettingsJson = const Value.absent(),
            Value<String?> localeCode = const Value.absent(),
            Value<DateTime> updatedAt = const Value.absent(),
          }) =>
              AppSettingsCompanion.insert(
            id: id,
            themeMode: themeMode,
            colorPalette: colorPalette,
            activeProfileId: activeProfileId,
            activeIconSkin: activeIconSkin,
            feedSettingsJson: feedSettingsJson,
            viewerSettingsJson: viewerSettingsJson,
            searchSettingsJson: searchSettingsJson,
            cacheSettingsJson: cacheSettingsJson,
            downloadSettingsJson: downloadSettingsJson,
            localeCode: localeCode,
            updatedAt: updatedAt,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable(table),
                    $$AppSettingsTableReferences(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: ({activeProfileId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins: <
                  T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic>>(state) {
                if (activeProfileId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.activeProfileId,
                    referencedTable:
                        $$AppSettingsTableReferences._activeProfileIdTable(db),
                    referencedColumn: $$AppSettingsTableReferences
                        ._activeProfileIdTable(db)
                        .id,
                  ) as T;
                }

                return state;
              },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ));
}

typedef $$AppSettingsTableProcessedTableManager = ProcessedTableManager<
    _$KitsuDatabase,
    $AppSettingsTable,
    AppSetting,
    $$AppSettingsTableFilterComposer,
    $$AppSettingsTableOrderingComposer,
    $$AppSettingsTableAnnotationComposer,
    $$AppSettingsTableCreateCompanionBuilder,
    $$AppSettingsTableUpdateCompanionBuilder,
    (AppSetting, $$AppSettingsTableReferences),
    AppSetting,
    PrefetchHooks Function({bool activeProfileId})>;
typedef $$BlacklistsTableCreateCompanionBuilder = BlacklistsCompanion Function({
  Value<int> id,
  required BlacklistScope scope,
  Value<int?> serverId,
  Value<int?> profileId,
  required String name,
  Value<bool> isEnabled,
  Value<String> combinationMode,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
});
typedef $$BlacklistsTableUpdateCompanionBuilder = BlacklistsCompanion Function({
  Value<int> id,
  Value<BlacklistScope> scope,
  Value<int?> serverId,
  Value<int?> profileId,
  Value<String> name,
  Value<bool> isEnabled,
  Value<String> combinationMode,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
});

final class $$BlacklistsTableReferences
    extends BaseReferences<_$KitsuDatabase, $BlacklistsTable, Blacklist> {
  $$BlacklistsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ServersTable _serverIdTable(_$KitsuDatabase db) => db.servers
      .createAlias($_aliasNameGenerator(db.blacklists.serverId, db.servers.id));

  $$ServersTableProcessedTableManager? get serverId {
    if ($_item.serverId == null) return null;
    final manager = $$ServersTableTableManager($_db, $_db.servers)
        .filter((f) => f.id($_item.serverId!));
    final item = $_typedResult.readTableOrNull(_serverIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }

  static $ProfilesTable _profileIdTable(_$KitsuDatabase db) =>
      db.profiles.createAlias(
          $_aliasNameGenerator(db.blacklists.profileId, db.profiles.id));

  $$ProfilesTableProcessedTableManager? get profileId {
    if ($_item.profileId == null) return null;
    final manager = $$ProfilesTableTableManager($_db, $_db.profiles)
        .filter((f) => f.id($_item.profileId!));
    final item = $_typedResult.readTableOrNull(_profileIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }

  static MultiTypedResultKey<$BlacklistRulesTable, List<BlacklistRule>>
      _blacklistRulesRefsTable(_$KitsuDatabase db) =>
          MultiTypedResultKey.fromTable(db.blacklistRules,
              aliasName: $_aliasNameGenerator(
                  db.blacklists.id, db.blacklistRules.blacklistId));

  $$BlacklistRulesTableProcessedTableManager get blacklistRulesRefs {
    final manager = $$BlacklistRulesTableTableManager($_db, $_db.blacklistRules)
        .filter((f) => f.blacklistId.id($_item.id));

    final cache = $_typedResult.readTableOrNull(_blacklistRulesRefsTable($_db));
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: cache));
  }
}

class $$BlacklistsTableFilterComposer
    extends Composer<_$KitsuDatabase, $BlacklistsTable> {
  $$BlacklistsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnWithTypeConverterFilters<BlacklistScope, BlacklistScope, String>
      get scope => $composableBuilder(
          column: $table.scope,
          builder: (column) => ColumnWithTypeConverterFilters(column));

  ColumnFilters<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get isEnabled => $composableBuilder(
      column: $table.isEnabled, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get combinationMode => $composableBuilder(
      column: $table.combinationMode,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnFilters(column));

  $$ServersTableFilterComposer get serverId {
    final $$ServersTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.serverId,
        referencedTable: $db.servers,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ServersTableFilterComposer(
              $db: $db,
              $table: $db.servers,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  $$ProfilesTableFilterComposer get profileId {
    final $$ProfilesTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.profileId,
        referencedTable: $db.profiles,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ProfilesTableFilterComposer(
              $db: $db,
              $table: $db.profiles,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  Expression<bool> blacklistRulesRefs(
      Expression<bool> Function($$BlacklistRulesTableFilterComposer f) f) {
    final $$BlacklistRulesTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.blacklistRules,
        getReferencedColumn: (t) => t.blacklistId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BlacklistRulesTableFilterComposer(
              $db: $db,
              $table: $db.blacklistRules,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$BlacklistsTableOrderingComposer
    extends Composer<_$KitsuDatabase, $BlacklistsTable> {
  $$BlacklistsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get scope => $composableBuilder(
      column: $table.scope, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get name => $composableBuilder(
      column: $table.name, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get isEnabled => $composableBuilder(
      column: $table.isEnabled, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get combinationMode => $composableBuilder(
      column: $table.combinationMode,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnOrderings(column));

  $$ServersTableOrderingComposer get serverId {
    final $$ServersTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.serverId,
        referencedTable: $db.servers,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ServersTableOrderingComposer(
              $db: $db,
              $table: $db.servers,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  $$ProfilesTableOrderingComposer get profileId {
    final $$ProfilesTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.profileId,
        referencedTable: $db.profiles,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ProfilesTableOrderingComposer(
              $db: $db,
              $table: $db.profiles,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$BlacklistsTableAnnotationComposer
    extends Composer<_$KitsuDatabase, $BlacklistsTable> {
  $$BlacklistsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumnWithTypeConverter<BlacklistScope, String> get scope =>
      $composableBuilder(column: $table.scope, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<bool> get isEnabled =>
      $composableBuilder(column: $table.isEnabled, builder: (column) => column);

  GeneratedColumn<String> get combinationMode => $composableBuilder(
      column: $table.combinationMode, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  $$ServersTableAnnotationComposer get serverId {
    final $$ServersTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.serverId,
        referencedTable: $db.servers,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ServersTableAnnotationComposer(
              $db: $db,
              $table: $db.servers,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  $$ProfilesTableAnnotationComposer get profileId {
    final $$ProfilesTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.profileId,
        referencedTable: $db.profiles,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ProfilesTableAnnotationComposer(
              $db: $db,
              $table: $db.profiles,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }

  Expression<T> blacklistRulesRefs<T extends Object>(
      Expression<T> Function($$BlacklistRulesTableAnnotationComposer a) f) {
    final $$BlacklistRulesTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.id,
        referencedTable: $db.blacklistRules,
        getReferencedColumn: (t) => t.blacklistId,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BlacklistRulesTableAnnotationComposer(
              $db: $db,
              $table: $db.blacklistRules,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return f(composer);
  }
}

class $$BlacklistsTableTableManager extends RootTableManager<
    _$KitsuDatabase,
    $BlacklistsTable,
    Blacklist,
    $$BlacklistsTableFilterComposer,
    $$BlacklistsTableOrderingComposer,
    $$BlacklistsTableAnnotationComposer,
    $$BlacklistsTableCreateCompanionBuilder,
    $$BlacklistsTableUpdateCompanionBuilder,
    (Blacklist, $$BlacklistsTableReferences),
    Blacklist,
    PrefetchHooks Function(
        {bool serverId, bool profileId, bool blacklistRulesRefs})> {
  $$BlacklistsTableTableManager(_$KitsuDatabase db, $BlacklistsTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$BlacklistsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$BlacklistsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$BlacklistsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<BlacklistScope> scope = const Value.absent(),
            Value<int?> serverId = const Value.absent(),
            Value<int?> profileId = const Value.absent(),
            Value<String> name = const Value.absent(),
            Value<bool> isEnabled = const Value.absent(),
            Value<String> combinationMode = const Value.absent(),
            Value<DateTime> createdAt = const Value.absent(),
            Value<DateTime> updatedAt = const Value.absent(),
          }) =>
              BlacklistsCompanion(
            id: id,
            scope: scope,
            serverId: serverId,
            profileId: profileId,
            name: name,
            isEnabled: isEnabled,
            combinationMode: combinationMode,
            createdAt: createdAt,
            updatedAt: updatedAt,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required BlacklistScope scope,
            Value<int?> serverId = const Value.absent(),
            Value<int?> profileId = const Value.absent(),
            required String name,
            Value<bool> isEnabled = const Value.absent(),
            Value<String> combinationMode = const Value.absent(),
            Value<DateTime> createdAt = const Value.absent(),
            Value<DateTime> updatedAt = const Value.absent(),
          }) =>
              BlacklistsCompanion.insert(
            id: id,
            scope: scope,
            serverId: serverId,
            profileId: profileId,
            name: name,
            isEnabled: isEnabled,
            combinationMode: combinationMode,
            createdAt: createdAt,
            updatedAt: updatedAt,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable(table),
                    $$BlacklistsTableReferences(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: (
              {serverId = false,
              profileId = false,
              blacklistRulesRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (blacklistRulesRefs) db.blacklistRules
              ],
              addJoins: <
                  T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic>>(state) {
                if (serverId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.serverId,
                    referencedTable:
                        $$BlacklistsTableReferences._serverIdTable(db),
                    referencedColumn:
                        $$BlacklistsTableReferences._serverIdTable(db).id,
                  ) as T;
                }
                if (profileId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.profileId,
                    referencedTable:
                        $$BlacklistsTableReferences._profileIdTable(db),
                    referencedColumn:
                        $$BlacklistsTableReferences._profileIdTable(db).id,
                  ) as T;
                }

                return state;
              },
              getPrefetchedDataCallback: (items) async {
                return [
                  if (blacklistRulesRefs)
                    await $_getPrefetchedData(
                        currentTable: table,
                        referencedTable: $$BlacklistsTableReferences
                            ._blacklistRulesRefsTable(db),
                        managerFromTypedResult: (p0) =>
                            $$BlacklistsTableReferences(db, table, p0)
                                .blacklistRulesRefs,
                        referencedItemsForCurrentItem:
                            (item, referencedItems) => referencedItems
                                .where((e) => e.blacklistId == item.id),
                        typedResults: items)
                ];
              },
            );
          },
        ));
}

typedef $$BlacklistsTableProcessedTableManager = ProcessedTableManager<
    _$KitsuDatabase,
    $BlacklistsTable,
    Blacklist,
    $$BlacklistsTableFilterComposer,
    $$BlacklistsTableOrderingComposer,
    $$BlacklistsTableAnnotationComposer,
    $$BlacklistsTableCreateCompanionBuilder,
    $$BlacklistsTableUpdateCompanionBuilder,
    (Blacklist, $$BlacklistsTableReferences),
    Blacklist,
    PrefetchHooks Function(
        {bool serverId, bool profileId, bool blacklistRulesRefs})>;
typedef $$BlacklistRulesTableCreateCompanionBuilder = BlacklistRulesCompanion
    Function({
  Value<int> id,
  required int blacklistId,
  required String expression,
  Value<bool> isEnabled,
  Value<int> sortOrder,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
});
typedef $$BlacklistRulesTableUpdateCompanionBuilder = BlacklistRulesCompanion
    Function({
  Value<int> id,
  Value<int> blacklistId,
  Value<String> expression,
  Value<bool> isEnabled,
  Value<int> sortOrder,
  Value<DateTime> createdAt,
  Value<DateTime> updatedAt,
});

final class $$BlacklistRulesTableReferences extends BaseReferences<
    _$KitsuDatabase, $BlacklistRulesTable, BlacklistRule> {
  $$BlacklistRulesTableReferences(
      super.$_db, super.$_table, super.$_typedResult);

  static $BlacklistsTable _blacklistIdTable(_$KitsuDatabase db) =>
      db.blacklists.createAlias($_aliasNameGenerator(
          db.blacklistRules.blacklistId, db.blacklists.id));

  $$BlacklistsTableProcessedTableManager get blacklistId {
    final manager = $$BlacklistsTableTableManager($_db, $_db.blacklists)
        .filter((f) => f.id($_item.blacklistId));
    final item = $_typedResult.readTableOrNull(_blacklistIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$BlacklistRulesTableFilterComposer
    extends Composer<_$KitsuDatabase, $BlacklistRulesTable> {
  $$BlacklistRulesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get expression => $composableBuilder(
      column: $table.expression, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get isEnabled => $composableBuilder(
      column: $table.isEnabled, builder: (column) => ColumnFilters(column));

  ColumnFilters<int> get sortOrder => $composableBuilder(
      column: $table.sortOrder, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnFilters(column));

  $$BlacklistsTableFilterComposer get blacklistId {
    final $$BlacklistsTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.blacklistId,
        referencedTable: $db.blacklists,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BlacklistsTableFilterComposer(
              $db: $db,
              $table: $db.blacklists,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$BlacklistRulesTableOrderingComposer
    extends Composer<_$KitsuDatabase, $BlacklistRulesTable> {
  $$BlacklistRulesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get expression => $composableBuilder(
      column: $table.expression, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get isEnabled => $composableBuilder(
      column: $table.isEnabled, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<int> get sortOrder => $composableBuilder(
      column: $table.sortOrder, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
      column: $table.createdAt, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnOrderings(column));

  $$BlacklistsTableOrderingComposer get blacklistId {
    final $$BlacklistsTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.blacklistId,
        referencedTable: $db.blacklists,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BlacklistsTableOrderingComposer(
              $db: $db,
              $table: $db.blacklists,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$BlacklistRulesTableAnnotationComposer
    extends Composer<_$KitsuDatabase, $BlacklistRulesTable> {
  $$BlacklistRulesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get expression => $composableBuilder(
      column: $table.expression, builder: (column) => column);

  GeneratedColumn<bool> get isEnabled =>
      $composableBuilder(column: $table.isEnabled, builder: (column) => column);

  GeneratedColumn<int> get sortOrder =>
      $composableBuilder(column: $table.sortOrder, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  $$BlacklistsTableAnnotationComposer get blacklistId {
    final $$BlacklistsTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.blacklistId,
        referencedTable: $db.blacklists,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$BlacklistsTableAnnotationComposer(
              $db: $db,
              $table: $db.blacklists,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$BlacklistRulesTableTableManager extends RootTableManager<
    _$KitsuDatabase,
    $BlacklistRulesTable,
    BlacklistRule,
    $$BlacklistRulesTableFilterComposer,
    $$BlacklistRulesTableOrderingComposer,
    $$BlacklistRulesTableAnnotationComposer,
    $$BlacklistRulesTableCreateCompanionBuilder,
    $$BlacklistRulesTableUpdateCompanionBuilder,
    (BlacklistRule, $$BlacklistRulesTableReferences),
    BlacklistRule,
    PrefetchHooks Function({bool blacklistId})> {
  $$BlacklistRulesTableTableManager(
      _$KitsuDatabase db, $BlacklistRulesTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$BlacklistRulesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$BlacklistRulesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$BlacklistRulesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<int> blacklistId = const Value.absent(),
            Value<String> expression = const Value.absent(),
            Value<bool> isEnabled = const Value.absent(),
            Value<int> sortOrder = const Value.absent(),
            Value<DateTime> createdAt = const Value.absent(),
            Value<DateTime> updatedAt = const Value.absent(),
          }) =>
              BlacklistRulesCompanion(
            id: id,
            blacklistId: blacklistId,
            expression: expression,
            isEnabled: isEnabled,
            sortOrder: sortOrder,
            createdAt: createdAt,
            updatedAt: updatedAt,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required int blacklistId,
            required String expression,
            Value<bool> isEnabled = const Value.absent(),
            Value<int> sortOrder = const Value.absent(),
            Value<DateTime> createdAt = const Value.absent(),
            Value<DateTime> updatedAt = const Value.absent(),
          }) =>
              BlacklistRulesCompanion.insert(
            id: id,
            blacklistId: blacklistId,
            expression: expression,
            isEnabled: isEnabled,
            sortOrder: sortOrder,
            createdAt: createdAt,
            updatedAt: updatedAt,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable(table),
                    $$BlacklistRulesTableReferences(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: ({blacklistId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins: <
                  T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic>>(state) {
                if (blacklistId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.blacklistId,
                    referencedTable:
                        $$BlacklistRulesTableReferences._blacklistIdTable(db),
                    referencedColumn: $$BlacklistRulesTableReferences
                        ._blacklistIdTable(db)
                        .id,
                  ) as T;
                }

                return state;
              },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ));
}

typedef $$BlacklistRulesTableProcessedTableManager = ProcessedTableManager<
    _$KitsuDatabase,
    $BlacklistRulesTable,
    BlacklistRule,
    $$BlacklistRulesTableFilterComposer,
    $$BlacklistRulesTableOrderingComposer,
    $$BlacklistRulesTableAnnotationComposer,
    $$BlacklistRulesTableCreateCompanionBuilder,
    $$BlacklistRulesTableUpdateCompanionBuilder,
    (BlacklistRule, $$BlacklistRulesTableReferences),
    BlacklistRule,
    PrefetchHooks Function({bool blacklistId})>;
typedef $$FeedSessionsTableCreateCompanionBuilder = FeedSessionsCompanion
    Function({
  Value<int> id,
  required int profileId,
  Value<String> searchQuery,
  Value<String?> sortMode,
  Value<String?> filtersJson,
  Value<String?> paginationCursor,
  Value<String?> visiblePostId,
  Value<double> scrollOffset,
  Value<String?> snapshotPostsJson,
  Value<DateTime> updatedAt,
});
typedef $$FeedSessionsTableUpdateCompanionBuilder = FeedSessionsCompanion
    Function({
  Value<int> id,
  Value<int> profileId,
  Value<String> searchQuery,
  Value<String?> sortMode,
  Value<String?> filtersJson,
  Value<String?> paginationCursor,
  Value<String?> visiblePostId,
  Value<double> scrollOffset,
  Value<String?> snapshotPostsJson,
  Value<DateTime> updatedAt,
});

final class $$FeedSessionsTableReferences
    extends BaseReferences<_$KitsuDatabase, $FeedSessionsTable, FeedSession> {
  $$FeedSessionsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ProfilesTable _profileIdTable(_$KitsuDatabase db) =>
      db.profiles.createAlias(
          $_aliasNameGenerator(db.feedSessions.profileId, db.profiles.id));

  $$ProfilesTableProcessedTableManager get profileId {
    final manager = $$ProfilesTableTableManager($_db, $_db.profiles)
        .filter((f) => f.id($_item.profileId));
    final item = $_typedResult.readTableOrNull(_profileIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
        manager.$state.copyWith(prefetchedData: [item]));
  }
}

class $$FeedSessionsTableFilterComposer
    extends Composer<_$KitsuDatabase, $FeedSessionsTable> {
  $$FeedSessionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get searchQuery => $composableBuilder(
      column: $table.searchQuery, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get sortMode => $composableBuilder(
      column: $table.sortMode, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get filtersJson => $composableBuilder(
      column: $table.filtersJson, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get paginationCursor => $composableBuilder(
      column: $table.paginationCursor,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get visiblePostId => $composableBuilder(
      column: $table.visiblePostId, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get scrollOffset => $composableBuilder(
      column: $table.scrollOffset, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get snapshotPostsJson => $composableBuilder(
      column: $table.snapshotPostsJson,
      builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnFilters(column));

  $$ProfilesTableFilterComposer get profileId {
    final $$ProfilesTableFilterComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.profileId,
        referencedTable: $db.profiles,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ProfilesTableFilterComposer(
              $db: $db,
              $table: $db.profiles,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$FeedSessionsTableOrderingComposer
    extends Composer<_$KitsuDatabase, $FeedSessionsTable> {
  $$FeedSessionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get searchQuery => $composableBuilder(
      column: $table.searchQuery, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get sortMode => $composableBuilder(
      column: $table.sortMode, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get filtersJson => $composableBuilder(
      column: $table.filtersJson, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get paginationCursor => $composableBuilder(
      column: $table.paginationCursor,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get visiblePostId => $composableBuilder(
      column: $table.visiblePostId,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get scrollOffset => $composableBuilder(
      column: $table.scrollOffset,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get snapshotPostsJson => $composableBuilder(
      column: $table.snapshotPostsJson,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
      column: $table.updatedAt, builder: (column) => ColumnOrderings(column));

  $$ProfilesTableOrderingComposer get profileId {
    final $$ProfilesTableOrderingComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.profileId,
        referencedTable: $db.profiles,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ProfilesTableOrderingComposer(
              $db: $db,
              $table: $db.profiles,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$FeedSessionsTableAnnotationComposer
    extends Composer<_$KitsuDatabase, $FeedSessionsTable> {
  $$FeedSessionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get searchQuery => $composableBuilder(
      column: $table.searchQuery, builder: (column) => column);

  GeneratedColumn<String> get sortMode =>
      $composableBuilder(column: $table.sortMode, builder: (column) => column);

  GeneratedColumn<String> get filtersJson => $composableBuilder(
      column: $table.filtersJson, builder: (column) => column);

  GeneratedColumn<String> get paginationCursor => $composableBuilder(
      column: $table.paginationCursor, builder: (column) => column);

  GeneratedColumn<String> get visiblePostId => $composableBuilder(
      column: $table.visiblePostId, builder: (column) => column);

  GeneratedColumn<double> get scrollOffset => $composableBuilder(
      column: $table.scrollOffset, builder: (column) => column);

  GeneratedColumn<String> get snapshotPostsJson => $composableBuilder(
      column: $table.snapshotPostsJson, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  $$ProfilesTableAnnotationComposer get profileId {
    final $$ProfilesTableAnnotationComposer composer = $composerBuilder(
        composer: this,
        getCurrentColumn: (t) => t.profileId,
        referencedTable: $db.profiles,
        getReferencedColumn: (t) => t.id,
        builder: (joinBuilder,
                {$addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer}) =>
            $$ProfilesTableAnnotationComposer(
              $db: $db,
              $table: $db.profiles,
              $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
              joinBuilder: joinBuilder,
              $removeJoinBuilderFromRootComposer:
                  $removeJoinBuilderFromRootComposer,
            ));
    return composer;
  }
}

class $$FeedSessionsTableTableManager extends RootTableManager<
    _$KitsuDatabase,
    $FeedSessionsTable,
    FeedSession,
    $$FeedSessionsTableFilterComposer,
    $$FeedSessionsTableOrderingComposer,
    $$FeedSessionsTableAnnotationComposer,
    $$FeedSessionsTableCreateCompanionBuilder,
    $$FeedSessionsTableUpdateCompanionBuilder,
    (FeedSession, $$FeedSessionsTableReferences),
    FeedSession,
    PrefetchHooks Function({bool profileId})> {
  $$FeedSessionsTableTableManager(_$KitsuDatabase db, $FeedSessionsTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$FeedSessionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$FeedSessionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$FeedSessionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<int> profileId = const Value.absent(),
            Value<String> searchQuery = const Value.absent(),
            Value<String?> sortMode = const Value.absent(),
            Value<String?> filtersJson = const Value.absent(),
            Value<String?> paginationCursor = const Value.absent(),
            Value<String?> visiblePostId = const Value.absent(),
            Value<double> scrollOffset = const Value.absent(),
            Value<String?> snapshotPostsJson = const Value.absent(),
            Value<DateTime> updatedAt = const Value.absent(),
          }) =>
              FeedSessionsCompanion(
            id: id,
            profileId: profileId,
            searchQuery: searchQuery,
            sortMode: sortMode,
            filtersJson: filtersJson,
            paginationCursor: paginationCursor,
            visiblePostId: visiblePostId,
            scrollOffset: scrollOffset,
            snapshotPostsJson: snapshotPostsJson,
            updatedAt: updatedAt,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required int profileId,
            Value<String> searchQuery = const Value.absent(),
            Value<String?> sortMode = const Value.absent(),
            Value<String?> filtersJson = const Value.absent(),
            Value<String?> paginationCursor = const Value.absent(),
            Value<String?> visiblePostId = const Value.absent(),
            Value<double> scrollOffset = const Value.absent(),
            Value<String?> snapshotPostsJson = const Value.absent(),
            Value<DateTime> updatedAt = const Value.absent(),
          }) =>
              FeedSessionsCompanion.insert(
            id: id,
            profileId: profileId,
            searchQuery: searchQuery,
            sortMode: sortMode,
            filtersJson: filtersJson,
            paginationCursor: paginationCursor,
            visiblePostId: visiblePostId,
            scrollOffset: scrollOffset,
            snapshotPostsJson: snapshotPostsJson,
            updatedAt: updatedAt,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (
                    e.readTable(table),
                    $$FeedSessionsTableReferences(db, table, e)
                  ))
              .toList(),
          prefetchHooksCallback: ({profileId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins: <
                  T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic>>(state) {
                if (profileId) {
                  state = state.withJoin(
                    currentTable: table,
                    currentColumn: table.profileId,
                    referencedTable:
                        $$FeedSessionsTableReferences._profileIdTable(db),
                    referencedColumn:
                        $$FeedSessionsTableReferences._profileIdTable(db).id,
                  ) as T;
                }

                return state;
              },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ));
}

typedef $$FeedSessionsTableProcessedTableManager = ProcessedTableManager<
    _$KitsuDatabase,
    $FeedSessionsTable,
    FeedSession,
    $$FeedSessionsTableFilterComposer,
    $$FeedSessionsTableOrderingComposer,
    $$FeedSessionsTableAnnotationComposer,
    $$FeedSessionsTableCreateCompanionBuilder,
    $$FeedSessionsTableUpdateCompanionBuilder,
    (FeedSession, $$FeedSessionsTableReferences),
    FeedSession,
    PrefetchHooks Function({bool profileId})>;

class $KitsuDatabaseManager {
  final _$KitsuDatabase _db;
  $KitsuDatabaseManager(this._db);
  $$ServersTableTableManager get servers =>
      $$ServersTableTableManager(_db, _db.servers);
  $$ProfilesTableTableManager get profiles =>
      $$ProfilesTableTableManager(_db, _db.profiles);
  $$BookmarksTableTableManager get bookmarks =>
      $$BookmarksTableTableManager(_db, _db.bookmarks);
  $$BookmarkFoldersTableTableManager get bookmarkFolders =>
      $$BookmarkFoldersTableTableManager(_db, _db.bookmarkFolders);
  $$BookmarkFolderItemsTableTableManager get bookmarkFolderItems =>
      $$BookmarkFolderItemsTableTableManager(_db, _db.bookmarkFolderItems);
  $$AppSettingsTableTableManager get appSettings =>
      $$AppSettingsTableTableManager(_db, _db.appSettings);
  $$BlacklistsTableTableManager get blacklists =>
      $$BlacklistsTableTableManager(_db, _db.blacklists);
  $$BlacklistRulesTableTableManager get blacklistRules =>
      $$BlacklistRulesTableTableManager(_db, _db.blacklistRules);
  $$FeedSessionsTableTableManager get feedSessions =>
      $$FeedSessionsTableTableManager(_db, _db.feedSessions);
}
