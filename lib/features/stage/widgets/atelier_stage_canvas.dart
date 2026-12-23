import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:spine_flutter/spine_flutter.dart' hide Color;

import '../../../core/theme/atelier_semantic_colors.dart';
import '../../../src/app_controller.dart';
import '../../../src/app_localization.dart';
import '../../../src/character_appearance.dart';
import '../../../src/character_live2d_view.dart';
import '../../../src/character_spine_view.dart';
import '../../../src/local_scene_store.dart';
import '../../../src/mapped_spine_view.dart';
import '../../../src/protected_character_assets.dart';
import '../../../src/runtime_log.dart';
import '../../../src/scene_backdrop_bounds.dart';
import '../models/stage_models.dart';
import '../services/local_image_sprite_store.dart';
import 'image_sprite_stage_view.dart';

/// Unified interactive character stage canvas for the M3E x GNOME HIG shells.
///
/// Renders:
/// 1. Scene backdrop (imported Spine scene or subtle tonal gradient + time tint)
/// 2. Active character format: Image Sprite, Live2D, Mapped Spine, or Spine
/// 3. Actionable empty-state card when no character model is imported yet
class AtelierStageCanvas extends StatefulWidget {
  const AtelierStageCanvas({
    super.key,
    required this.controller,
    required this.onOpenImport,
    this.paused = false,
    this.onCharacterReady,
    this.onCharacterLoadFailed,
    this.onStageTap,
    this.speechEnergyProvider,
  });

  final AppController controller;
  final VoidCallback onOpenImport;
  final bool paused;
  final VoidCallback? onCharacterReady;
  final VoidCallback? onCharacterLoadFailed;
  final VoidCallback? onStageTap;
  final double Function()? speechEnergyProvider;

  @override
  State<AtelierStageCanvas> createState() => _AtelierStageCanvasState();
}

class _AtelierStageCanvasState extends State<AtelierStageCanvas> {
  String? _loadedAppearanceKey;
  Future<ProtectedCharacterAssetBundle>? _spineBundleFuture;
  SpineWidgetController? _spineController;
  bool _reportedReady = false;
  int _textureVersion = 0;

  // Scene Spine state
  String? _loadedSceneId;
  Future<AssetBundle?>? _sceneBundleFuture;
  SpineWidgetController? _sceneSpineController;

  CharacterAppearance get _appearance => characterAppearanceById(
    widget.controller.selectedCharacterAppearanceId,
    characterId: widget.controller.activeCharacterId,
  );

  @override
  void initState() {
    super.initState();
    LocalSceneStore.instance.addListener(_handleSceneStoreChanged);
    _syncAppearanceResources();
    _syncSceneResources();
  }

  @override
  void didUpdateWidget(AtelierStageCanvas oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncAppearanceResources();
    _syncSceneResources();
    if (oldWidget.paused != widget.paused) {
      if (widget.paused) {
        _spineController?.pause();
        _sceneSpineController?.pause();
      } else {
        _spineController?.resume();
        _sceneSpineController?.resume();
      }
    }
  }

  @override
  void dispose() {
    LocalSceneStore.instance.removeListener(_handleSceneStoreChanged);
    super.dispose();
  }

  void _handleSceneStoreChanged() {
    if (!mounted) return;
    setState(() {
      _loadedSceneId = null;
      _syncSceneResources();
    });
  }

