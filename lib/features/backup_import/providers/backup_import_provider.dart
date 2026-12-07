import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../search/providers/favorite_tags_provider.dart';
import '../models/models.dart';
import '../parser/parser.dart';
import '../service/boorusama_backup_importer.dart';

/// Structured non-secret error codes surfaced to the UI layer for localization.
enum BackupImportErrorCode {
  fileNotFound,
  fileReadError,
  emptyInput,
  invalidZipArchive,
  invalidJson,
  unsupportedFileFormat,
  storageFailure,
  unexpectedError,
}

/// Result returned by [BackupFilePicker] after manual user file selection.
class PickedBackupFiles {
  const PickedBackupFiles({
    this.filePaths = const <String>[],
    this.inMemoryFiles = const <NamedBackupBytes>[],
  });

  final List<String> filePaths;
  final List<NamedBackupBytes> inMemoryFiles;

  bool get isEmpty => filePaths.isEmpty && inMemoryFiles.isEmpty;

  List<String> get displayNames => <String>[
        ...filePaths.map((p) => p.split(RegExp(r'[/\\]')).last),
        ...inMemoryFiles.map((f) => f.fileName),
      ];
}

/// Abstraction over platform file selection so `/import` can be tested without
/// invoking native file dialogs.
abstract class BackupFilePicker {
  Future<PickedBackupFiles?> pickBackupFiles();
}

/// Default implementation using `file_picker` for manual user selection of
/// Boorusama `.zip` archives or standalone `.json` files.
class PlatformBackupFilePicker implements BackupFilePicker {
  const PlatformBackupFilePicker();

  @override
  Future<PickedBackupFiles?> pickBackupFiles() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const <String>['zip', 'json'],
      allowMultiple: true,
      withData: false,
    );
    if (result == null || result.files.isEmpty) {
      return null;
    }

    final paths = <String>[];
    final memoryFiles = <NamedBackupBytes>[];

    for (final file in result.files) {
      final path = file.path;
      if (path != null && path.isNotEmpty) {
        paths.add(path);
      } else if (file.bytes != null && file.bytes!.isNotEmpty) {
        memoryFiles.add(
          NamedBackupBytes(
            fileName: file.name,
            bytes: file.bytes!,
          ),
        );
      }
    }

    final picked = PickedBackupFiles(
      filePaths: List<String>.unmodifiable(paths),
      inMemoryFiles: List<NamedBackupBytes>.unmodifiable(memoryFiles),
    );
    return picked.isEmpty ? null : picked;
  }
}

/// Immutable Riverpod UI state for the Boorusama backup import flow.
class BackupImportState {
  const BackupImportState({
    this.stage = ImportStage.idle,
    this.selectedFileNames = const <String>[],
    this.preview,
    this.progress,
    this.report,
    this.errorCode,
    this.errorSourceFile,
  });

  final ImportStage stage;
  final List<String> selectedFileNames;
  final ImportPreview? preview;
  final ImportProgress? progress;
  final ImportReport? report;
  final BackupImportErrorCode? errorCode;
  final String? errorSourceFile;

  bool get isBusy =>
      stage == ImportStage.parsing || stage == ImportStage.importing;

  bool get canConfirmImport =>
      stage == ImportStage.previewReady &&
      preview != null &&
      preview!.hasImportableData;

  BackupImportState copyWith({
    ImportStage? stage,
    List<String>? selectedFileNames,
    ImportPreview? preview,
    bool clearPreview = false,
    ImportProgress? progress,
    bool clearProgress = false,
    ImportReport? report,
    bool clearReport = false,
    BackupImportErrorCode? errorCode,
    bool clearError = false,
    String? errorSourceFile,
  }) {
    return BackupImportState(
      stage: stage ?? this.stage,
      selectedFileNames: selectedFileNames ?? this.selectedFileNames,
      preview: clearPreview ? null : (preview ?? this.preview),
      progress: clearProgress ? null : (progress ?? this.progress),
      report: clearReport ? null : (report ?? this.report),
      errorCode: clearError ? null : (errorCode ?? this.errorCode),
      errorSourceFile:
          clearError ? null : (errorSourceFile ?? this.errorSourceFile),
    );
  }
}

