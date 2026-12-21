import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'vrm_model_descriptor.dart';

const maxVrmArchiveBytes = 128 * 1024 * 1024;
const maxVrmExpandedBytes = 256 * 1024 * 1024;
const maxVrmFileBytes = 128 * 1024 * 1024;
const maxVrmArchiveEntries = 256;

/// Metadata for a locally imported VRM model bundle.
class LocalVrmModel {
  const LocalVrmModel({
    required this.id,
    required this.characterId,
    required this.label,
    required this.directory,
    required this.modelFileName,
    required this.manifestFileName,
    this.performanceMappingFileName,
    this.sourceFingerprint,
  });

  final String id;
  final String characterId;
  final String label;
  final String directory;
  final String modelFileName;
  final String manifestFileName;
  final String? performanceMappingFileName;
  final String? sourceFingerprint;
}

/// Manages user-imported VRM models (`.vrm` / `.glb` and optional `.vrma`
/// animation bundles) stored under `<ApplicationSupport>/imported_vrm/`.
class LocalVrmStore {
  LocalVrmStore._();

  @visibleForTesting
  factory LocalVrmStore.forTesting() => LocalVrmStore._();

  static final instance = LocalVrmStore._();

  Directory? _root;
  Future<void>? _initializing;
  Future<void> _pending = Future<void>.value();
  final List<_StoredVrmModel> _records = [];

  bool get isInitialized => _root != null;

  List<LocalVrmModel> get models {
    final root = _root;
    if (root == null) return const [];
    return List.unmodifiable(_records.map((r) => r.toModel(root)));
  }

  List<LocalVrmModel> modelsFor(String characterId) => List.unmodifiable(
    models.where((model) => model.characterId == characterId),
  );

