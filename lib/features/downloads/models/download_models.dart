import 'package:flutter/foundation.dart';

import '../../../core/models/booru_api_type.dart';

enum DownloadStatus {
  queued,
  downloading,
  paused,
  completed,
  skippedExists,
  cancelled,
  failed
}

enum DownloadErrorCode {
  wifiRequired,
  insufficientSpace,
  networkError,
  storageError,
  missingUrl,
  cancelled
}

enum SidecarMetadataFormat { none, json, txt }

@immutable
class DownloadSettings {
  const DownloadSettings({
    this.baseSubfolder = 'Kitsu',
    this.separateFolderPerProfile = true,
    this.filenameTemplate = '{site}_{id}_{md5}.{ext}',
    this.skipExisting = true,
    this.wifiOnly = false,
    this.sidecarFormat = SidecarMetadataFormat.none,
    this.maxConcurrentDownloads = 2,
    this.customDownloadTreeUri,
    this.customDownloadTreeLabel,
  }) : assert(maxConcurrentDownloads > 0);

  final String baseSubfolder;
  final bool separateFolderPerProfile;
  final String filenameTemplate;
  final bool skipExisting;
  final bool wifiOnly;
  final SidecarMetadataFormat sidecarFormat;
  final int maxConcurrentDownloads;
  final String? customDownloadTreeUri;
  final String? customDownloadTreeLabel;

  DownloadSettings copyWith(
          {String? baseSubfolder,
          bool? separateFolderPerProfile,
          String? filenameTemplate,
          bool? skipExisting,
          bool? wifiOnly,
          SidecarMetadataFormat? sidecarFormat,
          int? maxConcurrentDownloads,
          String? customDownloadTreeUri,
          String? customDownloadTreeLabel,
          bool clearCustomDownloadTree = false}) =>
      DownloadSettings(
        baseSubfolder: baseSubfolder ?? this.baseSubfolder,
        separateFolderPerProfile:
            separateFolderPerProfile ?? this.separateFolderPerProfile,
        filenameTemplate: filenameTemplate ?? this.filenameTemplate,
        skipExisting: skipExisting ?? this.skipExisting,
        wifiOnly: wifiOnly ?? this.wifiOnly,
        sidecarFormat: sidecarFormat ?? this.sidecarFormat,
        maxConcurrentDownloads:
            maxConcurrentDownloads ?? this.maxConcurrentDownloads,
        customDownloadTreeUri: clearCustomDownloadTree
            ? null : customDownloadTreeUri ?? this.customDownloadTreeUri,
        customDownloadTreeLabel: clearCustomDownloadTree
            ? null : customDownloadTreeLabel ?? this.customDownloadTreeLabel,
      );
}

@immutable
class DownloadTaskItem {
  const DownloadTaskItem(
      {required this.taskId,
      required this.profileId,
      required this.profileName,
      required this.siteName,
      this.apiType,
      this.baseUrl,
      required this.postId,
      required this.mediaUrl,
      required this.targetSubfolder,
      required this.fileName,
      this.sidecarContent,
      required this.status,
      this.receivedBytes = 0,
      this.totalBytes = 0,
      this.progress = 0,
      this.savedUriOrPath,
      this.thumbnailUrl,
      this.savedMimeType,
      this.errorCode,
      this.httpStatusCode,
      required this.createdAt,
      required this.updatedAt});

  final String taskId;
  final int profileId;
  final String profileName;
  final String siteName;
  final BooruApiType? apiType;
  final String? baseUrl;
  final String postId;
  final String mediaUrl;
  final String targetSubfolder;
  final String fileName;
  final String? sidecarContent;
  final DownloadStatus status;
  final int receivedBytes;
  final int totalBytes;
  final double progress;
  final String? savedUriOrPath;
  final String? thumbnailUrl;
  final String? savedMimeType;
  final DownloadErrorCode? errorCode;
  final int? httpStatusCode;
  final DateTime createdAt;
  final DateTime updatedAt;

  DownloadTaskItem copyWith(
          {BooruApiType? apiType,
          String? baseUrl,
          String? mediaUrl,
          String? targetSubfolder,
          String? fileName,
          String? sidecarContent,
          bool clearSidecarContent = false,
          DownloadStatus? status,
          int? receivedBytes,
          int? totalBytes,
          double? progress,
          String? savedUriOrPath,
          String? thumbnailUrl,
          String? savedMimeType,
          DownloadErrorCode? errorCode,
          int? httpStatusCode,
          bool clearError = false}) =>
      DownloadTaskItem(
          taskId: taskId,
          profileId: profileId,
          profileName: profileName,
          siteName: siteName,
          apiType: apiType ?? this.apiType,
          baseUrl: baseUrl ?? this.baseUrl,
          postId: postId,
          mediaUrl: mediaUrl ?? this.mediaUrl,
          targetSubfolder: targetSubfolder ?? this.targetSubfolder,
          fileName: fileName ?? this.fileName,
          sidecarContent: clearSidecarContent
              ? null
              : sidecarContent ?? this.sidecarContent,
          status: status ?? this.status,
          receivedBytes: receivedBytes ?? this.receivedBytes,
          totalBytes: totalBytes ?? this.totalBytes,
          progress: progress ?? this.progress,
          savedUriOrPath: savedUriOrPath ?? this.savedUriOrPath,
          thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
          savedMimeType: savedMimeType ?? this.savedMimeType,
          errorCode: clearError ? null : errorCode ?? this.errorCode,
          httpStatusCode:
              clearError ? null : httpStatusCode ?? this.httpStatusCode,
          createdAt: createdAt,
          updatedAt: DateTime.now());
}
