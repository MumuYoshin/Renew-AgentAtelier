import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/atelier_semantic_colors.dart';
import '../../../src/app_controller.dart';
import '../../../src/app_localization.dart';
import '../../../src/character_appearance.dart';
import '../../../src/local_live2d_store.dart';
import '../../../src/local_skin_store.dart';
import '../../../src/model_package_store.dart';
import '../../../src/protected_character_assets.dart';
import '../../../src/runtime_log.dart';
import '../services/local_image_sprite_store.dart';

/// M3E x GNOME HIG character/model library and wardrobe panel.
///
/// Unifies the legacy `ModelWorkspacePage` and `AppearancePickerPage`:
/// - Lists all imported models (Image Sprite, Live2D, Spine) with previews
/// - Switches active character/appearance
/// - Renames active model, exports Model+Data ZIP, deletes models
/// - Toggles or deletes custom Spine textures
/// - Provides one-tap shortcut to [onOpenImport]
class ModelWardrobePanel extends StatefulWidget {
  const ModelWardrobePanel({
    super.key,
    required this.controller,
    required this.onOpenImport,
    this.onModelChanged,
  });

  final AppController controller;
  final VoidCallback onOpenImport;
  final VoidCallback? onModelChanged;

  @override
  State<ModelWardrobePanel> createState() => _ModelWardrobePanelState();
}

class _ModelWardrobePanelState extends State<ModelWardrobePanel> {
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