  LocalVrmModel? byId(String id, {required String characterId}) {
    for (final model in modelsFor(characterId)) {
      if (model.id == id) return model;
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
    final root = Directory('${support.path}/imported_vrm').absolute;
    final rootType = await FileSystemEntity.type(root.path, followLinks: false);
    if (rootType != FileSystemEntityType.notFound &&
        rootType != FileSystemEntityType.directory) {
      throw const FileSystemException('VRM 存储目录不是普通目录');
    }
    await root.create(recursive: true);

    final index = File('${root.path}/vrm_models.json');
    final loaded = <_StoredVrmModel>[];
    if (await index.exists()) {
      try {
        final raw = await index.readAsString();
        final decoded = jsonDecode(raw);
        if (decoded is Map &&
            decoded['version'] == 1 &&
            decoded['models'] is List) {
          final seen = <String>{};
          for (final entry in decoded['models'] as List) {
            try {
              final record = _StoredVrmModel.fromJson(entry);
              final key = '${record.characterId}/${record.id}';
              if (!seen.add(key)) continue;
              final modelFile = File(
                '${root.path}/${record.characterId}/${record.id}/${record.modelFileName}',
              );
              if (await modelFile.exists()) {
                loaded.add(record);
              }
            } on Object {
              // Skip corrupted entries rather than failing startup.
            }
          }
        }
      } on Object {
        // Recover cleanly if index JSON is corrupted.
      }
    }

    _records
      ..clear()
      ..addAll(loaded);
    _root = root;
  }

  /// Imports a raw `.vrm`/`.glb` binary or a `.zip` package containing a
  /// `.vrm`/`.glb` model and optional `.vrma` animation files.
  Future<LocalVrmModel> importPackage(
    Uint8List bytes, {
    required String characterId,
    required Map<String, Object?> manifest,
    Uint8List? performanceMapping,
    String? sourceFingerprint,
    String? labelOverride,
  }) => _enqueue(() async {
    await initialize();
    if (bytes.isEmpty || bytes.length > maxVrmArchiveBytes) {
      throw const FormatException('VRM 文件为空或超过 128 MB 上限');
    }

    final cleanCharacterId = _sanitizeSegment(characterId, fallback: 'ryza');
    final extracted = <String, Uint8List>{};
    String? entryFile;

    if (_isGlb(bytes)) {
      entryFile = 'model.vrm';
      extracted[entryFile] = bytes;
    } else {
      final archive = ZipDecoder().decodeBytes(bytes, verify: true);
      if (archive.length > maxVrmArchiveEntries) {
        throw const FormatException('VRM ZIP 条目数量超过上限');
      }
      var expanded = 0;
      final seenLower = <String>{};
      for (final file in archive) {
        if (!file.isFile) continue;
        final rel = _safeRelativePath(file.name);
        if (!_isAllowedVrmAsset(rel)) continue;
        final lower = rel.toLowerCase();
        if (!seenLower.add(lower)) {
          throw FormatException('VRM ZIP 包含重复路径：$rel');
        }
        final fileBytes = file.content;
        if (fileBytes.length > maxVrmFileBytes) {
          throw FormatException('VRM 文件超过单文件大小上限：$rel');
        }
        expanded += fileBytes.length;
        if (expanded > maxVrmExpandedBytes) {
          throw const FormatException('VRM ZIP 解压体积超过 256 MB 上限');
        }
        if (lower.endsWith('.vrm') || lower.endsWith('.glb')) {
          if (entryFile != null) {
            throw const FormatException('VRM ZIP 只能包含一个 .vrm/.glb 主模型');
          }
          entryFile = rel;
        }
        extracted[rel] = fileBytes;
      }
    }

    if (entryFile == null) {
      throw const FormatException('未在导入包中找到 .vrm 或 .glb 文件');
    }

    final rawLabel = (labelOverride ?? manifest['label'] as String? ?? '')
        .trim();
    final label = rawLabel.isEmpty ? 'VRM 角色' : rawLabel;
    final id = _generateModelId(cleanCharacterId);

    final root = _root!;
    final targetDir = Directory('${root.path}/$cleanCharacterId/$id');
    await targetDir.create(recursive: true);

    try {
      for (final entry in extracted.entries) {
        final outFile = File('${targetDir.path}/${entry.key}');
        await outFile.parent.create(recursive: true);
        await outFile.writeAsBytes(entry.value, flush: true);
      }

      const manifestName = 'vrm_manifest.json';
      final normalizedManifest = Map<String, Object?>.from(manifest)
        ..['modelId'] = id
        ..['label'] = label;
      await File('${targetDir.path}/$manifestName').writeAsString(
        const JsonEncoder.withIndent('  ').convert(normalizedManifest),
        flush: true,
      );

      String? mappingName;
      if (performanceMapping != null && performanceMapping.isNotEmpty) {
        mappingName = 'performance_mapping.json';
        await File('${targetDir.path}/$mappingName')
            .writeAsBytes(performanceMapping, flush: true);
      }

      final record = _StoredVrmModel(
        id: id,
        characterId: cleanCharacterId,
        label: label,
        modelFileName: entryFile,
        manifestFileName: manifestName,
        performanceMappingFileName: mappingName,
        sourceFingerprint: sourceFingerprint,
      );
      _records.add(record);
      await _persistIndex();
      return record.toModel(root);
    } on Object {
      if (await targetDir.exists()) {
        await targetDir.delete(recursive: true).catchError((_) => targetDir);
      }
      rethrow;
    }
  });

  /// Persists the user's preferred orbit/zoom/pan camera preset for a VRM model.
  Future<void> updateCameraPreset(
    String id, {
    required String characterId,
    required VrmCameraPreset camera,
  }) => _enqueue(() async {
    await initialize();
    final model = byId(id, characterId: characterId);
    if (model == null) return;
    final manifestFile = File('${model.directory}/${model.manifestFileName}');
    Map<String, Object?> data = {};
    if (await manifestFile.exists()) {
      try {
        final decoded = jsonDecode(await manifestFile.readAsString());
        if (decoded is Map) {
          data = decoded.map((k, v) => MapEntry('$k', v));
        }
      } on Object {
        data = {};
      }
    }
    data['camera'] = camera.clamped().toJson();
    await manifestFile.writeAsString(
      const JsonEncoder.withIndent('  ').convert(data),
      flush: true,
    );
  });

  /// Deletes a locally imported VRM model and its extracted directory.
  Future<bool> deleteModel(String id, {required String characterId}) =>
      _enqueue(() async {
        await initialize();
        final index = _records.indexWhere(
          (r) => r.id == id && r.characterId == characterId,
        );
        if (index < 0) return false;
        final removed = _records.removeAt(index);
        await _persistIndex();
        final dir = Directory(
          '${_root!.path}/${removed.characterId}/${removed.id}',
        );
        if (await dir.exists()) {
          await dir.delete(recursive: true);
        }
        return true;
      });

  Future<void> _persistIndex() async {
    final root = _root!;
    final indexFile = File('${root.path}/vrm_models.json');
    final tmpFile = File('${root.path}/vrm_models.json.tmp');
    final payload = const JsonEncoder.withIndent('  ').convert({
      'version': 1,
      'models': [for (final record in _records) record.toJson()],
    });
    await tmpFile.writeAsString(payload, flush: true);
    if (await indexFile.exists()) {
      await indexFile.delete();
    }
    await tmpFile.rename(indexFile.path);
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

  String _generateModelId(String characterId) {
    final rng = Random.secure();
    for (var attempt = 0; attempt < 32; attempt++) {
      final token = List.generate(
        8,
        (_) => rng.nextInt(36).toRadixString(36),
      ).join();
      final candidate = 'vrm_$token';
      final exists = _records.any(
        (r) => r.characterId == characterId && r.id == candidate,
      );
      if (!exists) return candidate;
    }
    return 'vrm_${DateTime.now().millisecondsSinceEpoch}';
  }

  static bool _isGlb(Uint8List bytes) =>
      bytes.length >= 12 &&
      bytes[0] == 0x67 && // g
      bytes[1] == 0x6C && // l
      bytes[2] == 0x54 && // T
      bytes[3] == 0x46; // F

  static bool _isAllowedVrmAsset(String path) {
    final lower = path.toLowerCase();
    return const [
      '.vrm',
      '.glb',
      '.vrma',
      '.png',
      '.jpg',
      '.jpeg',
      '.webp',
      '.json',
    ].any(lower.endsWith);
  }

  static String _sanitizeSegment(String value, {required String fallback}) {
    final cleaned = value.trim().replaceAll(RegExp(r'[^a-zA-Z0-9_\-]'), '_');
    return cleaned.isEmpty ? fallback : cleaned;
  }

  static String _safeRelativePath(String raw) {
    final normalized = raw.replaceAll('\\', '/');
    if (normalized.isEmpty ||
        normalized.startsWith('/') ||
        normalized.length > 512) {
      throw FormatException('非法的 VRM 压缩包路径：$raw');
    }
    final segments = normalized.split('/');
    if (segments.any(
      (s) =>
          s.isEmpty ||
          s == '.' ||
          s == '..' ||
          RegExp(r'[\x00-\x1f\x7f<>:"|?*]').hasMatch(s),
    )) {
      throw FormatException('非法的 VRM 压缩包路径：$raw');
    }
    return segments.join('/');
  }
}

class _StoredVrmModel {
  const _StoredVrmModel({
    required this.id,
    required this.characterId,
    required this.label,
    required this.modelFileName,
    required this.manifestFileName,
    this.performanceMappingFileName,
    this.sourceFingerprint,
  });

  final String id;
  final String characterId;
  final String label;
  final String modelFileName;
  final String manifestFileName;
  final String? performanceMappingFileName;
  final String? sourceFingerprint;

  LocalVrmModel toModel(Directory root) => LocalVrmModel(
    id: id,
    characterId: characterId,
    label: label,
    directory: '${root.path}/$characterId/$id',
    modelFileName: modelFileName,
    manifestFileName: manifestFileName,
    performanceMappingFileName: performanceMappingFileName,
    sourceFingerprint: sourceFingerprint,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'characterId': characterId,
    'label': label,
    'modelFileName': modelFileName,
    'manifestFileName': manifestFileName,
    if (performanceMappingFileName != null)
      'performanceMappingFileName': performanceMappingFileName,
    if (sourceFingerprint != null) 'sourceFingerprint': sourceFingerprint,
  };

  factory _StoredVrmModel.fromJson(Object? value) {
    if (value is! Map) throw const FormatException('Invalid VRM model record');
    String req(String key) {
      final raw = value[key];
      if (raw is! String || raw.trim().isEmpty) {
        throw FormatException('Missing VRM model field: $key');
      }
      return raw.trim();
    }

    return _StoredVrmModel(
      id: req('id'),
      characterId: req('characterId'),
      label: req('label'),
      modelFileName: req('modelFileName'),
      manifestFileName: req('manifestFileName'),
      performanceMappingFileName:
          (value['performanceMappingFileName'] as String?)?.trim(),
      sourceFingerprint: (value['sourceFingerprint'] as String?)?.trim(),
    );
  }
}
