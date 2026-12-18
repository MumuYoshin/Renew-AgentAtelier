import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';

import '../models/sync_models.dart';
import 'sync_directory_service.dart';

/// One-click cross-platform migration ZIP package exporter & importer.
///
/// Produces self-contained `.zip` archives with normalized POSIX paths and
/// SHA-256 checksums so users can migrate characters, memories, dialogues,
/// sprite packs, and optional generated images between Android and Windows.
class MigrationPackageService {
  MigrationPackageService({
    DateTime Function()? clock,
    String? platformName,
    this.appVersion = '2.0.0',
  }) : _clock = clock ?? DateTime.now,
       _platformName = platformName ?? Platform.operatingSystem;

  final DateTime Function() _clock;
  final String _platformName;
  final String appVersion;

  /// Exports a verified cross-platform migration ZIP archive to [outputPath].
  Future<MigrationPackageReport> exportMigrationZip({
    required String outputPath,
    required Map<String, dynamic> appState,
    Directory? imageSpritesDir,
    Directory? generatedImagesDir,
    bool includeGeneratedImages = true,
  }) async {
    final now = _clock().toUtc();
    try {
      final archive = Archive();
      final fileHashes = <String, String>{};

      Future<void> addEntry(String relPath, List<int> bytes) async {
        final normalized = SyncDirectoryService.normalizeRelativePath(relPath);
        fileHashes[normalized] = await SyncDirectoryService.sha256Hex(bytes);
        archive.addFile(ArchiveFile(normalized, bytes.length, bytes));
      }

      // 1. State JSON
      final stateBytes = utf8.encode(
        const JsonEncoder.withIndent('  ').convert(appState),
      );
      await addEntry(SyncDirectoryService.stateRelativePath, stateBytes);

      // 2. Sprite packs
      if (imageSpritesDir != null && await imageSpritesDir.exists()) {
        await _collectDirectory(
          sourceDir: imageSpritesDir,
          relativePrefix: SyncDirectoryService.spritesPrefix,
          onFile: addEntry,
        );
      }

      // 3. Optional generated gallery images
      if (includeGeneratedImages &&
          generatedImagesDir != null &&
          await generatedImagesDir.exists()) {
        await _collectDirectory(
          sourceDir: generatedImagesDir,
          relativePrefix: SyncDirectoryService.galleryPrefix,
          onFile: addEntry,
        );
      }

      // 4. Manifest
      final manifest = SyncManifest(
        schemaVersion: SyncManifest.currentSchemaVersion,
        appVersion: appVersion,
        sourcePlatform: _platformName,
        updatedAt: now,
        files: fileHashes,
        characterId: appState['characterId'] as String?,
        messageCount: appState['messages'] is List
            ? (appState['messages'] as List).length
            : 0,
        memoryCount: appState['memories'] is List
            ? (appState['memories'] as List).length
            : 0,
        includeGeneratedImages: includeGeneratedImages,
      );
      final manifestBytes = utf8.encode(
        const JsonEncoder.withIndent('  ').convert(manifest.toJson()),
      );
      archive.addFile(
        ArchiveFile(
          SyncManifest.zipManifestFilename,
          manifestBytes.length,
          manifestBytes,
        ),
      );

      final encoded = ZipEncoder().encode(archive);
      final outFile = File(outputPath);
      await outFile.parent.create(recursive: true);
      await outFile.writeAsBytes(encoded, flush: true);

      return MigrationPackageReport(
        success: true,
        archivePath: outFile.path,
        entryCount: archive.length,
        totalBytes: encoded.length,
        timestamp: now,
        sourcePlatform: _platformName,
        manifest: manifest,
      );
    } catch (e) {
      return MigrationPackageReport(
        success: false,
        archivePath: outputPath,
        entryCount: 0,
        totalBytes: 0,
        timestamp: now,
        error: e.toString(),
      );
    }
  }