/// Riverpod controller orchestrating manual file selection, read-only preview,
/// batched transactional import with progress updates, and final report state.
class BackupImportController extends Notifier<BackupImportState> {
  @override
  BackupImportState build() => const BackupImportState();

  /// Opens the system file picker for manual backup selection and generates a
  /// read-only preview without modifying SQLite or SecureStorage.
  Future<void> pickAndPreviewBackup({bool useIsolate = true}) async {
    if (state.isBusy) return;

    final picker = ref.read(backupFilePickerProvider);
    final picked = await picker.pickBackupFiles();
    if (picked == null || picked.isEmpty) {
      return;
    }

    if (picked.filePaths.isNotEmpty) {
      await previewFiles(picked.filePaths, useIsolate: useIsolate);
    } else if (picked.inMemoryFiles.length == 1) {
      final doc = picked.inMemoryFiles.first;
      await previewBytes(
        doc.bytes,
        fileName: doc.fileName,
        useIsolate: useIsolate,
      );
    } else {
      await _previewInMemoryDocuments(
        picked.inMemoryFiles,
        displayNames: picked.displayNames,
        useIsolate: useIsolate,
      );
    }
  }

  /// Generates a read-only preview from one local file path.
  Future<void> previewFile(
    String filePath, {
    bool useIsolate = true,
  }) {
    return previewFiles(<String>[filePath], useIsolate: useIsolate);
  }

  /// Generates a read-only preview from one or more local file paths.
  Future<void> previewFiles(
    List<String> filePaths, {
    bool useIsolate = true,
  }) async {
    if (state.isBusy) return;

    final names = filePaths
        .map((path) => path.split(RegExp(r'[/\\]')).last)
        .toList(growable: false);

    state = BackupImportState(
      stage: ImportStage.parsing,
      selectedFileNames: names,
      progress: const ImportProgress(stage: ImportStage.parsing),
    );

    try {
      final importer = ref.read(boorusamaBackupImporterProvider);
      final preview = await importer.previewFiles(
        filePaths,
        useIsolate: useIsolate,
      );
      state = BackupImportState(
        stage: ImportStage.previewReady,
        selectedFileNames: names,
        preview: preview,
      );
    } on BackupParseException catch (e) {
      state = BackupImportState(
        stage: ImportStage.failed,
        selectedFileNames: names,
        errorCode: _mapParseErrorCode(e.code),
        errorSourceFile: e.sourceFile,
      );
    } catch (_) {
      state = BackupImportState(
        stage: ImportStage.failed,
        selectedFileNames: names,
        errorCode: BackupImportErrorCode.unexpectedError,
      );
    }
  }

  /// Generates a read-only preview from raw `.zip` or `.json` bytes.
  Future<void> previewBytes(
    Uint8List bytes, {
    String? fileName,
    bool useIsolate = true,
  }) async {
    if (state.isBusy) return;

    final names = <String>[if (fileName != null) fileName];
    state = BackupImportState(
      stage: ImportStage.parsing,
      selectedFileNames: names,
      progress: const ImportProgress(stage: ImportStage.parsing),
    );

    try {
      final importer = ref.read(boorusamaBackupImporterProvider);
      final preview = await importer.previewBytes(
        bytes,
        fileName: fileName,
        useIsolate: useIsolate,
      );
      state = BackupImportState(
        stage: ImportStage.previewReady,
        selectedFileNames: names,
        preview: preview,
      );
    } on BackupParseException catch (e) {
      state = BackupImportState(
        stage: ImportStage.failed,
        selectedFileNames: names,
        errorCode: _mapParseErrorCode(e.code),
        errorSourceFile: e.sourceFile,
      );
    } catch (_) {
      state = BackupImportState(
        stage: ImportStage.failed,
        selectedFileNames: names,
        errorCode: BackupImportErrorCode.unexpectedError,
      );
    }
  }

