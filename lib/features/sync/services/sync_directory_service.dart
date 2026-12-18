import 'dart:convert';
import 'dart:io';

import 'package:cryptography/cryptography.dart';

import '../models/sync_models.dart';

/// Manages a user-specified custom sync directory (for Syncthing, OneDrive,
/// Google Drive, etc.) so Android and Windows share character profiles,
/// memories, dialogues, and sprite assets seamlessly.
class SyncDirectoryService {
  SyncDirectoryService({
    DateTime Function()? clock,
    String? platformName,
    this.appVersion = '2.0.0',
  }) : _clock = clock ?? DateTime.now,
       _platformName = platformName ?? Platform.operatingSystem;

  static const String stateRelativePath = 'state/app_state.json';
  static const String spritesPrefix = 'assets/image_sprites/';
  static const String galleryPrefix = 'assets/generated_images/';

  final DateTime Function() _clock;
  final String _platformName;
  final String appVersion;

  /// Normalizes a relative path to POSIX forward slashes and rejects traversal.
  static String normalizeRelativePath(String rawPath) {
    final normalized = rawPath.replaceAll('\\', '/').trim();
    if (normalized.isEmpty ||
        normalized.startsWith('/') ||
        RegExp(r'^[A-Za-z]:').hasMatch(normalized)) {
      throw FormatException('Unsafe relative sync path: $rawPath');
    }
    final segments = normalized.split('/');
    for (final segment in segments) {
      if (segment.isEmpty || segment == '.' || segment == '..') {
        throw FormatException('Unsafe path segment in sync path: $rawPath');
      }
    }
    return segments.join('/');
  }

  /// Computes lowercase SHA-256 hex digest for integrity verification.
  static Future<String> sha256Hex(List<int> bytes) async {
    final hash = await Sha256().hash(bytes);
    final buffer = StringBuffer();
    for (final b in hash.bytes) {
      buffer.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return buffer.toString();
  }

  /// Inspects [directoryPath] to verify existence, write permission, and
  /// remote sync manifest status compared against [localUpdatedAt].
  Future<SyncFolderInspection> inspectDirectory(
    String? directoryPath, {
    DateTime? localUpdatedAt,
  }) async {
    final trimmed = directoryPath?.trim() ?? '';
    if (trimmed.isEmpty) {
      return const SyncFolderInspection(
        directoryPath: '',
        exists: false,
        writable: false,
        status: SyncComparisonStatus.unconfigured,
      );
    }

    final dir = Directory(trimmed);
    if (!await dir.exists()) {
      return SyncFolderInspection(
        directoryPath: trimmed,
        exists: false,
        writable: false,
        status: SyncComparisonStatus.directoryUnavailable,
        error: 'Directory does not exist',
      );
    }

    var writable = false;
    final probe = File(
      '${dir.path}${Platform.pathSeparator}.atelier_probe_${_clock().microsecondsSinceEpoch}',
    );
    try {
      await probe.writeAsString('ok', flush: true);
      await probe.delete();
      writable = true;
    } catch (_) {
      writable = false;
    }

    final manifestFile = File(
      '${dir.path}${Platform.pathSeparator}${SyncManifest.syncManifestFilename}',
    );
    if (!await manifestFile.exists()) {
      return SyncFolderInspection(
        directoryPath: trimmed,
        exists: true,
        writable: writable,
        status: SyncComparisonStatus.uninitialized,
      );
    }

    try {
      final decoded = jsonDecode(await manifestFile.readAsString());
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Manifest root is not a JSON object');
      }
      final manifest = SyncManifest.fromJson(decoded);
      final status = _compareTimestamps(localUpdatedAt, manifest.updatedAt);
      return SyncFolderInspection(
        directoryPath: trimmed,
        exists: true,
        writable: writable,
        status: status,
        remoteManifest: manifest,
      );
    } catch (e) {
      return SyncFolderInspection(
        directoryPath: trimmed,
        exists: true,
        writable: writable,
        status: SyncComparisonStatus.directoryUnavailable,
        error: 'Invalid sync manifest: $e',
      );
    }
  }

  /// Pushes [appState] and optional sprite/gallery directories into the custom
  /// sync directory using atomic manifest replacement.
  Future<SyncOperationResult> pushToDirectory({
    required String directoryPath,
    required Map<String, dynamic> appState,
    Directory? imageSpritesDir,
    Directory? generatedImagesDir,
    bool includeGeneratedImages = false,
  }) async {
    final now = _clock().toUtc();
    try {
      final root = Directory(directoryPath.trim());
      await root.create(recursive: true);

      final fileHashes = <String, String>{};
      var transferred = 0;

      // 1. Write normalized app state JSON
      final stateJson = const JsonEncoder.withIndent('  ').convert(appState);
      final stateBytes = utf8.encode(stateJson);
      await _writeFileAtomic(
        _resolveTarget(root, stateRelativePath),
        stateBytes,
      );
      fileHashes[stateRelativePath] = await sha256Hex(stateBytes);
      transferred += 1;

      // 2. Copy sprite packs if provided
      if (imageSpritesDir != null && await imageSpritesDir.exists()) {
        transferred += await _mirrorDirectoryOut(
          sourceDir: imageSpritesDir,
          syncRoot: root,
          relativePrefix: spritesPrefix,
          fileHashes: fileHashes,
        );
      }

      // 3. Optionally copy generated gallery images
      if (includeGeneratedImages &&
          generatedImagesDir != null &&
          await generatedImagesDir.exists()) {
        transferred += await _mirrorDirectoryOut(
          sourceDir: generatedImagesDir,
          syncRoot: root,
          relativePrefix: galleryPrefix,
          fileHashes: fileHashes,
        );
      }

      // 4. Write manifest atomically last so external sync tools (Syncthing /
      //    OneDrive) see a consistent snapshot.
      final manifest = SyncManifest(
        schemaVersion: SyncManifest.currentSchemaVersion,
        appVersion: appVersion,
        sourcePlatform: _platformName,
        updatedAt: now,
        files: fileHashes,
        characterId: appState['characterId'] as String?,
        messageCount: _countList(appState['messages']),
        memoryCount: _countList(appState['memories']),
        includeGeneratedImages: includeGeneratedImages,
      );
      final manifestBytes = utf8.encode(
        const JsonEncoder.withIndent('  ').convert(manifest.toJson()),
      );
      await _writeFileAtomic(
        File(
          '${root.path}${Platform.pathSeparator}${SyncManifest.syncManifestFilename}',
        ),
        manifestBytes,
      );

      return SyncOperationResult(
        success: true,
        filesTransferred: transferred,
        timestamp: now,
        manifest: manifest,
      );
    } catch (e) {
      return SyncOperationResult(
        success: false,
        filesTransferred: 0,
        timestamp: now,
        error: e.toString(),
      );
    }
  }

