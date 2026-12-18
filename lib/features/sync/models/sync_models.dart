import 'package:flutter/foundation.dart';

/// Comparison state between the local workspace and a custom sync directory.
enum SyncComparisonStatus {
  unconfigured,
  directoryUnavailable,
  uninitialized,
  inSync,
  localNewer,
  remoteNewer,
}

/// Cross-platform manifest written to both custom sync directories and
/// one-click migration ZIP archives.
@immutable
class SyncManifest {
  const SyncManifest({
    required this.schemaVersion,
    required this.appVersion,
    required this.sourcePlatform,
    required this.updatedAt,
    required this.files,
    this.characterId,
    this.messageCount = 0,
    this.memoryCount = 0,
    this.includeGeneratedImages = false,
  });

  static const int currentSchemaVersion = 1;
  static const String syncManifestFilename = 'atelier_sync_manifest.v1.json';
  static const String zipManifestFilename = 'manifest.json';

  final int schemaVersion;
  final String appVersion;
  final String sourcePlatform;
  final DateTime updatedAt;
  final Map<String, String> files;
  final String? characterId;
  final int messageCount;
  final int memoryCount;
  final bool includeGeneratedImages;

  Map<String, dynamic> toJson() => {
    'schemaVersion': schemaVersion,
    'appVersion': appVersion,
    'sourcePlatform': sourcePlatform,
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    'characterId': characterId,
    'messageCount': messageCount,
    'memoryCount': memoryCount,
    'includeGeneratedImages': includeGeneratedImages,
    'files': files,
  };

  factory SyncManifest.fromJson(Map<String, dynamic> json) {
    final version = json['schemaVersion'];
    if (version is! int || version < 1 || version > currentSchemaVersion) {
      throw FormatException('Unsupported sync manifest version: $version');
    }
    final rawUpdatedAt = json['updatedAt'];
    final updatedAt = rawUpdatedAt is String
        ? DateTime.tryParse(rawUpdatedAt)?.toUtc()
        : null;
    if (updatedAt == null) {
      throw const FormatException('Invalid sync manifest updatedAt timestamp');
    }
    final rawFiles = json['files'];
    if (rawFiles is! Map) {
      throw const FormatException('Invalid sync manifest files map');
    }
    final files = <String, String>{};
    for (final entry in rawFiles.entries) {
      if (entry.key is String && entry.value is String) {
        files[entry.key as String] = entry.value as String;
      }
    }
    return SyncManifest(
      schemaVersion: version,
      appVersion: (json['appVersion'] as String?) ?? '2.0.0',
      sourcePlatform: (json['sourcePlatform'] as String?) ?? 'unknown',
      updatedAt: updatedAt,
      files: Map.unmodifiable(files),
      characterId: json['characterId'] as String?,
      messageCount: (json['messageCount'] as int?) ?? 0,
      memoryCount: (json['memoryCount'] as int?) ?? 0,
      includeGeneratedImages: (json['includeGeneratedImages'] as bool?) ?? false,
    );
  }
}

/// Result of inspecting a user-configured custom sync directory.
@immutable
class SyncFolderInspection {
  const SyncFolderInspection({
    required this.directoryPath,
    required this.exists,
    required this.writable,
    required this.status,
    this.remoteManifest,
    this.error,
  });

  final String directoryPath;
  final bool exists;
  final bool writable;
  final SyncComparisonStatus status;
  final SyncManifest? remoteManifest;
  final String? error;
}

/// Result of pushing to or pulling from a custom sync directory.
@immutable
class SyncOperationResult {
  const SyncOperationResult({
    required this.success,
    required this.filesTransferred,
    required this.timestamp,
    this.manifest,
    this.restoredState,
    this.error,
  });

  final bool success;
  final int filesTransferred;
  final DateTime timestamp;
  final SyncManifest? manifest;
  final Map<String, dynamic>? restoredState;
  final String? error;
}

/// Report returned by one-click cross-platform migration ZIP export/import.
@immutable
class MigrationPackageReport {
  const MigrationPackageReport({
    required this.success,
    required this.archivePath,
    required this.entryCount,
    required this.totalBytes,
    required this.timestamp,
    this.sourcePlatform,
    this.manifest,
    this.restoredState,
    this.restoredSpriteFiles = 0,
    this.restoredGalleryFiles = 0,
    this.warnings = const [],
    this.error,
  });

  final bool success;
  final String archivePath;
  final int entryCount;
  final int totalBytes;
  final DateTime timestamp;
  final String? sourcePlatform;
  final SyncManifest? manifest;
  final Map<String, dynamic>? restoredState;
  final int restoredSpriteFiles;
  final int restoredGalleryFiles;
  final List<String> warnings;
  final String? error;
}