  /// Imports and verifies a cross-platform migration ZIP archive from
  /// [archivePath], rejecting path traversal and checksum mismatches.
  Future<MigrationPackageReport> importMigrationZip({
    required String archivePath,
    Directory? targetImageSpritesDir,
    Directory? targetGeneratedImagesDir,
  }) async {
    final now = _clock().toUtc();
    try {
      final file = File(archivePath);
      if (!await file.exists()) {
        return MigrationPackageReport(
          success: false,
          archivePath: archivePath,
          entryCount: 0,
          totalBytes: 0,
          timestamp: now,
          error: 'Migration archive does not exist',
        );
      }

      final archiveBytes = await file.readAsBytes();
      final archive = ZipDecoder().decodeBytes(archiveBytes);

      final entriesByPath = <String, List<int>>{};
      for (final entry in archive) {
        if (!entry.isFile) continue;
        // Strict ZIP-slip protection on every archive entry.
        final normalized = SyncDirectoryService.normalizeRelativePath(
          entry.name,
        );
        entriesByPath[normalized] = entry.content;
      }

      final manifestBytes = entriesByPath[SyncManifest.zipManifestFilename];
      if (manifestBytes == null) {
        throw const FormatException('Archive is missing manifest.json');
      }
      final decodedManifest = jsonDecode(utf8.decode(manifestBytes));
      if (decodedManifest is! Map<String, dynamic>) {
        throw const FormatException('Invalid manifest.json root');
      }
      final manifest = SyncManifest.fromJson(decodedManifest);

      Map<String, dynamic>? restoredState;
      var restoredSprites = 0;
      var restoredGallery = 0;
      final warnings = <String>[];

      for (final entry in manifest.files.entries) {
        final relPath = SyncDirectoryService.normalizeRelativePath(entry.key);
        final expectedHash = entry.value;
        final bytes = entriesByPath[relPath];
        if (bytes == null) {
          throw FormatException('Archive missing manifest entry: $relPath');
        }
        final actualHash = await SyncDirectoryService.sha256Hex(bytes);
        if (actualHash != expectedHash) {
          throw FormatException('Checksum mismatch for $relPath');
        }

        if (relPath == SyncDirectoryService.stateRelativePath) {
          final parsed = jsonDecode(utf8.decode(bytes));
          if (parsed is! Map<String, dynamic>) {
            throw const FormatException('Invalid app_state.json in archive');
          }
          restoredState = parsed;
        } else if (relPath.startsWith(SyncDirectoryService.spritesPrefix)) {
          if (targetImageSpritesDir != null) {
            final subRel = relPath.substring(
              SyncDirectoryService.spritesPrefix.length,
            );
            await _writeFile(targetImageSpritesDir, subRel, bytes);
            restoredSprites += 1;
          } else {
            warnings.add('Skipped sprite asset (no target dir): $relPath');
          }
        } else if (relPath.startsWith(SyncDirectoryService.galleryPrefix)) {
          if (targetGeneratedImagesDir != null) {
            final subRel = relPath.substring(
              SyncDirectoryService.galleryPrefix.length,
            );
            await _writeFile(targetGeneratedImagesDir, subRel, bytes);
            restoredGallery += 1;
          } else {
            warnings.add('Skipped gallery image (no target dir): $relPath');
          }
        }
      }

      if (restoredState == null) {
        throw const FormatException('Archive did not contain app_state.json');
      }

      return MigrationPackageReport(
        success: true,
        archivePath: archivePath,
        entryCount: entriesByPath.length,
        totalBytes: archiveBytes.length,
        timestamp: now,
        sourcePlatform: manifest.sourcePlatform,
        manifest: manifest,
        restoredState: restoredState,
        restoredSpriteFiles: restoredSprites,
        restoredGalleryFiles: restoredGallery,
        warnings: warnings,
      );
    } catch (e) {
      return MigrationPackageReport(
        success: false,
        archivePath: archivePath,
        entryCount: 0,
        totalBytes: 0,
        timestamp: now,
        error: e.toString(),
      );
    }
  }

  Future<void> _collectDirectory({
    required Directory sourceDir,
    required String relativePrefix,
    required Future<void> Function(String relPath, List<int> bytes) onFile,
  }) async {
    final basePath = sourceDir.path;
    await for (final entity in sourceDir.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is! File) continue;
      final relative = entity.path
          .substring(basePath.length)
          .replaceAll('\\', '/')
          .replaceFirst(RegExp(r'^/+'), '');
      if (relative.isEmpty) continue;
      await onFile('$relativePrefix$relative', await entity.readAsBytes());
    }
  }

  Future<void> _writeFile(
    Directory targetRoot,
    String normalizedSubPath,
    List<int> bytes,
  ) async {
    final safeSub = SyncDirectoryService.normalizeRelativePath(
      normalizedSubPath,
    );
    final segments = safeSub.split('/');
    final file = File(
      [targetRoot.path, ...segments].join(Platform.pathSeparator),
    );
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
  }
}