  Future<void> _previewInMemoryDocuments(
    List<NamedBackupBytes> docs, {
    required List<String> displayNames,
    bool useIsolate = true,
  }) async {
    state = BackupImportState(
      stage: ImportStage.parsing,
      selectedFileNames: displayNames,
      progress: const ImportProgress(stage: ImportStage.parsing),
    );

    try {
      final parser = ref.read(boorusamaBackupParserProvider);
      final bundle = useIsolate
          ? await parser.parseStandaloneJsonDocumentsInIsolate(docs)
          : parser.parseStandaloneJsonDocuments(docs);
      state = BackupImportState(
        stage: ImportStage.previewReady,
        selectedFileNames: displayNames,
        preview: ImportPreview.fromBundle(bundle),
      );
    } on BackupParseException catch (e) {
      state = BackupImportState(
        stage: ImportStage.failed,
        selectedFileNames: displayNames,
        errorCode: _mapParseErrorCode(e.code),
        errorSourceFile: e.sourceFile,
      );
    } catch (_) {
      state = BackupImportState(
        stage: ImportStage.failed,
        selectedFileNames: displayNames,
        errorCode: BackupImportErrorCode.unexpectedError,
      );
    }
  }

  /// Executes the transactional import for the currently previewed bundle.
  Future<ImportReport?> confirmImport() async {
    final currentPreview = state.preview;
    if (currentPreview == null || state.isBusy) {
      return null;
    }

    state = state.copyWith(
      stage: ImportStage.importing,
      clearError: true,
      clearReport: true,
      progress: const ImportProgress(stage: ImportStage.importing),
    );

    try {
      final importer = ref.read(boorusamaBackupImporterProvider);
      final report = await importer.importBundle(
        currentPreview.bundle,
        onProgress: (progress) {
          state = state.copyWith(
            stage: ImportStage.importing,
            progress: progress,
          );
        },
      );

      ref.invalidate(favoriteTagsProvider);
      state = state.copyWith(
        stage: ImportStage.completed,
        report: report,
        progress: ImportProgress(
          stage: ImportStage.completed,
          processedItems: state.progress?.totalItems ?? 0,
          totalItems: state.progress?.totalItems ?? 0,
        ),
        clearError: true,
      );
      return report;
    } catch (_) {
      state = state.copyWith(
        stage: ImportStage.failed,
        errorCode: BackupImportErrorCode.storageFailure,
        clearProgress: true,
      );
      return null;
    }
  }

  /// Resets the import flow back to idle.
  void reset() {
    state = const BackupImportState();
  }

  static BackupImportErrorCode _mapParseErrorCode(BackupParseErrorCode code) {
    switch (code) {
      case BackupParseErrorCode.fileNotFound:
        return BackupImportErrorCode.fileNotFound;
      case BackupParseErrorCode.fileReadError:
        return BackupImportErrorCode.fileReadError;
      case BackupParseErrorCode.emptyInput:
        return BackupImportErrorCode.emptyInput;
      case BackupParseErrorCode.invalidZipArchive:
        return BackupImportErrorCode.invalidZipArchive;
      case BackupParseErrorCode.invalidJson:
        return BackupImportErrorCode.invalidJson;
      case BackupParseErrorCode.unsupportedFileFormat:
        return BackupImportErrorCode.unsupportedFileFormat;
    }
  }
}

final boorusamaBackupParserProvider = Provider<BoorusamaBackupParser>((ref) {
  return const BoorusamaBackupParser();
});

final boorusamaBackupImporterProvider =
    Provider<BoorusamaBackupImporter>((ref) {
  return BoorusamaBackupImporter(
    database: ref.watch(kitsuDatabaseProvider),
    credentialStore: ref.watch(secureCredentialStoreProvider),
    parser: ref.watch(boorusamaBackupParserProvider),
  );
});

final backupFilePickerProvider = Provider<BackupFilePicker>((ref) {
  return const PlatformBackupFilePicker();
});

final backupImportControllerProvider =
    NotifierProvider<BackupImportController, BackupImportState>(
  BackupImportController.new,
);
