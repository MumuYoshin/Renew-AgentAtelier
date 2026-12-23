import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:spine_flutter/spine_flutter.dart' hide Color;

import '../../../core/theme/atelier_semantic_colors.dart';
import '../../../src/app_controller.dart';
import '../../../src/app_localization.dart';
import '../../../src/character_appearance.dart';
import '../../../src/local_live2d_store.dart';
import '../../../src/local_scene_store.dart';
import '../../../src/local_skin_store.dart';
import '../../../src/model_mapping_review_page.dart';
import '../../../src/model_package_store.dart';
import '../../../src/model_performance_mapping.dart';
import '../../../src/model_resource_catalog.dart';
import '../../../src/protected_character_assets.dart';
import '../../../src/runtime_log.dart';
import '../../../src/spine36_player.dart';
import '../../../src/spine_control_templates.dart';

/// M3E x GNOME HIG resource import panel replacing legacy `SkinImportControls`.
///
/// Supports:
/// - Single image sprite (PNG / WebP / JPG)
/// - Multi-expression image sprite folder
/// - Image sprite ZIP archive
/// - Spine / Live2D / Model+Data package / Scene ZIP archives
/// - Spine texture replacement
class ResourceImportPanel extends StatefulWidget {
  const ResourceImportPanel({
    super.key,
    required this.controller,
    this.onImported,
    this.onSceneImported,
    this.onTextureChanged,
  });

  final AppController controller;
  final ValueChanged<CharacterAppearance>? onImported;
  final ValueChanged<LocalSceneImportResult>? onSceneImported;
  final ValueChanged<CharacterAppearance>? onTextureChanged;

  @override
  State<ResourceImportPanel> createState() => _ResourceImportPanelState();
}

class _ResourceImportPanelState extends State<ResourceImportPanel> {
  static const int _maxSceneZipBytes = 256 * 1024 * 1024;
  bool _busy = false;
  String? _statusMessage;
  bool _isError = false;

  AppLanguage get _lang => widget.controller.interfaceLanguage;

  void _setStatus(String message, {bool isError = false}) {
    if (!mounted) return;
    setState(() {
      _statusMessage = message;
      _isError = isError;
    });
  }

