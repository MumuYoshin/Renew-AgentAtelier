import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../../../src/character_expression.dart';
import '../../../src/model_package_store.dart';
import '../models/stage_models.dart';

const maxImageSpriteArchiveBytes = 64 * 1024 * 1024;
const maxImageSpriteExpandedBytes = 128 * 1024 * 1024;
const maxImageSpriteFileBytes = 32 * 1024 * 1024;
const maxImageSpriteArchiveEntries = 256;

/// Manages user-imported image sprite / multi-expression differential packs.
///
/// Supports zero-friction creation from:
/// 1. A single portrait image (PNG / WebP / JPG)
/// 2. A folder of expression differential images (with optional `sprite_manifest.json`)
/// 3. A ZIP archive containing expression differential images
class LocalImageSpriteStore {
  LocalImageSpriteStore._(this._packages);

  @visibleForTesting
  factory LocalImageSpriteStore.forTesting({ModelPackageStore? packageStore}) =>
      LocalImageSpriteStore._(packageStore ?? ModelPackageStore.forTesting());

  static final instance = LocalImageSpriteStore._(ModelPackageStore.instance);

  final ModelPackageStore _packages;
  Directory? _root;
  Future<void>? _initializing;
  Future<void> _pending = Future<void>.value();
  final List<_StoredSpritePack> _records = [];

  bool get isInitialized => _root != null;

  List<ImageSpritePack> get packs {
    final root = _root;
    if (root == null) return const [];
    return List.unmodifiable(_records.map((r) => r.toPack(root)));
  }

  List<ImageSpritePack> packsFor(String characterId) => List.unmodifiable(
    packs.where((pack) => pack.characterId == characterId),
  );

  ImageSpritePack? byId(String id, {required String characterId}) {
    for (final pack in packsFor(characterId)) {
      if (pack.id == id) return pack;
    }
    return null;
  }

  Future<void> initialize({Directory? storageDirectory}) {
    if (_root != null) return Future<void>.value();
    return _initializing ??= _initialize(storageDirectory).whenComplete(() {
      _initializing = null;
    });
  }

  Future<void> _initialize(Directory? storageDirectory) async {
    final support = storageDirectory ?? await getApplicationSupportDirectory();
    await _packages.initialize(storageDirectory: support);
    final root = Directory('${support.path}/imported_sprites').absolute;
    await root.create(recursive: true);

    final index = File('${root.path}/sprites.json');
    final loaded = <_StoredSpritePack>[];
    if (await index.exists()) {
      final raw = await index.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is Map && decoded['version'] == 1 && decoded['packs'] is List) {
        final seen = <String>{};
        for (final entry in decoded['packs'] as List) {
          try {
            final record = _StoredSpritePack.fromJson(entry);
            final key = '${record.characterId}/${record.id}';
            if (!seen.add(key)) continue;
            final packDir = Directory('${root.path}/${record.characterId}/${record.id}');
            final defaultFile = File('${packDir.path}/${record.defaultImageFile}');
            if (await defaultFile.exists()) {
              await _ensurePackageForRecord(packDir, record);
              loaded.add(record);
            }
          } on Object {
            // Skip corrupted entries rather than failing startup.
          }
        }
      }
    }

