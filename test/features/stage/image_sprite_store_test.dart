import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renew_atelier/features/stage/stage.dart';
import 'package:renew_atelier/src/app_controller.dart';
import 'package:renew_atelier/src/character_appearance.dart';
import 'package:renew_atelier/src/character_expression.dart';
import 'package:renew_atelier/src/character_runtime_profile.dart';
import 'package:renew_atelier/src/model_package_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Minimal valid 1x1 transparent PNG.
final _samplePng = Uint8List.fromList([
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D,
  0x49, 0x48, 0x44, 0x52, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, 0x00, 0x00, 0x00,
  0x0A, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00,
  0x05, 0x00, 0x01, 0x0D, 0x0A, 0x2D, 0xB4, 0x00, 0x00, 0x00, 0x00, 0x49,
  0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
]);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('renew_sprite_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('inferExpressionFromFilename supports English and Chinese keywords', () {
    expect(inferExpressionFromFilename('normal.png'), CharacterExpression.neutral);
    expect(inferExpressionFromFilename('char_happy.webp'), CharacterExpression.happy);
    expect(inferExpressionFromFilename('立繪_大笑.png'), CharacterExpression.laughing);
    expect(inferExpressionFromFilename('臉紅害羞.png'), CharacterExpression.shy);
    expect(inferExpressionFromFilename('cry_tear.png'), CharacterExpression.crying);
    expect(inferExpressionFromFilename('生氣.jpg'), CharacterExpression.angry);
    expect(inferExpressionFromFilename('難過.png'), CharacterExpression.sad);
    expect(inferExpressionFromFilename('調皮wink.png'), CharacterExpression.tease);
    expect(inferExpressionFromFilename('撒嬌.png'), CharacterExpression.cuddle);
    expect(inferExpressionFromFilename('portrait_01.png'), isNull);
  });

  test('imports single portrait image, syncs ModelPackageStore, and persists across reload', () async {
    final sourceFile = File('${tempDir.path}/luna.png');
    await sourceFile.writeAsBytes(_samplePng);

    final storageDir = Directory('${tempDir.path}/storage');
    final packageStore = ModelPackageStore.forTesting();
    final store = LocalImageSpriteStore.forTesting(packageStore: packageStore);
    await store.initialize(storageDirectory: storageDir);

    final pack = await store.importSingleImage(
      imageFile: sourceFile,
      characterId: 'luna',
      label: '露娜',
    );

    expect(pack.label, '露娜');
    expect(pack.characterId, 'luna');
    expect(pack.hasMultipleExpressions, isFalse);
    expect(await File(pack.defaultImagePath).exists(), isTrue);
    expect(pack.resolvePathFor(CharacterExpression.happy), pack.defaultImagePath);
    expect(await packageStore.exists(pack.id), isTrue);

    // Simulate a legacy sprite imported before ModelPackageStore sync existed:
    // delete its package and verify initialize() repairs it automatically.
    await packageStore.deleteModel(pack.id);
    expect(await packageStore.exists(pack.id), isFalse);

    // Reload from disk with a fresh store instance.
    final reloadedPackages = ModelPackageStore.forTesting();
    final reloaded = LocalImageSpriteStore.forTesting(
      packageStore: reloadedPackages,
    );
    await reloaded.initialize(storageDirectory: storageDir);
    expect(reloaded.packsFor('luna'), hasLength(1));
    expect(reloaded.byId(pack.id, characterId: 'luna')?.label, '露娜');
    expect(await reloadedPackages.exists(pack.id), isTrue);

    // Remove and verify cleanup of both sprite directory and model package.
    expect(await reloaded.remove(id: pack.id, characterId: 'luna'), isTrue);
    expect(reloaded.packsFor('luna'), isEmpty);
    expect(await Directory(pack.directory).exists(), isFalse);
    expect(await reloadedPackages.exists(pack.id), isFalse);
  });

  test('AppController activates imported image sprite without missing package error', () async {
    SharedPreferences.setMockInitialValues({});
    final sourceFile = File('${tempDir.path}/companion.png');
    await sourceFile.writeAsBytes(_samplePng);

    final storageDir = Directory('${tempDir.path}/app_storage');
    final packageStore = ModelPackageStore.forTesting();
    final spriteStore = LocalImageSpriteStore.forTesting(
      packageStore: packageStore,
    );
    await spriteStore.initialize(storageDirectory: storageDir);

    final pack = await spriteStore.importSingleImage(
      imageFile: sourceFile,
      characterId: 'ryza',
      label: '立繪測試',
    );
    characterAppearances.add(
      CharacterAppearance(
        id: pack.id,
        characterId: pack.characterId,
        label: pack.label,
        description: '圖片立繪',
        promptDescription: '圖片立繪角色',
        assetName: pack.id,
        animated: false,
        idleAnimations: const [],
        imageSpriteDirectory: pack.directory,
      ),
    );
    addTearDown(
      () => characterAppearances.removeWhere((item) => item.id == pack.id),
    );

    final controller = await AppController.load(modelPackages: packageStore);
    addTearDown(controller.dispose);

    await controller.setCharacterAppearance(pack.id);
    expect(controller.activeModelId, pack.id);
    expect(controller.selectedCharacterAppearanceId, pack.id);
    expect(
      controller.activeCharacterProfile.renderMode,
      CharacterRenderMode.imageSprite,
    );

    // Verify cold-start restoration finds the image sprite scope cleanly.
    final restored = await AppController.load(modelPackages: packageStore);
    addTearDown(restored.dispose);
    expect(restored.activeModelId, pack.id);
    expect(restored.selectedCharacterAppearanceId, pack.id);
  });

  test('imports multi-expression differential folder with auto-inference and manifest', () async {
    final folder = Directory('${tempDir.path}/aria_sprites');
    await folder.create(recursive: true);
    await File('${folder.path}/base.png').writeAsBytes(_samplePng);
    await File('${folder.path}/aria_happy.png').writeAsBytes(_samplePng);
    await File('${folder.path}/害羞.png').writeAsBytes(_samplePng);
    await File('${folder.path}/custom_tease.png').writeAsBytes(_samplePng);
    await File('${folder.path}/sprite_manifest.json').writeAsString(
      jsonEncode({
        'label': '艾莉亞',
        'default': 'base.png',
        'breathingAmplitude': 1.2,
        'breathingPeriodSeconds': 4.0,
        'expressions': {'tease': 'custom_tease.png'},
      }),
    );

    final storageDir = Directory('${tempDir.path}/storage');
    final store = LocalImageSpriteStore.forTesting();
    await store.initialize(storageDirectory: storageDir);

    final pack = await store.importExpressionFolder(
      folder: folder,
      characterId: 'aria',
    );

    expect(pack.label, '艾莉亞');
    expect(pack.hasMultipleExpressions, isTrue);
    expect(pack.breathingAmplitude, 1.2);
    expect(pack.breathingPeriodSeconds, 4.0);
    expect(pack.resolvePathFor(CharacterExpression.neutral), endsWith('base.png'));
    expect(pack.resolvePathFor(CharacterExpression.happy), endsWith('aria_happy.png'));
    expect(pack.resolvePathFor(CharacterExpression.shy), endsWith('害羞.png'));
    expect(pack.resolvePathFor(CharacterExpression.tease), endsWith('custom_tease.png'));
    // Unmapped expression falls back cleanly to default/neutral.
    expect(pack.resolvePathFor(CharacterExpression.angry), endsWith('base.png'));
  });

  test('imports multi-expression ZIP archive and ignores path traversal entries', () async {
    final archive = Archive()
      ..addFile(ArchiveFile('pack/default.png', _samplePng.length, _samplePng))
      ..addFile(ArchiveFile('pack/happy.png', _samplePng.length, _samplePng))
      ..addFile(ArchiveFile('../evil.png', _samplePng.length, _samplePng));
    final zipBytes = Uint8List.fromList(ZipEncoder().encode(archive));

    final storageDir = Directory('${tempDir.path}/storage');
    final store = LocalImageSpriteStore.forTesting();
    await store.initialize(storageDirectory: storageDir);

    final pack = await store.importZipBytes(
      bytes: zipBytes,
      characterId: 'zip_char',
      archiveName: 'my_companion.zip',
    );

    expect(pack.label, 'my_companion');
    expect(pack.hasMultipleExpressions, isTrue);
    expect(pack.resolvePathFor(CharacterExpression.neutral), endsWith('default.png'));
    expect(pack.resolvePathFor(CharacterExpression.happy), endsWith('happy.png'));
    expect(await File('${tempDir.path}/storage/imported_sprites/evil.png').exists(), isFalse);
  });
}
