import 'dart:io';
import 'dart:typed_data';

import '../../stage/stage.dart';
import '../../../src/character_appearance.dart';

/// Repository coordinating user-imported character appearances across
/// Image Sprite (single portrait / multi-expression differential), Live2D,
/// and Spine formats.
class CompanionCharacterRepository {
  CompanionCharacterRepository({LocalImageSpriteStore? spriteStore})
    : _spriteStore = spriteStore ?? LocalImageSpriteStore.instance;

  final LocalImageSpriteStore _spriteStore;

  LocalImageSpriteStore get spriteStore => _spriteStore;

  Future<void> initialize({Directory? storageDirectory}) async {
    await _spriteStore.initialize(storageDirectory: storageDirectory);
    registerLocalSkinAppearances();
  }

  /// Creates a ready-to-chat character appearance from a single portrait image.
  Future<ImageSpritePack> createFromSingleImage({
    required File imageFile,
    required String characterId,
    String? displayName,
  }) async {
    final pack = await _spriteStore.importSingleImage(
      imageFile: imageFile,
      characterId: characterId,
      label: displayName,
    );
    registerLocalSkinAppearances();
    return pack;
  }

  /// Creates a multi-expression character appearance from a folder of images.
  Future<ImageSpritePack> createFromExpressionFolder({
    required Directory folder,
    required String characterId,
    String? displayName,
  }) async {
    final pack = await _spriteStore.importExpressionFolder(
      folder: folder,
      characterId: characterId,
      label: displayName,
    );
    registerLocalSkinAppearances();
    return pack;
  }

  /// Creates a multi-expression character appearance from a ZIP archive.
  Future<ImageSpritePack> createFromSpriteZip({
    required Uint8List bytes,
    required String characterId,
    String? displayName,
    String? archiveName,
  }) async {
    final pack = await _spriteStore.importZipBytes(
      bytes: bytes,
      characterId: characterId,
      label: displayName,
      archiveName: archiveName,
    );
    registerLocalSkinAppearances();
    return pack;
  }

  Future<bool> removeSpritePack({
    required String id,
    required String characterId,
  }) async {
    final removed = await _spriteStore.remove(id: id, characterId: characterId);
    if (removed) {
      characterAppearances.removeWhere(
        (appearance) =>
            appearance.id == id &&
            appearance.characterId == characterId &&
            appearance.isImageSprite,
      );
    }
    return removed;
  }

  List<ImageSpritePack> listSpritePacks(String characterId) =>
      _spriteStore.packsFor(characterId);

  ImageSpritePack? resolveSpritePack(CharacterAppearance? appearance) {
    if (appearance == null || !appearance.isImageSprite) return null;
    return _spriteStore.byId(appearance.id, characterId: appearance.characterId);
  }

  StageRenderFormat resolveStageFormat(CharacterAppearance? appearance) {
    if (appearance == null) return StageRenderFormat.none;
    if (appearance.isImageSprite) return StageRenderFormat.imageSprite;
    if (appearance.isVrm) return StageRenderFormat.vrm;
    if (appearance.isLive2d) return StageRenderFormat.live2d;
    if (appearance.hasImportedSpine) return StageRenderFormat.spine;
    return StageRenderFormat.none;
  }
}