    _records
      ..clear()
      ..addAll(loaded);
    _root = root;
  }

  Future<void> _ensurePackageForRecord(
    Directory packDir,
    _StoredSpritePack record,
  ) async {
    if (await _packages.exists(record.id)) return;
    final files = <String, Uint8List>{};
    await for (final entity in packDir.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = _basename(entity.path);
      if (name.isEmpty || name.startsWith('.')) continue;
      files[name] = await entity.readAsBytes();
    }
    if (files.isEmpty) return;
    await _packages.ensureModel(
      modelId: record.id,
      format: 'image_sprite',
      label: record.label,
      ownerCharacterId: record.characterId,
      files: files,
    );
  }

  /// Imports a single portrait image as a ready-to-chat character sprite pack.
  Future<ImageSpritePack> importSingleImage({
    required File imageFile,
    required String characterId,
    String? label,
  }) => _enqueue(() async {
    await initialize();
    if (!await imageFile.exists()) {
      throw FileSystemException('找不到立繪圖片檔案', imageFile.path);
    }
    final fileName = _basename(imageFile.path);
    if (!isSupportedSpriteImagePath(fileName)) {
      throw FormatException('不支援的圖片格式：$fileName（僅支援 PNG/WebP/JPG）');
    }
    final bytes = await imageFile.readAsBytes();
    if (bytes.isEmpty || bytes.length > maxImageSpriteFileBytes) {
      throw const FormatException('圖片檔案大小超出限制或為空');
    }
    final cleanLabel = _resolveLabel(label, fallbackFromPath: fileName);
    final sanitizedName = _sanitizeFileName(fileName);
    return _commitFiles(
      characterId: characterId,
      label: cleanLabel,
      files: {sanitizedName: bytes},
      manifestJson: null,
    );
  });

  /// Imports a folder of expression differential images (and optional
  /// `sprite_manifest.json`) as a character sprite pack.
  Future<ImageSpritePack> importExpressionFolder({
    required Directory folder,
    required String characterId,
    String? label,
  }) => _enqueue(() async {
    await initialize();
    if (!await folder.exists()) {
      throw FileSystemException('找不到差分資料夾', folder.path);
    }
    final files = <String, Uint8List>{};
    Map<String, dynamic>? manifestJson;
    var totalBytes = 0;

    final entries = await folder.list(followLinks: false).toList();
    entries.sort((a, b) => a.path.compareTo(b.path));
    for (final entity in entries) {
      if (entity is! File) continue;
      final name = _basename(entity.path);
      if (name.startsWith('.')) continue;
      if (name.toLowerCase() == 'sprite_manifest.json') {
        final raw = await entity.readAsString();
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          manifestJson = decoded;
        }
        continue;
      }
      if (!isSupportedSpriteImagePath(name)) continue;
      final bytes = await entity.readAsBytes();
      if (bytes.isEmpty || bytes.length > maxImageSpriteFileBytes) {
        throw FormatException('圖片檔案大小超出限制：$name');
      }
      totalBytes += bytes.length;
      if (totalBytes > maxImageSpriteExpandedBytes) {
        throw const FormatException('差分資料夾總大小超出 128MB 限制');
      }
      files[_sanitizeFileName(name)] = bytes;
    }

    if (files.isEmpty) {
      throw const FormatException('資料夾中找不到任何支援的立繪圖片（PNG/WebP/JPG）');
    }

    final cleanLabel = _resolveLabel(
      label ?? manifestJson?['label']?.toString(),
      fallbackFromPath: _basename(folder.path),
    );
    return _commitFiles(
      characterId: characterId,
      label: cleanLabel,
      files: files,
      manifestJson: manifestJson,
    );
  });

  /// Imports a ZIP archive containing portrait / expression differential images.
  Future<ImageSpritePack> importZipBytes({
    required Uint8List bytes,
    required String characterId,
    String? label,
    String? archiveName,
  }) => _enqueue(() async {
    await initialize();
    if (bytes.isEmpty || bytes.length > maxImageSpriteArchiveBytes) {
      throw const FormatException('ZIP 檔案為空或超出 64MB 限制');
    }
    final archive = ZipDecoder().decodeBytes(bytes);
    if (archive.files.length > maxImageSpriteArchiveEntries) {
      throw const FormatException('ZIP 檔案項目過多');
    }

    final files = <String, Uint8List>{};
    Map<String, dynamic>? manifestJson;
    var totalBytes = 0;

    for (final entry in archive.files) {
      if (!entry.isFile) continue;
      final rawPath = entry.name.replaceAll('\\', '/');
      if (rawPath.contains('..') ||
          rawPath.startsWith('/') ||
          rawPath.contains('__MACOSX/')) {
        continue;
      }
      final name = _basename(rawPath);
      if (name.isEmpty || name.startsWith('.')) continue;

      final data = entry.content;

      if (name.toLowerCase() == 'sprite_manifest.json') {
        try {
          final decoded = jsonDecode(utf8.decode(data));
          if (decoded is Map<String, dynamic>) {
            manifestJson = decoded;
          }
        } on Object {
          // Ignore malformed optional manifest and fall back to filename inference.
        }
        continue;
      }

      if (!isSupportedSpriteImagePath(name)) continue;
      if (data.isEmpty || data.length > maxImageSpriteFileBytes) {
        throw FormatException('ZIP 中的圖片超出大小限制：$name');
      }
      totalBytes += data.length;
      if (totalBytes > maxImageSpriteExpandedBytes) {
        throw const FormatException('ZIP 解壓總大小超出 128MB 限制');
      }
      files[_sanitizeFileName(name)] = data;
    }

    if (files.isEmpty) {
      throw const FormatException('ZIP 中找不到任何支援的立繪圖片（PNG/WebP/JPG）');
    }

    final cleanLabel = _resolveLabel(
      label ?? manifestJson?['label']?.toString(),
      fallbackFromPath: archiveName ?? '立繪角色',
    );
    return _commitFiles(
      characterId: characterId,
      label: cleanLabel,
      files: files,
      manifestJson: manifestJson,
    );
  });

  /// Removes an imported sprite pack and deletes its files from disk.
  Future<bool> remove({
    required String id,
    required String characterId,
  }) => _enqueue(() async {
    await initialize();
    final index = _records.indexWhere(
      (record) => record.id == id && record.characterId == characterId,
    );
    if (index < 0) return false;
    final removed = _records.removeAt(index);
    await _persistIndex();
    final dir = Directory('${_root!.path}/${removed.characterId}/${removed.id}');
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
    await _packages.deleteModel(removed.id);
    return true;
  });

  Future<ImageSpritePack> _commitFiles({
    required String characterId,
    required String label,
    required Map<String, Uint8List> files,
    required Map<String, dynamic>? manifestJson,
  }) async {
    final root = _root!;
    final safeCharacterId = _sanitizeSegment(characterId, fallback: 'companion');
    final id = _generatePackId(safeCharacterId);
    final packDir = Directory('${root.path}/$safeCharacterId/$id');
    await packDir.create(recursive: true);
    var packaged = false;

    try {
      for (final entry in files.entries) {
        final target = File('${packDir.path}/${entry.key}');
        await target.writeAsBytes(entry.value, flush: true);
      }

      final resolved = _resolveExpressionMapping(
        fileNames: files.keys.toList(growable: false),
        manifestJson: manifestJson,
      );

      final breathingAmplitude = _parseDouble(
        manifestJson?['breathingAmplitude'],
        fallback: 1.0,
        min: 0.0,
        max: 2.0,
      );
      final breathingPeriodSeconds = _parseDouble(
        manifestJson?['breathingPeriodSeconds'],
        fallback: 3.8,
        min: 1.5,
        max: 10.0,
      );

      await _packages.ensureModel(
        modelId: id,
        format: 'image_sprite',
        label: label,
        ownerCharacterId: safeCharacterId,
        files: files,
      );
      packaged = true;

      final record = _StoredSpritePack(
        id: id,
        characterId: safeCharacterId,
        label: label,
        defaultImageFile: resolved.defaultFile,
        expressionFiles: resolved.expressionFiles,
        breathingAmplitude: breathingAmplitude,
        breathingPeriodSeconds: breathingPeriodSeconds,
      );
      _records.add(record);
      await _persistIndex();
      return record.toPack(root);
    } on Object {
      if (packaged) {
        await _packages.deleteModel(id);
      }
      if (await packDir.exists()) {
        await packDir.delete(recursive: true);
      }
      rethrow;
    }
  }

  ({String defaultFile, Map<CharacterExpression, String> expressionFiles})
  _resolveExpressionMapping({
    required List<String> fileNames,
    required Map<String, dynamic>? manifestJson,
  }) {
    final sorted = List<String>.of(fileNames)..sort();
    final available = sorted.toSet();
    final availableLower = {for (final f in sorted) f.toLowerCase(): f};

    String? matchFile(Object? raw) {
      if (raw is! String) return null;
      final trimmed = _sanitizeFileName(raw.trim());
      if (available.contains(trimmed)) return trimmed;
      return availableLower[trimmed.toLowerCase()];
    }

    final expressionFiles = <CharacterExpression, String>{};

    // 1. Apply explicit manifest mappings first if present.
    final manifestExpressions = manifestJson?['expressions'];
    if (manifestExpressions is Map) {
      for (final entry in manifestExpressions.entries) {
        final expr = characterExpressionFromTag(entry.key.toString());
        final matched = matchFile(entry.value);
        if (matched != null) {
          expressionFiles[expr] = matched;
        }
      }
    }

    // 2. Auto-infer remaining files from filenames.
    String? firstUnmatched;
    for (final file in sorted) {
      final inferred = inferExpressionFromFilename(file);
      if (inferred != null) {
        expressionFiles.putIfAbsent(inferred, () => file);
      } else {
        firstUnmatched ??= file;
      }
    }

    // 3. Determine default/fallback portrait.
    final defaultFile =
        matchFile(manifestJson?['default']) ??
        expressionFiles[CharacterExpression.neutral] ??
        firstUnmatched ??
        sorted.first;

    expressionFiles.putIfAbsent(CharacterExpression.neutral, () => defaultFile);

    return (defaultFile: defaultFile, expressionFiles: expressionFiles);
  }

  Future<void> _persistIndex() async {
    final root = _root!;
    final index = File('${root.path}/sprites.json');
    final temp = File('${root.path}/sprites.json.tmp');
    final payload = jsonEncode({
      'version': 1,
      'packs': [for (final r in _records) r.toJson()],
    });
    await temp.writeAsString(payload, flush: true);
    if (await index.exists()) {
      await index.delete();
    }
    await temp.rename(index.path);
  }

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _pending = _pending.then((_) async {
      try {
        completer.complete(await action());
      } on Object catch (error, stack) {
        completer.completeError(error, stack);
      }
    });
    return completer.future;
  }

  String _generatePackId(String characterId) {
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final suffix = Random().nextInt(0xFFFF).toRadixString(16).padLeft(4, '0');
    return 'sprite_${characterId}_${stamp}_$suffix';
  }

  static String _basename(String path) {
    final normalized = path.replaceAll('\\', '/');
    final idx = normalized.lastIndexOf('/');
    return idx >= 0 ? normalized.substring(idx + 1) : normalized;
  }

  static String _sanitizeSegment(String value, {required String fallback}) {
    final cleaned = value.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
    return cleaned.isEmpty ? fallback : cleaned;
  }

  static String _sanitizeFileName(String name) {
    final base = _basename(name).trim();
    return base.replaceAll(RegExp(r'[<>:"/\\|?*]'), '_');
  }

  static String _resolveLabel(String? explicit, {required String fallbackFromPath}) {
    final trimmed = explicit?.trim() ?? '';
    if (trimmed.isNotEmpty) return trimmed;
    final stem = fallbackFromPath
        .replaceAll(RegExp(r'\.[a-zA-Z0-9]+$'), '')
        .trim();
    return stem.isEmpty ? '立繪角色' : stem;
  }

  static double _parseDouble(
    Object? raw, {
    required double fallback,
    required double min,
    required double max,
  }) {
    if (raw is num && raw.isFinite) {
      return raw.toDouble().clamp(min, max);
    }
    return fallback;
  }
}

