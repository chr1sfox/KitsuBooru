import 'dart:io';

import 'package:flutter/services.dart';

abstract interface class MediaStoreBridge {
  Future<DownloadFolderSelection?> pickDownloadFolder();
  Future<bool> existsInSafTree({required String treeUri, required String fileName});
  Future<String> saveFileToSafTree({
    required String treeUri,
    required String tempFilePath,
    required String fileName,
    required String mimeType,
    String? sidecarFileName,
    String? sidecarContent,
  });
  Future<bool> openSavedFile({String? contentUri, String? filePath, String? mimeType});
  Future<bool> fileExists(
      {required String relativeFolder,
      required String fileName,
      required bool isVideo});
  Future<String> saveFileToMediaStore(
      {required String tempFilePath,
      required String relativeFolder,
      required String fileName,
      required String mimeType,
      required bool isVideo,
      String? sidecarFileName,
      String? sidecarContent});
  Future<int?> getAvailableSpaceBytes();
}

class DownloadFolderSelection {
  const DownloadFolderSelection({required this.uri, required this.displayName});
  final String uri;
  final String displayName;
}

class MethodChannelMediaStoreBridge implements MediaStoreBridge {
  MethodChannelMediaStoreBridge({MethodChannel? channel})
      : _channel =
            channel ?? const MethodChannel('com.kitsubooru.kitsu/media_store');
  final MethodChannel _channel;
  @override
  Future<DownloadFolderSelection?> pickDownloadFolder() async {
    final value = await _channel.invokeMapMethod<String, String>('pickDownloadFolder');
    if (value == null) return null;
    final uri = value['uri'];
    if (uri == null || Uri.tryParse(uri)?.scheme != 'content') {
      throw PlatformException(code: 'INVALID_FOLDER');
    }
    return DownloadFolderSelection(uri: uri, displayName: value['displayName'] ?? '');
  }

  @override
  Future<bool> existsInSafTree({required String treeUri, required String fileName}) async =>
      await _channel.invokeMethod<bool>('existsInSafTree', {
        'treeUri': treeUri, 'fileName': fileName,
      }) ?? false;

  @override
  Future<String> saveFileToSafTree({
    required String treeUri,
    required String tempFilePath,
    required String fileName,
    required String mimeType,
    String? sidecarFileName,
    String? sidecarContent,
  }) async => (await _channel.invokeMethod<String>('saveFileToSafTree', {
    'treeUri': treeUri, 'tempFilePath': tempFilePath,
    'fileName': fileName, 'mimeType': mimeType,
    'sidecarFileName': sidecarFileName, 'sidecarContent': sidecarContent,
  }))!;

  @override
  Future<bool> openSavedFile({String? contentUri, String? filePath, String? mimeType}) async =>
      await _channel.invokeMethod<bool>('openSavedFile', {
        'contentUri': contentUri, 'filePath': filePath, 'mimeType': mimeType,
      }) ?? false;
  @override
  Future<bool> fileExists(
          {required String relativeFolder,
          required String fileName,
          required bool isVideo}) async =>
      (await _channel.invokeMethod<bool>('fileExists', {
        'relativeFolder': relativeFolder,
        'fileName': fileName,
        'isVideo': isVideo
      })) ??
      false;
  @override
  Future<String> saveFileToMediaStore(
          {required String tempFilePath,
          required String relativeFolder,
          required String fileName,
          required String mimeType,
          required bool isVideo,
          String? sidecarFileName,
          String? sidecarContent}) async =>
      (await _channel.invokeMethod<String>('saveFileToMediaStore', {
        'tempFilePath': tempFilePath,
        'relativeFolder': relativeFolder,
        'fileName': fileName,
        'mimeType': mimeType,
        'isVideo': isVideo,
        'sidecarFileName': sidecarFileName,
        'sidecarContent': sidecarContent
      }))!;
  @override
  Future<int?> getAvailableSpaceBytes() =>
      _channel.invokeMethod<int>('getAvailableSpaceBytes');
}

class InMemoryMediaStoreBridge implements MediaStoreBridge {
  DownloadFolderSelection? folderSelection;
  bool canOpen = true;
  String? lastOpened;
  @override
  Future<DownloadFolderSelection?> pickDownloadFolder() async {
    if (error != null) throw error!;
    return folderSelection;
  }
  @override
  Future<bool> existsInSafTree({required String treeUri, required String fileName}) async {
    if (error != null) throw error!;
    return files.containsKey(_key(treeUri, fileName));
  }
  @override
  Future<String> saveFileToSafTree({
    required String treeUri,
    required String tempFilePath,
    required String fileName,
    required String mimeType,
    String? sidecarFileName,
    String? sidecarContent,
  }) async {
    await saveFileToMediaStore(tempFilePath: tempFilePath, relativeFolder: treeUri,
      fileName: fileName, mimeType: mimeType, isVideo: mimeType.startsWith('video/'),
      sidecarFileName: sidecarFileName, sidecarContent: sidecarContent);
    return '$treeUri/document/${Uri.encodeComponent(fileName)}';
  }
  @override
  Future<bool> openSavedFile({String? contentUri, String? filePath, String? mimeType}) async {
    if (error != null) throw error!;
    lastOpened = contentUri ?? filePath;
    return canOpen;
  }
  final Map<String, List<int>> files = {};
  int? availableSpaceBytes = 1 << 40;
  Object? error;
  String _key(String folder, String name) => '$folder/$name';
  @override
  Future<bool> fileExists(
      {required String relativeFolder,
      required String fileName,
      required bool isVideo}) async {
    if (error != null) {
      throw error!;
    }
    return files.containsKey(_key(relativeFolder, fileName));
  }

  @override
  Future<String> saveFileToMediaStore(
      {required String tempFilePath,
      required String relativeFolder,
      required String fileName,
      required String mimeType,
      required bool isVideo,
      String? sidecarFileName,
      String? sidecarContent}) async {
    if (error != null) {
      throw error!;
    }
    files[_key(relativeFolder, fileName)] =
        await File(tempFilePath).readAsBytes();
    if (sidecarFileName != null && sidecarContent != null) {
      files[_key(relativeFolder, sidecarFileName)] = sidecarContent.codeUnits;
    }
    return 'memory://${_key(relativeFolder, fileName)}';
  }

  @override
  Future<int?> getAvailableSpaceBytes() async {
    if (error != null) throw error!;
    return availableSpaceBytes;
  }
}
