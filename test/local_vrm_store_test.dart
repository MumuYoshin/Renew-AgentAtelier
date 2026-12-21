import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renew_atelier/src/character_expression.dart';
import 'package:renew_atelier/src/local_vrm_store.dart';
import 'package:renew_atelier/src/model_performance_mapping.dart';
import 'package:renew_atelier/src/model_resource_catalog.dart';
import 'package:renew_atelier/src/vrm_model_descriptor.dart';

Uint8List _minimalVrm1Glb() {
  final gltf = {
    'asset': {'version': '2.0'},
    'extensions': {
      'VRMC_vrm': {
        'specVersion': '1.0',
        'humanoid': {
          'humanBones': {
            'hips': {'node': 0},
            'head': {'node': 1},
          },
        },
        'expressions': {
          'preset': {
            'happy': {},
            'angry': {},
            'sad': {},
            'relaxed': {},
            'blink': {},
            'aa': {},
            'oh': {},
          },
          'custom': {'blush': {}},
        },
      },
    },
  };
  List<int> jsonBytes = utf8.encode(jsonEncode(gltf));
  while (jsonBytes.length % 4 != 0) {
    jsonBytes = [...jsonBytes, 0x20];
  }
  final totalLength = 12 + 8 + jsonBytes.length;
  final out = BytesBuilder();
  final header = ByteData(12)
    ..setUint32(0, 0x46546C67, Endian.little) // glTF
    ..setUint32(4, 2, Endian.little)
    ..setUint32(8, totalLength, Endian.little);
  final chunk = ByteData(8)
    ..setUint32(0, jsonBytes.length, Endian.little)
    ..setUint32(4, 0x4E4F534A, Endian.little); // JSON
  out.add(header.buffer.asUint8List());
  out.add(chunk.buffer.asUint8List());
  out.add(jsonBytes);
  return out.toBytes();
}

Uint8List _zip(Map<String, List<int>> files) {
  final archive = Archive();
  for (final entry in files.entries) {
    archive.addFile(ArchiveFile.bytes(entry.key, entry.value));
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('vrm_store_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('defaultForVrm and toVrmManifest map standard expressions, lipSync, blink, and VRMA', () async {
    final pkg = _zip({
      'avatar/alice.vrm': _minimalVrm1Glb(),
      'avatar/anims/idle_soft.vrma': utf8.encode('vrma'),
      'avatar/anims/wave.vrma': utf8.encode('vrma'),
    });
    final catalog = await inspectModelResources(
      pkg,
      format: ModelResourceFormat.vrm,
    );

    final mapping = ModelPerformanceMapping.defaultForVrm(catalog);
    expect(mapping.label, 'alice');
    expect(mapping.idle, 'animation:idle_soft');
    expect(mapping.actions['wave']?.target, 'animation:wave');
    expect(mapping.expressions['happy']?.target, 'expression:happy');
    expect(mapping.expressions['shy']?.target, 'expression:blush');

    final manifest = mapping.toVrmManifest(catalog);
    final descriptor = VrmModelDescriptor.fromJson(manifest);
    expect(descriptor.idleVrmaPath, 'avatar/anims/idle_soft.vrma');
    expect(descriptor.actions['wave']?.vrmaPath, 'avatar/anims/wave.vrma');
    expect(descriptor.expressions[CharacterExpression.happy], 'happy');
    expect(descriptor.expressions[CharacterExpression.shy], 'blush');
    expect(descriptor.lipSync['aa'], 'aa');
    expect(descriptor.lipSync['oh'], 'oh');
    expect(descriptor.blinkExpression, 'blink');
  });

  test('LocalVrmStore imports raw .vrm, persists camera presets, reloads, and deletes', () async {
    final store = LocalVrmStore.forTesting();
    await store.initialize(storageDirectory: tempDir);

    final glb = _minimalVrm1Glb();
    final catalog = await inspectModelResources(
      glb,
      format: ModelResourceFormat.vrm,
    );
    final mapping = ModelPerformanceMapping.defaultForVrm(catalog);

    final imported = await store.importPackage(
      glb,
      characterId: 'ryza',
      manifest: mapping.toVrmManifest(catalog),
      performanceMapping: Uint8List.fromList(
        utf8.encode(jsonEncode(mapping.toJson())),
      ),
      sourceFingerprint: catalog.sourceFingerprint,
      labelOverride: 'My Original Character',
    );

    expect(imported.label, 'My Original Character');
    expect(
      await File('${imported.directory}/${imported.modelFileName}').exists(),
      isTrue,
    );
    expect(
      await File('${imported.directory}/${imported.manifestFileName}').exists(),
      isTrue,
    );

    const customCam = VrmCameraPreset(
      yaw: 0.45,
      pitch: -0.12,
      distanceScale: 0.8,
      panX: 0.1,
      panY: -0.05,
    );
    await store.updateCameraPreset(
      imported.id,
      characterId: 'ryza',
      camera: customCam,
    );

    final reloadedManifest = VrmModelDescriptor.tryParse(
      await File('${imported.directory}/${imported.manifestFileName}')
          .readAsString(),
    );
    expect(reloadedManifest?.camera, customCam);

    // Reload from disk in a fresh store instance.
    final secondStore = LocalVrmStore.forTesting();
    await secondStore.initialize(storageDirectory: tempDir);
    expect(secondStore.modelsFor('ryza').length, 1);
    expect(secondStore.modelsFor('ryza').single.id, imported.id);

    final deleted = await secondStore.deleteModel(
      imported.id,
      characterId: 'ryza',
    );
    expect(deleted, isTrue);
    expect(secondStore.modelsFor('ryza'), isEmpty);
    expect(await Directory(imported.directory).exists(), isFalse);
  });

  test('LocalVrmStore rejects unsafe ZIP paths', () async {
    final store = LocalVrmStore.forTesting();
    await store.initialize(storageDirectory: tempDir);

    final unsafe = _zip({'../escape.vrm': _minimalVrm1Glb()});
    await expectLater(
      store.importPackage(
        unsafe,
        characterId: 'ryza',
        manifest: const {'label': 'Unsafe'},
      ),
      throwsFormatException,
    );
  });
}
