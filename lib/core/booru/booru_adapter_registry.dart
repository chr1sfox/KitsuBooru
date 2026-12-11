import 'package:dio/dio.dart';

import '../models/booru_api_type.dart';
import '../models/profile_credentials.dart';
import '../security/secure_credential_store.dart';
import '../security/site_web_session_store.dart';
import 'booru_adapter.dart';
import 'booru_models.dart';

/// Dependencies injected into a [BooruAdapterFactory] when instantiating a
/// [BooruAdapter].
class BooruAdapterDependencies {
  BooruAdapterDependencies({
    required this.siteContext,
    required this.dio,
    this.credentials,
    this.credentialStore,
    this.siteWebSessionStore,
    DateTime Function()? now,
  }) : now = now ?? DateTime.now;

  /// Non-secret server and profile context.
  final BooruSiteContext siteContext;

  /// Configured [Dio] client (typically created via `KitsuHttpClient.createDio`
  /// with domain-scoped auth and retry interceptors).
  final Dio dio;

  /// Optional pre-loaded credentials from [SecureCredentialStore].
  final ProfileCredentials? credentials;

  /// Optional credential store reference for adapters that refresh and persist
  /// rotating credentials (e.g. Sankaku OAuth access/refresh tokens).
  final SecureCredentialStore? credentialStore;
  final SiteWebSessionStore? siteWebSessionStore;

  /// Clock provider for deterministic expiry/TTL checks in tests.
  final DateTime Function() now;

  @override
  String toString() => 'BooruAdapterDependencies(siteContext: $siteContext, '
      'hasCredentials: ${credentials != null && credentials!.isNotEmpty})';
}

/// Factory signature for creating a [BooruAdapter] from
/// [BooruAdapterDependencies].
typedef BooruAdapterFactory = BooruAdapter Function(
  BooruAdapterDependencies deps,
);

/// Exception thrown when no [BooruAdapterFactory] is registered for a requested
/// [BooruApiType].
class UnsupportedBooruApiException implements Exception {
  const UnsupportedBooruApiException(this.apiType);

  final BooruApiType apiType;

  @override
  String toString() =>
      'UnsupportedBooruApiException: No adapter registered for '
      'BooruApiType.${apiType.name}';
}

/// Extensible registry mapping [BooruApiType] values to [BooruAdapterFactory]
/// constructors so new Booru engines can be added without modifying core logic.
class BooruAdapterRegistry {
  BooruAdapterRegistry({
    Map<BooruApiType, BooruAdapterFactory>? factories,
  }) {
    if (factories != null) {
      registerAll(factories);
    }
  }

  final Map<BooruApiType, BooruAdapterFactory> _factories =
      <BooruApiType, BooruAdapterFactory>{};

  /// Registers [factory] for [apiType], replacing any existing registration
  /// for that type.
  ///
  /// Throws [ArgumentError] if [apiType] is [BooruApiType.unknown].
  void register(BooruApiType apiType, BooruAdapterFactory factory) {
    if (apiType == BooruApiType.unknown) {
      throw ArgumentError.value(
        apiType,
        'apiType',
        'Cannot register an adapter for BooruApiType.unknown',
      );
    }
    _factories[apiType] = factory;
  }

  /// Registers all entries in [factories].
  void registerAll(Map<BooruApiType, BooruAdapterFactory> factories) {
    for (final entry in factories.entries) {
      register(entry.key, entry.value);
    }
  }

  /// Removes any factory registered for [apiType].
  bool unregister(BooruApiType apiType) {
    return _factories.remove(apiType) != null;
  }

  /// Whether an adapter factory is registered for [apiType].
  bool supports(BooruApiType apiType) => _factories.containsKey(apiType);

  /// Unmodifiable snapshot of all currently registered [BooruApiType]s.
  Set<BooruApiType> get registeredTypes =>
      Set<BooruApiType>.unmodifiable(_factories.keys);

  /// Returns the registered [BooruAdapterFactory] for [apiType], or `null`.
  BooruAdapterFactory? factoryFor(BooruApiType apiType) => _factories[apiType];

  /// Instantiates a [BooruAdapter] for `deps.siteContext.apiType`.
  ///
  /// Throws [UnsupportedBooruApiException] if no factory is registered.
  BooruAdapter create(BooruAdapterDependencies deps) {
    final apiType = deps.siteContext.apiType;
    final factory = _factories[apiType];
    if (factory == null) {
      throw UnsupportedBooruApiException(apiType);
    }
    return factory(deps);
  }

  /// Instantiates a [BooruAdapter] for `deps.siteContext.apiType`, or returns
  /// `null` if no factory is registered.
  BooruAdapter? tryCreate(BooruAdapterDependencies deps) {
    final factory = _factories[deps.siteContext.apiType];
    if (factory == null) {
      return null;
    }
    return factory(deps);
  }
}