class _StoredSpritePack {
  const _StoredSpritePack({
    required this.id,
    required this.characterId,
    required this.label,
    required this.defaultImageFile,
    required this.expressionFiles,
    required this.breathingAmplitude,
    required this.breathingPeriodSeconds,
  });

  final String id;
  final String characterId;
  final String label;
  final String defaultImageFile;
  final Map<CharacterExpression, String> expressionFiles;
  final double breathingAmplitude;
  final double breathingPeriodSeconds;

  ImageSpritePack toPack(Directory root) {
    final dir = '${root.path}/$characterId/$id';
    return ImageSpritePack(
      id: id,
      characterId: characterId,
      label: label,
      directory: dir,
      defaultImagePath: '$dir/$defaultImageFile',
      expressionPaths: {
        for (final entry in expressionFiles.entries)
          entry.key: '$dir/${entry.value}',
      },
      breathingAmplitude: breathingAmplitude,
      breathingPeriodSeconds: breathingPeriodSeconds,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'characterId': characterId,
    'label': label,
    'defaultImageFile': defaultImageFile,
    'expressionFiles': {
      for (final entry in expressionFiles.entries) entry.key.name: entry.value,
    },
    'breathingAmplitude': breathingAmplitude,
    'breathingPeriodSeconds': breathingPeriodSeconds,
  };

  factory _StoredSpritePack.fromJson(Object? raw) {
    if (raw is! Map) throw const FormatException('Invalid sprite pack entry');
    final id = raw['id'];
    final characterId = raw['characterId'];
    final label = raw['label'];
    final defaultImageFile = raw['defaultImageFile'];
    if (id is! String ||
        characterId is! String ||
        label is! String ||
        defaultImageFile is! String) {
      throw const FormatException('Missing required sprite pack fields');
    }
    final exprRaw = raw['expressionFiles'];
    final expressionFiles = <CharacterExpression, String>{};
    if (exprRaw is Map) {
      for (final entry in exprRaw.entries) {
        if (entry.value is String) {
          final expr = characterExpressionFromTag(entry.key.toString());
          expressionFiles[expr] = entry.value as String;
        }
      }
    }
    final amp = raw['breathingAmplitude'];
    final period = raw['breathingPeriodSeconds'];
    return _StoredSpritePack(
      id: id,
      characterId: characterId,
      label: label,
      defaultImageFile: defaultImageFile,
      expressionFiles: expressionFiles,
      breathingAmplitude: amp is num ? amp.toDouble() : 1.0,
      breathingPeriodSeconds: period is num ? period.toDouble() : 3.8,
    );
  }
}