  Future<void> _selectAppearance(CharacterAppearance appearance) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.controller.setCharacterAppearance(appearance.id);
      _setStatus(
        _lang.text(
          '已切換至「${appearance.label}」',
          'Switched to "${appearance.label}".',
          '「${appearance.label}」に切り替えました',
        ),
      );
      widget.onModelChanged?.call();
    } on Object catch (error, stackTrace) {
      RuntimeLog.instance.error('ModelWardrobe', error, stackTrace);
      _setStatus(
        _lang.text('切換失敗：$error', 'Switch failed: $error', '切替に失敗：$error'),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _renameActiveModel() async {
    final currentName = widget.controller.activeModelDisplayName;
    final textController = TextEditingController(text: currentName);
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_lang.text('重新命名角色', 'Rename Character', 'キャラクター名を変更')),
        content: TextField(
          controller: textController,
          autofocus: true,
          maxLength: 60,
          decoration: InputDecoration(
            hintText: _lang.text('輸入新名稱', 'Enter new name', '新しい名前を入力'),
          ),
          onSubmitted: (value) => Navigator.of(context).pop(value.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(_lang.text('取消', 'Cancel', 'キャンセル')),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(context).pop(textController.text.trim()),
            child: Text(_lang.text('儲存', 'Save', '保存')),
          ),
        ],
      ),
    );
    textController.dispose();
    if (result == null || result.isEmpty) return;

    setState(() => _busy = true);
    try {
      await widget.controller.setModelDisplayName(result);
      _setStatus(
        _lang.text('已更新名稱為「$result」', 'Renamed to "$result".', '「$result」に変更しました'),
      );
      widget.onModelChanged?.call();
    } on Object catch (error) {
      _setStatus('$error', isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportModel(CharacterAppearance appearance) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.controller.flushModelSession();
      final bytes = await ModelPackageStore.instance.packageBytes(
        appearance.id,
      );
      final saved = await FilePicker.saveFile(
        fileName: 'agent-atelier-model-${appearance.id}.zip',
        bytes: bytes,
      );
      if (saved != null) {
        _setStatus(
          _lang.text('已匯出模型與資料包', 'Exported model package.', 'モデルパッケージを書き出しました'),
        );
      }
    } on Object catch (error, stackTrace) {
      RuntimeLog.instance.error('ModelExport', error, stackTrace);
      _setStatus(
        _lang.text('匯出失敗：$error', 'Export failed: $error', '書き出しに失敗：$error'),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteModel(CharacterAppearance appearance) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_lang.text('刪除模型資源', 'Delete Model', 'モデルを削除')),
        content: Text(
          _lang.text(
            '確定要移除「${appearance.label}」及其獨立模型資料包嗎？此動作無法復原。',
            'Delete "${appearance.label}" and its isolated model package? This cannot be undone.',
            '「${appearance.label}」とモデルデータを削除しますか？この操作は元に戻せません。',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(_lang.text('取消', 'Cancel', 'キャンセル')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(_lang.text('刪除', 'Delete', '削除')),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _busy = true);
    try {
      if (appearance.isImageSprite) {
        await widget.controller.removeImageSprite(appearance.id);
      } else if (appearance.isLive2d) {
        await LocalLive2dStore.instance.removeImportedModel(
          appearance.id,
          characterId: appearance.characterId,
        );
        characterAppearances.removeWhere((item) => item.id == appearance.id);
      } else if (appearance.hasImportedSpine) {
        await LocalSkinStore.instance.removeImportedModel(
          appearance.id,
          characterId: appearance.characterId,
        );
        characterAppearances.removeWhere((item) => item.id == appearance.id);
      }
      registerLocalSkinAppearances();

      if (widget.controller.selectedCharacterAppearanceId == appearance.id) {
        final remaining = importedModelAppearances();
        if (remaining.isNotEmpty) {
          await widget.controller.setCharacterAppearance(remaining.first.id);
        } else {
          widget.controller.syncStageAppearance();
        }
      }
      _setStatus(
        _lang.text(
          '已刪除「${appearance.label}」',
          'Deleted "${appearance.label}".',
          '「${appearance.label}」を削除しました',
        ),
      );
      widget.onModelChanged?.call();
    } on Object catch (error, stackTrace) {
      RuntimeLog.instance.error('ModelDelete', error, stackTrace);
      _setStatus(
        _lang.text('刪除失敗：$error', 'Delete failed: $error', '削除に失敗：$error'),
        isError: true,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleSpineTexture(
    CharacterAppearance appearance,
    bool enabled,
  ) async {
    await LocalSkinStore.instance.setTextureEnabled(
      appearance.assetName,
      enabled,
    );
    ProtectedCharacterAssets.clearCache();
    if (mounted) setState(() {});
    widget.onModelChanged?.call();
  }

  Future<void> _deleteSpineTexture(CharacterAppearance appearance) async {
    await LocalSkinStore.instance.deleteTexture(appearance.assetName);
    ProtectedCharacterAssets.clearCache();
    if (mounted) setState(() {});
    widget.onModelChanged?.call();
  }

  String _formatBadge(CharacterAppearance appearance) {
    if (appearance.isImageSprite) return _lang.text('立繪', 'Sprite', '立ち絵');
    if (appearance.isLive2d) return 'Live2D';
    if (appearance.hasImportedSpine) return 'Spine';
    return _lang.text('預設', 'Default', '既定');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AtelierSemanticColors.of(context);

    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final models = importedModelAppearances();
        final activeId = widget.controller.selectedCharacterAppearanceId;

        return ListView(
          key: const Key('model_wardrobe_panel'),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
          children: [
            Row(
              children: [
                Expanded(
                  child: FilledButton.tonalIcon(
                    key: const Key('wardrobe_import_btn'),
                    onPressed: _busy ? null : widget.onOpenImport,
                    icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                    label: Text(
                      _lang.text('導入立繪 / 模型', 'Import Resource', 'リソースを導入'),
                    ),
                  ),
                ),
                if (widget.controller.activeModelId != null) ...[
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    key: const Key('wardrobe_rename_active_btn'),
                    tooltip: _lang.text('重新命名目前角色', 'Rename Active', '名前を変更'),
                    onPressed: _busy ? null : _renameActiveModel,
                    icon: const Icon(Icons.edit_outlined, size: 18),
                  ),
                ],
              ],
            ),
            if (_busy) ...[
              const SizedBox(height: 10),
              const LinearProgressIndicator(),
            ],
            if (_statusMessage != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: _isError
                      ? theme.colorScheme.errorContainer
                      : theme.colorScheme.primaryContainer.withValues(
                          alpha: 0.72,
                        ),
                  borderRadius: BorderRadius.circular(12),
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
            ],
            const SizedBox(height: 14),
            if (models.isEmpty)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: semantics.tonalCard,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.checkroom_outlined,
                      size: 32,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _lang.text(
                        '尚未導入任何角色立繪或模型',
                        'No imported characters or models yet',
                        'まだキャラクターやモデルが導入されていません',
                      ),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              )
            else
              for (final appearance in models) ...[
                _ModelCard(
                  appearance: appearance,
                  selected: appearance.id == activeId,
                  formatBadge: _formatBadge(appearance),
                  language: _lang,
                  busy: _busy,
                  onSelect: () => _selectAppearance(appearance),
                  onExport: () => _exportModel(appearance),
                  onDelete: () => _deleteModel(appearance),
                  onToggleTexture: appearance.hasImportedSpine &&
                          LocalSkinStore.instance.hasTexture(
                            appearance.assetName,
                          )
                      ? (enabled) => _toggleSpineTexture(appearance, enabled)
                      : null,
                  usesTexture: appearance.hasImportedSpine &&
                      LocalSkinStore.instance.usesTexture(appearance.assetName),
                  onDeleteTexture: appearance.hasImportedSpine &&
                          LocalSkinStore.instance.hasTexture(
                            appearance.assetName,
                          )
                      ? () => _deleteSpineTexture(appearance)
                      : null,
                ),
                const SizedBox(height: 10),
              ],
          ],
        );
      },
    );
  }
}

class _ModelCard extends StatelessWidget {
  const _ModelCard({
    required this.appearance,
    required this.selected,
    required this.formatBadge,
    required this.language,
    required this.busy,
    required this.onSelect,
    required this.onExport,
    required this.onDelete,
    this.onToggleTexture,
    this.usesTexture = false,
    this.onDeleteTexture,
  });

  final CharacterAppearance appearance;
  final bool selected;
  final String formatBadge;
  final AppLanguage language;
  final bool busy;
  final VoidCallback onSelect;
  final VoidCallback onExport;
  final VoidCallback onDelete;
  final ValueChanged<bool>? onToggleTexture;
  final bool usesTexture;
  final VoidCallback? onDeleteTexture;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AtelierSemanticColors.of(context);

    return Material(
      color: selected
          ? theme.colorScheme.primaryContainer.withValues(alpha: 0.55)
          : semantics.tonalCard,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: busy || selected ? null : onSelect,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _ModelThumbnail(appearance: appearance),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                appearance.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.secondaryContainer,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                formatBadge,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: theme.colorScheme.onSecondaryContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          selected
                              ? language.text('目前使用中', 'Active', '使用中')
                              : language.text(
                                  '點擊切換此角色',
                                  'Tap to activate',
                                  'タップして切り替え',
                                ),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: selected
                                ? theme.colorScheme.primary
                                : theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    enabled: !busy,
                    onSelected: (action) {
                      if (action == 'export') onExport();
                      if (action == 'delete') onDelete();
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: 'export',
                        child: Text(
                          language.text(
                            '匯出模型資料包 (.zip)',
                            'Export Package (.zip)',
                            'パッケージを書き出し',
                          ),
                        ),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Text(
                          language.text('刪除模型', 'Delete Model', 'モデルを削除'),
                          style: TextStyle(color: theme.colorScheme.error),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              if (onToggleTexture != null) ...[
                const SizedBox(height: 8),
                Divider(height: 1, color: semantics.subtleDivider),
                Row(
                  children: [
                    Expanded(
                      child: SwitchListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          language.text(
                            '使用自訂 Spine 貼圖',
                            'Use custom Spine texture',
                            'カスタムテクスチャを使用',
                          ),
                          style: theme.textTheme.bodySmall,
                        ),
                        value: usesTexture,
                        onChanged: busy ? null : onToggleTexture,
                      ),
                    ),
                    if (onDeleteTexture != null)
                      IconButton(
                        tooltip: language.text(
                          '刪除自訂貼圖',
                          'Delete custom texture',
                          'カスタムテクスチャを削除',
                        ),
                        onPressed: busy ? null : onDeleteTexture,
                        icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ModelThumbnail extends StatelessWidget {
  const _ModelThumbnail({required this.appearance});

  final CharacterAppearance appearance;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget inner;
    if (appearance.isImageSprite) {
      final pack = LocalImageSpriteStore.instance.byId(
        appearance.id,
        characterId: appearance.characterId,
      );
      final file = pack != null ? File(pack.defaultImagePath) : null;
      inner = file != null && file.existsSync()
          ? Image.file(file, fit: BoxFit.cover)
          : const Icon(Icons.image_outlined, size: 22);
    } else if (appearance.isLive2d) {
      inner = const Icon(Icons.face_retouching_natural, size: 22);
    } else if (appearance.hasImportedSpine) {
      inner = FutureBuilder<Uint8List>(
        future: ProtectedCharacterAssets.previewFor(
          appearance.assetName,
          characterId: appearance.characterId,
        ),
        builder: (context, snapshot) {
          final bytes = snapshot.data;
          if (bytes == null || bytes.isEmpty) {
            return const Icon(Icons.animation_rounded, size: 22);
          }
          return Image.memory(bytes, fit: BoxFit.cover);
        },
      );
    } else {
      inner = const Icon(Icons.person_outline_rounded, size: 22);
    }

    return Container(
      width: 48,
      height: 48,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Center(child: inner),
    );
  }
}