  Future<void> _runImportTask(Future<void> Function() task) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _statusMessage = null;
      _isError = false;
    });
    try {
      await task();
    } on Object catch (error, stackTrace) {
      RuntimeLog.instance.error('ResourceImport', error, stackTrace);
      _setStatus(
        _lang.text(
          '導入失敗：$error',
          'Import failed: $error',
          '導入に失敗しました：$error',
        ),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importSingleImageSprite() => _runImportTask(() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['png', 'webp', 'jpg', 'jpeg'],
    );
    if (picked.isEmpty) return;
    final selected = picked.single;
    File? imageFile;
    File? tempFile;
    if (selected.path case final path? when path.isNotEmpty) {
      final candidate = File(path);
      if (await candidate.exists()) {
        imageFile = candidate;
      }
    }
    if (imageFile == null) {
      final bytes = await _readPickedBytes(selected);
      final tempDir = await getTemporaryDirectory();
      tempFile = File(
        '${tempDir.path}/sprite_import_${DateTime.now().millisecondsSinceEpoch}_${selected.name}',
      );
      await tempFile.writeAsBytes(bytes, flush: true);
      imageFile = tempFile;
    }

    try {
      final pack = await widget.controller.importImageSpriteFromFile(
        imageFile,
        activate: true,
      );
      final appearance = characterAppearanceById(
        pack.id,
        characterId: widget.controller.activeCharacterId,
      );
      _setStatus(
        _lang.text(
          '已導入圖片立繪「${pack.label}」並切換啟用',
          'Imported sprite "${pack.label}" and activated.',
          '立ち絵「${pack.label}」を導入して切り替えました',
        ),
      );
      widget.onImported?.call(appearance);
    } finally {
      if (tempFile != null && await tempFile.exists()) {
        try {
          await tempFile.delete();
        } on Object {
          // Ignore temp file cleanup errors.
        }
      }
    }
  });

  Future<void> _importImageSpriteFolder() => _runImportTask(() async {
    final path = await FilePicker.getDirectoryPath();
    if (path == null || path.trim().isEmpty) return;
    final folder = Directory(path);
    if (!await folder.exists()) {
      throw const FormatException('選取的資料夾不存在');
    }
    final pack = await widget.controller.importImageSpriteFromFolder(
      folder,
      activate: true,
    );
    final appearance = characterAppearanceById(
      pack.id,
      characterId: widget.controller.activeCharacterId,
    );
    _setStatus(
      _lang.text(
        '已導入立繪資料夾「${pack.label}」（${pack.availableExpressions.length} 種表情）',
        'Imported sprite folder "${pack.label}" (${pack.availableExpressions.length} expressions).',
        '立ち絵フォルダ「${pack.label}」（${pack.availableExpressions.length} 表情）を導入しました',
      ),
    );
    widget.onImported?.call(appearance);
  });

  Future<void> _importImageSpriteZip() => _runImportTask(() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['zip'],
    );
    if (picked.isEmpty) return;
    final selected = picked.single;
    final bytes = await _readPickedBytes(selected);
    final pack = await widget.controller.importImageSpriteFromZip(
      bytes,
      archiveName: selected.name,
      activate: true,
    );
    final appearance = characterAppearanceById(
      pack.id,
      characterId: widget.controller.activeCharacterId,
    );
    _setStatus(
      _lang.text(
        '已導入立繪壓縮包「${pack.label}」',
        'Imported sprite archive "${pack.label}".',
        '立ち絵アーカイブ「${pack.label}」を導入しました',
      ),
    );
    widget.onImported?.call(appearance);
  });

  Future<void> _importArchive(String kind) => _runImportTask(() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['zip'],
    );
    if (picked.isEmpty) return;
    final selected = picked.single;
    final bytes = await _readPickedBytes(selected);

    if (kind == 'scene') {
      if (bytes.length > _maxSceneZipBytes) {
        throw const FormatException('場景壓縮包超過 256 MB 限制');
      }
      final result = await LocalSceneStore.instance.importPackage(bytes);
      _setStatus(
        _lang.text(
          '已導入 ${result.sceneIds.length} 個場景資源',
          'Imported ${result.sceneIds.length} scene resource(s).',
          '${result.sceneIds.length} 件のシーンを導入しました',
        ),
      );
      widget.onSceneImported?.call(result);
      return;
    }

    DecodedModelPackage? importedPackage;
    var modelBytes = bytes;
    var effectiveFormat = kind;

    if (kind == 'package') {
      if (bytes.length > ModelPackageStore.maxPackageBytes) {
        throw const FormatException('模型資料包體積超過上限');
      }
      importedPackage = ModelPackageStore.decodePackage(bytes);
      modelBytes = importedPackage.modelZip;
      effectiveFormat =
          (importedPackage.manifest['format'] as String? ?? 'spine')
              .toLowerCase();
    }

    final resourceFormat = switch (effectiveFormat) {
      'live2d' => ModelResourceFormat.live2d,
      'vrm' => ModelResourceFormat.vrm,
      _ => ModelResourceFormat.spine,
    };

    final catalog = await inspectModelResources(
      modelBytes,
      format: resourceFormat,
    );

    if (!mounted) return;
    final sourceBase = selected.name.replaceFirst(RegExp(r'\.[^.]+$'), '');
    final compatibleTemplate =
        resourceFormat == ModelResourceFormat.spine &&
            !isSpine36(catalog.runtimeVersion)
        ? SpineControlTemplates.templateForBase(sourceBase)
        : null;
    var preserveTemplate = compatibleTemplate != null;

    final mapping = await Navigator.of(context).push<ModelPerformanceMapping>(
      MaterialPageRoute(
        builder: (_) => ModelMappingReviewPage(
          catalog: catalog,
          controller: widget.controller,
          compatibleTemplateLabel: compatibleTemplate?.label,
          onPreserveTemplateChanged: (value) => preserveTemplate = value,
        ),
      ),
    );
    if (mapping == null || !mounted) return;

    final mappingBytes = Uint8List.fromList(
      utf8.encode(jsonEncode(mapping.toJson())),
    );
    final characterId = widget.controller.activeCharacterId;

    if (resourceFormat == ModelResourceFormat.live2d) {
      final model = await LocalLive2dStore.instance.importPackage(
        modelBytes,
        characterId: characterId,
        manifestOverride: mapping.toLive2dManifest(catalog),
        performanceMapping: mappingBytes,
      );
      await _completeModelImport(
        modelId: model.id,
        format: 'live2d',
        package: importedPackage,
      );
      return;
    }

    if (resourceFormat == ModelResourceFormat.spine) {
      final gestureMapping = preserveTemplate
          ? null
          : Uint8List.fromList(
              utf8.encode(jsonEncode(mapping.toSpineGesture(catalog))),
            );
      final prepared = await LocalSkinStore.instance.preparePackage(
        modelBytes,
        gestureMapping: gestureMapping,
        performanceMapping: mappingBytes,
        preserveCompatibleTemplate: preserveTemplate,
      );
      await _validatePreparedSpine(prepared, catalog);

      final record = await LocalSkinStore.instance.importPackage(
        modelBytes,
        characterId: characterId,
        gestureMapping: gestureMapping,
        performanceMapping: mappingBytes,
        preserveCompatibleTemplate: preserveTemplate,
      );
      await _completeModelImport(
        modelId: record['id']!,
        format: 'spine',
        package: importedPackage,
      );
      return;
    }

    _setStatus(
      _lang.text(
        'VRM 映射已預覽完成（目前尚未支援常駐持久化）',
        'VRM mapping previewed (persistent runtime not yet supported).',
        'VRM マッピングを確認しました（永続化は未対応です）',
      ),
    );
  });

  Future<void> _validatePreparedSpine(
    Map<String, Uint8List> prepared,
    ModelResourceCatalog catalog,
  ) async {
    String? atlasName;
    String? skelName;
    for (final name in prepared.keys) {
      final lower = name.toLowerCase();
      if (lower.endsWith('.atlas')) atlasName ??= name;
      if (lower.endsWith('.skel') || lower.endsWith('.json')) {
        if (!lower.contains('gesture') && !lower.contains('mapping')) {
          skelName ??= name;
        }
      }
    }
    if (atlasName == null || skelName == null) {
      throw const FormatException('Spine 壓縮包缺少 atlas 或骨架檔案');
    }
    final bundle = ProtectedCharacterAssetBundle(prepared);
    if (isSpine36(catalog.runtimeVersion)) {
      final model = await Spine36Model.fromBundle(
        bundle,
        skeleton: skelName,
        atlas: atlasName,
      );
      model.validate();
      return;
    }
    final atlas = await Atlas.fromAsset(atlasName, bundle: bundle);
    try {
      await SkeletonData.fromAsset(atlas, skelName, bundle: bundle);
    } finally {
      atlas.dispose();
    }
  }

  Future<void> _completeModelImport({
    required String modelId,
    required String format,
    DecodedModelPackage? package,
  }) async {
    final characterId = widget.controller.activeCharacterId;
    registerLocalSkinAppearances();
    try {
      if (package != null) {
        await widget.controller.restoreModelPackageData(
          modelId,
          session: package.session,
          saveSlots: package.saveSlots,
          displayName: package.manifest['displayName'] as String?,
        );
        if (package.attachments.isNotEmpty) {
          await ModelPackageStore.instance.saveAttachments(
            modelId,
            package.attachments,
          );
          if (format == 'spine') {
            await LocalSkinStore.instance.restoreModelAttachments(
              modelId,
              characterId: characterId,
            );
          }
        }
      }
      await widget.controller.setCharacterAppearance(modelId);
      final appearance = characterAppearanceById(
        modelId,
        characterId: characterId,
      );
      _setStatus(
        _lang.text(
          '已成功導入模型並切換啟用',
          'Model imported and activated.',
          'モデルを導入して切り替えました',
        ),
      );
      widget.onImported?.call(appearance);
    } on Object {
      if (format == 'live2d') {
        await LocalLive2dStore.instance.removeImportedModel(
          modelId,
          characterId: characterId,
        );
      } else if (format == 'spine') {
        await LocalSkinStore.instance.removeImportedModel(
          modelId,
          characterId: characterId,
        );
      }
      characterAppearances.removeWhere((item) => item.id == modelId);
      rethrow;
    }
  }

  Future<void> _replaceSpineTexture() => _runImportTask(() async {
    final spineAppearances = importedModelAppearances()
        .where((a) => a.hasImportedSpine)
        .toList(growable: false);
    if (spineAppearances.isEmpty) return;

    CharacterAppearance? target = spineAppearances.length == 1
        ? spineAppearances.first
        : await showDialog<CharacterAppearance>(
            context: context,
            builder: (context) => SimpleDialog(
              title: Text(
                _lang.text(
                  '選擇要替換貼圖的 Spine 模型',
                  'Choose Spine model for texture',
                  'テクスチャを置換する Spine モデルを選択',
                ),
              ),
              children: [
                for (final item in spineAppearances)
                  SimpleDialogOption(
                    onPressed: () => Navigator.of(context).pop(item),
                    child: Text(item.label),
                  ),
              ],
            ),
          );
    if (target == null) return;

    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['png'],
    );
    if (picked.isEmpty) return;
    final bytes = await _readPickedBytes(picked.single);

    final originals = await ProtectedCharacterAssets.originalFilesFor(
      target.assetName,
      characterId: target.characterId,
    );
    final originalPngs = originals.entries
        .where((e) => e.key.toLowerCase().endsWith('.png'))
        .toList(growable: false);
    if (originalPngs.length != 1) {
      throw const FormatException('此模型不支援單張貼圖替換');
    }
    final originalBytes = originalPngs.first.value;
    final origSize = pngSize(originalBytes);
    final newSize = pngSize(bytes);
    if (origSize != newSize) {
      throw FormatException(
        '貼圖尺寸不符：需要 ${origSize.$1}x${origSize.$2}，收到 ${newSize.$1}x${newSize.$2}',
      );
    }
    final codec = await ui.instantiateImageCodec(bytes);
    codec.dispose();

    await LocalSkinStore.instance.importTexture(
      target.assetName,
      bytes,
      originalBytes,
    );
    ProtectedCharacterAssets.clearCache();
    _setStatus(
      _lang.text(
        '已替換「${target.label}」的貼圖',
        'Replaced texture for "${target.label}".',
        '「${target.label}」のテクスチャを置換しました',
      ),
    );
    widget.onTextureChanged?.call(target);
  });

  Future<Uint8List> _readPickedBytes(PlatformFile file) async {
    final direct = await file.readAsBytes();
    if (direct.isNotEmpty) {
      return direct;
    }
    if (file.path case final path? when path.isNotEmpty) {
      return File(path).readAsBytes();
    }
    throw const FormatException('無法讀取選取的檔案內容');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AtelierSemanticColors.of(context);
    final hasSpine = importedModelAppearances().any((a) => a.hasImportedSpine);

    return ListView(
      key: const Key('resource_import_panel'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
      children: [
        if (_busy) ...[
          const LinearProgressIndicator(),
          const SizedBox(height: 12),
        ],
        if (_statusMessage != null) ...[
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: _isError
                  ? theme.colorScheme.errorContainer
                  : theme.colorScheme.primaryContainer.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              _statusMessage!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: _isError
                    ? theme.colorScheme.onErrorContainer
                    : theme.colorScheme.onPrimaryContainer,
              ),
            ),
          ),
          const SizedBox(height: 12),
        ],
        _SectionLabel(
          title: _lang.text('圖片立繪（推薦）', 'Image Sprites', '立ち絵画像'),
        ),
        const SizedBox(height: 8),
        _ImportTile(
          key: const Key('import_single_sprite_btn'),
          icon: Icons.image_outlined,
          title: _lang.text(
            '導入單張圖片立繪',
            'Import Single Portrait Image',
            '立ち絵画像を1枚導入',
          ),
          subtitle: _lang.text(
            '支援 PNG / WebP / JPG，自動支援微動態呼吸與對話互動',
            'PNG / WebP / JPG with automatic breathing & micro-motion',
            'PNG / WebP / JPG 対応（呼吸・微モーション自動適用）',
          ),
          enabled: !_busy,
          onTap: _importSingleImageSprite,
        ),
        const SizedBox(height: 8),
        _ImportTile(
          key: const Key('import_sprite_folder_btn'),
          icon: Icons.folder_open_rounded,
          title: _lang.text(
            '導入多表情差分資料夾',
            'Import Expression Folder',
            '表情差分フォルダを導入',
          ),
          subtitle: _lang.text(
            '依檔名自動識別 happy / shy / sad / surprised 等表情',
            'Auto-maps filenames like happy, shy, sad, surprised',
            'ファイル名から happy / shy / sad などの表情を自動対応付け',
          ),
          enabled: !_busy,
          onTap: _importImageSpriteFolder,
        ),
        const SizedBox(height: 8),
        _ImportTile(
          key: const Key('import_sprite_zip_btn'),
          icon: Icons.folder_zip_outlined,
          title: _lang.text(
            '導入圖片立繪 ZIP 包',
            'Import Sprite Archive (.zip)',
            '立ち絵 ZIP パッケージを導入',
          ),
          subtitle: _lang.text(
            '從壓縮包一次匯入整組多表情立繪差分',
            'Import a multi-expression portrait set from a ZIP file',
            'ZIP から表情差分セットを一括導入',
          ),
          enabled: !_busy,
          onTap: _importImageSpriteZip,
        ),
        const SizedBox(height: 18),
        _SectionLabel(
          title: _lang.text('動態模型與場景 ZIP', 'Animated Models & Scenes', 'モデル・シーン ZIP'),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: semantics.tonalCard,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton.tonalIcon(
                key: const Key('import_spine_zip_btn'),
                onPressed: _busy ? null : () => _importArchive('spine'),
                icon: const Icon(Icons.animation_rounded, size: 18),
                label: Text(_lang.text('Spine ZIP', 'Spine ZIP', 'Spine ZIP')),
              ),
              FilledButton.tonalIcon(
                key: const Key('import_live2d_zip_btn'),
                onPressed: _busy ? null : () => _importArchive('live2d'),
                icon: const Icon(Icons.face_retouching_natural, size: 18),
                label: Text(_lang.text('Live2D ZIP', 'Live2D ZIP', 'Live2D ZIP')),
              ),
              FilledButton.tonalIcon(
                key: const Key('import_model_package_btn'),
                onPressed: _busy ? null : () => _importArchive('package'),
                icon: const Icon(Icons.inventory_2_outlined, size: 18),
                label: Text(
                  _lang.text('模型 + 資料包', 'Model + Data', 'モデル+データ'),
                ),
              ),
              OutlinedButton.icon(
                key: const Key('import_scene_zip_btn'),
                onPressed: _busy ? null : () => _importArchive('scene'),
                icon: const Icon(Icons.landscape_outlined, size: 18),
                label: Text(_lang.text('場景 ZIP', 'Scene ZIP', 'シーン ZIP')),
              ),
            ],
          ),
        ),
        if (hasSpine) ...[
          const SizedBox(height: 12),
          _ImportTile(
            key: const Key('import_spine_texture_btn'),
            icon: Icons.palette_outlined,
            title: _lang.text(
              '替換 Spine 貼圖 (.png)',
              'Replace Spine Texture (.png)',
              'Spine テクスチャを置換 (.png)',
            ),
            subtitle: _lang.text(
              '以相同尺寸的 PNG 覆蓋已匯入 Spine 模型的紋理',
              'Override an imported Spine model texture with a matching PNG',
              '同サイズの PNG で導入済み Spine モデルのテクスチャを上書き',
            ),
            enabled: !_busy,
            onTap: _replaceSpineTexture,
          ),
        ],
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      title,
      style: theme.textTheme.labelLarge?.copyWith(
        color: theme.colorScheme.primary,
        fontWeight: FontWeight.w600,
      ),
    );
  }
}

class _ImportTile extends StatelessWidget {
  const _ImportTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AtelierSemanticColors.of(context);

    return Material(
      color: semantics.tonalCard,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primaryContainer.withValues(
                    alpha: 0.75,
                  ),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  size: 20,
                  color: theme.colorScheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
