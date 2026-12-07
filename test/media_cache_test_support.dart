import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:mocktail/mocktail.dart';

// Header wiring tests inspect the real image widgets without disk/plugin I/O.
class _NoIoCache extends Mock implements BaseCacheManager, ImageCacheManager {
  @override
  Stream<FileResponse> getImageFile(String url,
          {String? key,
          Map<String, String>? headers,
          bool withProgress = false,
          int? maxHeight,
          int? maxWidth}) =>
      const Stream.empty();
  @override
  Stream<FileResponse> getFileStream(String url,
          {String? key,
          Map<String, String>? headers,
          bool withProgress = false}) =>
      const Stream.empty();
}

void useNoIoMediaCache() {
  CachedNetworkImageProvider.defaultCacheManager = _NoIoCache();
}