  void _notifyReadyOnce() {
    if (_reportedReady) return;
    _reportedReady = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onCharacterReady?.call();
    });
  }

  void _notifyLoadFailed() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onCharacterLoadFailed?.call();
    });
  }

  void _syncAppearanceResources() {
    final appearance = _appearance;
    final key =
        '${appearance.characterId}:${appearance.id}:${widget.controller.dataRevision}:$_textureVersion';
    if (_loadedAppearanceKey == key) return;
    _loadedAppearanceKey = key;

    if (appearance.hasImportedSpine) {
      _spineBundleFuture = ProtectedCharacterAssets.bundleFor(
        appearance.assetName,
        characterId: appearance.characterId,
      );
      if (appearance.rigProfile != 'generic_spine' && appearance.animated) {
        _spineController = SpineWidgetController(
          onInitialized: (controller) {
            final state = controller.animationState;
            final animations = controller.skeletonData.getAnimations();
            if (animations.isNotEmpty) {
              state.setAnimation(0, animations.first, true);
            }
            if (widget.paused) {
              controller.pause();
            } else {
              controller.resume();
            }
            _notifyReadyOnce();
          },
        );
      } else {
        _spineController = null;
      }
    } else {
      _spineBundleFuture = null;
      _spineController = null;
    }
  }

  void _syncSceneResources() {
    final sceneIds = LocalSceneStore.instance.availableSceneIds;
    if (sceneIds.isEmpty) {
      _loadedSceneId = null;
      _sceneBundleFuture = null;
      _sceneSpineController = null;
      return;
    }
    final desired = sceneIds.contains(widget.controller.selectedStageId)
        ? widget.controller.selectedStageId
        : sceneIds.first;
    final revisionKey = '$desired:${LocalSceneStore.instance.revision}';
    if (_loadedSceneId == revisionKey) return;
    _loadedSceneId = revisionKey;
    _sceneBundleFuture = LocalSceneStore.instance.bundleForScene(desired);
    _sceneSpineController = SpineWidgetController(
      onInitialized: (controller) {
        final animations = controller.skeletonData.getAnimations();
        if (animations.isNotEmpty) {
          controller.animationState.setAnimation(0, animations.first, true);
        }
        if (widget.paused) {
          controller.pause();
        } else {
          controller.resume();
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        widget.controller,
        widget.controller.stageController,
      ]),
      builder: (context, _) {
        _syncAppearanceResources();
        _syncSceneResources();
        return Stack(
          fit: StackFit.expand,
          children: [
            _buildBackdrop(context),
            GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: () {
                widget.controller.recordCharacterTouch();
                widget.onStageTap?.call();
              },
              child: _buildCharacterLayer(context),
            ),
          ],
        );
      },
    );
  }

  Widget _buildBackdrop(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final timeTint = switch (widget.controller.sceneTime) {
      SceneTime.morning => const Color(0x18FFE0B2),
      SceneTime.afternoon => const Color(0x10FFF8E1),
      SceneTime.evening => const Color(0x28FF8A65),
      SceneTime.night => const Color(0x381A237E),
    };

    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: isDark
                  ? [
                      theme.colorScheme.surface,
                      Color.lerp(
                        theme.colorScheme.surface,
                        theme.colorScheme.primaryContainer,
                        0.16,
                      )!,
                      theme.colorScheme.surfaceContainerLowest,
                    ]
                  : [
                      theme.colorScheme.surfaceContainerLow,
                      Color.lerp(
                        theme.colorScheme.surface,
                        theme.colorScheme.primaryContainer,
                        0.22,
                      )!,
                      theme.colorScheme.surfaceContainerHigh,
                    ],
            ),
          ),
        ),
        if (_sceneBundleFuture != null && _sceneSpineController != null)
          FutureBuilder<AssetBundle?>(
            future: _sceneBundleFuture,
            builder: (context, snapshot) {
              final bundle = snapshot.data;
              if (bundle == null) return const SizedBox.shrink();
              final sceneId = _loadedSceneId?.split(':').first ?? '';
              if (sceneId.isEmpty) return const SizedBox.shrink();
              return Transform.scale(
                scale: 1.18,
                child: CharacterSpineView(
                  atlas: '$sceneId.atlas',
                  skeleton: '$sceneId.skel',
                  bundle: bundle,
                  controller: _sceneSpineController!,
                  fit: BoxFit.cover,
                  alignment: Alignment.center,
                  boundsProvider: const SceneBackdropBounds(),
                ),
              );
            },
          ),
        IgnorePointer(child: ColoredBox(color: timeTint)),
      ],
    );
  }

  Widget _buildCharacterLayer(BuildContext context) {
    final appearance = _appearance;

    if (appearance.isImageSprite) {
      return _buildImageSprite(context, appearance);
    }
    if (appearance.isLive2d) {
      return _buildLive2d(context, appearance);
    }
    if (appearance.hasImportedSpine) {
      return _buildSpine(context, appearance);
    }
    return _buildEmptyPlaceholder(context);
  }

  Widget _buildImageSprite(
    BuildContext context,
    CharacterAppearance appearance,
  ) {
    final pack = LocalImageSpriteStore.instance.byId(
      appearance.id,
      characterId: appearance.characterId,
    );
    if (pack == null) {
      return _buildEmptyPlaceholder(context);
    }

    final stage = widget.controller.stageController;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      stage.bindAppearance(
        format: StageRenderFormat.imageSprite,
        appearanceId: appearance.id,
        spritePack: pack,
        supportedExpressions: pack.availableExpressions,
        ready: true,
      );
      stage.setPaused(widget.paused);
    });

    return ImageSpriteStageView(
      key: ValueKey('stage_sprite_${pack.id}'),
      pack: pack,
      controller: stage,
      onReady: _notifyReadyOnce,
    );
  }

  Widget _buildLive2d(BuildContext context, CharacterAppearance appearance) {
    final dir = appearance.live2dModelDirectory;
    final fileName = appearance.live2dModelFileName;
    if (dir == null || fileName == null) {
      return _buildEmptyPlaceholder(context);
    }
    final stage = widget.controller.stageController;
    return CharacterLive2dView(
      key: ValueKey('stage_live2d_${appearance.id}'),
      modelDirectory: dir,
      modelFileName: fileName,
      expression: stage.expression,
      action: stage.actionTag,
      actionNonce: stage.actionNonce,
      speaking: stage.speaking,
      speechEnergy: stage.speechEnergy,
      speechEnergyProvider: widget.speechEnergyProvider,
      paused: widget.paused,
      onReady: _notifyReadyOnce,
      onLoadFailed: (error) {
        RuntimeLog.instance.warning('Stage', 'Live2D 載入失敗：$error');
        _notifyLoadFailed();
      },
    );
  }

  Widget _buildSpine(BuildContext context, CharacterAppearance appearance) {
    final future = _spineBundleFuture;
    if (future == null) {
      return _buildEmptyPlaceholder(context);
    }
    final stage = widget.controller.stageController;

    return FutureBuilder<ProtectedCharacterAssetBundle>(
      future: future,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          RuntimeLog.instance.warning(
            'Stage',
            'Spine 資源載入失敗：${snapshot.error}',
          );
          _notifyLoadFailed();
          return _buildEmptyPlaceholder(
            context,
            errorMessage: widget.controller.interfaceLanguage.text(
              '模型資源載入失敗，請重新導入或切換模型。',
              'Failed to load model assets. Please re-import or switch models.',
              'モデルリソースの読み込みに失敗しました。再導入または切替してください。',
            ),
          );
        }
        final bundle = snapshot.data;
        if (bundle == null) {
          return const Center(child: CircularProgressIndicator.adaptive());
        }

        if (!appearance.animated) {
          _notifyReadyOnce();
          return _ProtectedPreviewImage(appearance: appearance);
        }

        if (appearance.rigProfile == 'generic_spine') {
          return MappedSpineView(
            key: ValueKey('stage_mapped_spine_${appearance.id}'),
            appearance: appearance,
            bundle: bundle,
            expression: stage.expression,
            action: stage.actionTag,
            actionNonce: stage.actionNonce,
            paused: widget.paused,
            speaking: stage.speaking,
            speechEnergyProvider: widget.speechEnergyProvider,
            onReady: (_) => _notifyReadyOnce(),
            onLoadFailed: _notifyLoadFailed,
          );
        }

        final spineController = _spineController;
        if (spineController == null) {
          return _buildEmptyPlaceholder(context);
        }
        return CharacterSpineView(
          key: ValueKey('stage_spine_${appearance.id}'),
          atlas: appearance.atlasAsset,
          skeleton: appearance.skeletonAsset,
          bundle: bundle,
          controller: spineController,
          onLoadFailed: _notifyLoadFailed,
        );
      },
    );
  }

  Widget _buildEmptyPlaceholder(BuildContext context, {String? errorMessage}) {
    _notifyReadyOnce();
    final theme = Theme.of(context);
    final semantics = AtelierSemanticColors.of(context);
    final lang = widget.controller.interfaceLanguage;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Material(
            key: const ValueKey('character-model-import-placeholder'),
            color: semantics.tonalElevated.withValues(alpha: 0.90),
            borderRadius: BorderRadius.circular(28),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 60,
                    height: 60,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      errorMessage != null
                          ? Icons.error_outline_rounded
                          : Icons.auto_awesome_rounded,
                      size: 28,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    errorMessage != null
                        ? lang.text('無法顯示角色', 'Unable to Display', '表示できません')
                        : lang.text(
                            '尚未導入角色立繪或模型',
                            'No Character Imported Yet',
                            'キャラクターが未導入です',
                          ),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    errorMessage ??
                        lang.text(
                          '支援圖片立繪（PNG / WebP / JPG）、差分資料夾、Live2D 與 Spine 模型包。',
                          'Supports portrait images (PNG / WebP / JPG), expression folders, Live2D, and Spine packages.',
                          '立ち絵画像（PNG / WebP / JPG）、差分フォルダ、Live2D・Spine モデルに対応しています。',
                        ),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    key: const Key('stage_empty_import_btn'),
                    onPressed: widget.onOpenImport,
                    icon: const Icon(Icons.upload_file_rounded),
                    label: Text(
                      lang.text(
                        '導入立繪 / 模型',
                        'Import Sprite / Model',
                        '立ち絵 / モデルを導入',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ProtectedPreviewImage extends StatelessWidget {
  const _ProtectedPreviewImage({required this.appearance});

  final CharacterAppearance appearance;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Uint8List>(
      future: ProtectedCharacterAssets.previewFor(
        appearance.assetName,
        characterId: appearance.characterId,
      ),
      builder: (context, snapshot) {
        final bytes = snapshot.data;
        if (bytes == null || bytes.isEmpty) {
          return const Center(child: CircularProgressIndicator.adaptive());
        }
        return Image.memory(bytes, fit: BoxFit.contain);
      },
    );
  }
}