  /// Pulls the latest snapshot from [directoryPath], verifying SHA-256
  /// integrity of every listed file and restoring sprite/gallery assets.
  Future<SyncOperationResult> pullFromDirectory({
    required String directoryPath,
    Directory? targetImageSpritesDir,
    Directory? targetGeneratedImagesDir,
  }) async {
    final now = _clock().toUtc();
    try {
      final root = Directory(directoryPath.trim());
      if (!await root.exists()) {
        return SyncOperationResult(
          success: false,
          filesTransferred: 0,
          timestamp: now,
          error: 'Sync directory does not exist',
        );
      }

      final manifestFile = File(
        '${root.path}${Platform.pathSeparator}${SyncManifest.syncManifestFilename}',
      );
      if (!await manifestFile.exists()) {
        return SyncOperationResult(
          success: false,
          filesTransferred: 0,
          timestamp: now,
          error: 'No sync snapshot found in directory',
        );
      }

      final decodedManifest = jsonDecode(await manifestFile.readAsString());
      if (decodedManifest is! Map<String, dynamic>) {
        throw const FormatException('Invalid manifest JSON');
      }
      final manifest = SyncManifest.fromJson(decodedManifest);

      Map<String, dynamic>? restoredState;
      var transferred = 0;

      for (final entry in manifest.files.entries) {
        final relPath = normalizeRelativePath(entry.key);
        final expectedHash = entry.value;
        final sourceFile = _resolveTarget(root, relPath);
        if (!await sourceFile.exists()) {
          throw FileSystemException('Missing synced file', relPath);
        }
        final bytes = await sourceFile.readAsBytes();
        final actualHash = await sha256Hex(bytes);
        if (actualHash != expectedHash) {
          throw FormatException('Checksum mismatch for $relPath');
        }

        if (relPath == stateRelativePath) {
          final parsed = jsonDecode(utf8.decode(bytes));
          if (parsed is! Map<String, dynamic>) {
            throw const FormatException('Synced app_state.json is invalid');
          }
          restoredState = parsed;
          transferred += 1;
        } else if (relPath.startsWith(spritesPrefix) &&
            targetImageSpritesDir != null) {
          final subRel = relPath.substring(spritesPrefix.length);
          await _writeFileAtomic(
            _resolveTarget(targetImageSpritesDir, subRel),
            bytes,
          );
          transferred += 1;
        } else if (relPath.startsWith(galleryPrefix) &&
            targetGeneratedImagesDir != null) {
          final subRel = relPath.substring(galleryPrefix.length);
          await _writeFileAtomic(
            _resolveTarget(targetGeneratedImagesDir, subRel),
            bytes,
          );
          transferred += 1;
        }
      }

      if (restoredState == null) {
        throw const FormatException('Manifest did not contain app_state.json');
      }

      return SyncOperationResult(
        success: true,
        filesTransferred: transferred,
        timestamp: now,
        manifest: manifest,
        restoredState: restoredState,
      );
    } catch (e) {
      return SyncOperationResult(
        success: false,
        filesTransferred: 0,
        timestamp: now,
        error: e.toString(),
      );
    }
  }

  SyncComparisonStatus _compareTimestamps(DateTime? local, DateTime remote) {
    if (local == null) return SyncComparisonStatus.remoteNewer;
    final diffSeconds = local.toUtc().difference(remote.toUtc()).inSeconds;
    if (diffSeconds.abs() <= 2) return SyncComparisonStatus.inSync;
    return diffSeconds > 0
        ? SyncComparisonStatus.localNewer
        : SyncComparisonStatus.remoteNewer;
  }

  Future<int> _mirrorDirectoryOut({
    required Directory sourceDir,
    required Directory syncRoot,
    required String relativePrefix,
    required Map<String, String> fileHashes,
  }) async {
    var count = 0;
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
      final normalized = normalizeRelativePath('$relativePrefix$relative');
      final bytes = await entity.readAsBytes();
      await _writeFileAtomic(_resolveTarget(syncRoot, normalized), bytes);
      fileHashes[normalized] = await sha256Hex(bytes);
      count += 1;
    }
    return count;
  }

  File _resolveTarget(Directory root, String normalizedRelPath) {
    final segments = normalizedRelPath.split('/');
    final joined = [root.path, ...segments].join(Platform.pathSeparator);
    return File(joined);
  }

  Future<void> _writeFileAtomic(File target, List<int> bytes) async {
    await target.parent.create(recursive: true);
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsBytes(bytes, flush: true);
    if (await target.exists()) {
      await target.delete();
    }
    await tmp.rename(target.path);
  }

  int _countList(Object? value) => value is List ? value.length : 0;
}
