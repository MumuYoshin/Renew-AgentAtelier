import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/atelier_semantic_colors.dart';
import '../../../src/app_controller.dart';
import '../../../src/app_localization.dart';
import '../../../src/runtime_log.dart';

/// M3E x GNOME HIG local save slots panel replacing legacy `LocalSavePage`.
///
/// Supports creating, saving/overwriting, loading, renaming, exporting JSON,
/// importing JSON, and deleting per-model local save slots.
class LocalSavesPanel extends StatefulWidget {
  const LocalSavesPanel({super.key, required this.controller});

  final AppController controller;

  @override
  State<LocalSavesPanel> createState() => _LocalSavesPanelState();
}

class _LocalSavesPanelState extends State<LocalSavesPanel> {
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

  Future<void> _runAction(Future<void> Function() action) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _statusMessage = null;
      _isError = false;
    });
    try {
      await action();
    } on Object catch (error, stackTrace) {
      RuntimeLog.instance.error('LocalSaves', error, stackTrace);
      _setStatus('$error', isError: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _saveToSlot(int index, LocalSaveSlot? existing) =>
      _runAction(() async {
        await widget.controller.saveToLocalSlot(index, name: existing?.name);
        _setStatus(
          _lang.text(
            '已儲存至存檔槽 ${index + 1}',
            'Saved to slot ${index + 1}.',
            'スロット ${index + 1} に保存しました',
          ),
        );
      });

  Future<void> _createNewSlot(int index) => _runAction(() async {
    await widget.controller.createLocalSlot(index);
    _setStatus(
      _lang.text(
        '已於存檔槽 ${index + 1} 建立全新進度',
        'Created new save in slot ${index + 1}.',
        'スロット ${index + 1} に新規セーブを作成しました',
      ),
    );
  });

  Future<void> _loadSlot(int index) => _runAction(() async {
    await widget.controller.loadFromLocalSlot(index);
    _setStatus(
      _lang.text(
        '已讀取存檔槽 ${index + 1}',
        'Loaded slot ${index + 1}.',
        'スロット ${index + 1} を読み込みました',
      ),
    );
  });

  Future<void> _renameSlot(int index, LocalSaveSlot slot) async {
    final textController = TextEditingController(text: slot.name);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_lang.text('重命名存檔', 'Rename Save Slot', 'セーブ名を変更')),
        content: TextField(
          controller: textController,
          autofocus: true,
          maxLength: 60,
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
    if (name == null) return;
    await _runAction(() async {
      await widget.controller.renameLocalSlot(index, name);
      _setStatus(
        _lang.text('已更新存檔名稱', 'Save slot renamed.', 'セーブ名を更新しました'),
      );
    });
  }

  Future<void> _exportSlot(int index) => _runAction(() async {
    final data = widget.controller.exportLocalSlot(
      index,
      includeConversationHistory: true,
    );
    final encoded = utf8.encode(
      const JsonEncoder.withIndent('  ').convert(data),
    );
    final saved = await FilePicker.saveFile(
      fileName: 'atelier-save-slot-${index + 1}.json',
      bytes: encoded,
    );
    if (saved != null) {
      _setStatus(
        _lang.text(
          '已匯出存檔槽 ${index + 1}',
          'Exported slot ${index + 1}.',
          'スロット ${index + 1} を書き出しました',
        ),
      );
    }
  });

  Future<void> _importSlot(int index) => _runAction(() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['json'],
    );
    if (picked.isEmpty) return;
    final selected = picked.single;
    final bytes = await selected.readAsBytes();
    final raw = bytes.isNotEmpty
        ? utf8.decode(bytes)
        : selected.path != null
        ? await File(selected.path!).readAsString()
        : '';
    if (raw.trim().isEmpty) {
      throw const FormatException('無法讀取存檔 JSON 內容');
    }
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('存檔檔案格式不正確');
    }
    await widget.controller.importLocalSlot(index, decoded);
    _setStatus(
      _lang.text(
        '已匯入至存檔槽 ${index + 1}',
        'Imported into slot ${index + 1}.',
        'スロット ${index + 1} に読み込みました',
      ),
    );
  });

  Future<void> _deleteSlot(int index) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(_lang.text('刪除存檔槽', 'Delete Save Slot', 'セーブを削除')),
        content: Text(
          _lang.text(
            '確定要清空存檔槽 ${index + 1} 嗎？',
            'Delete save data in slot ${index + 1}?',
            'スロット ${index + 1} のデータを削除しますか？',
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
    await _runAction(() async {
      await widget.controller.deleteLocalSlot(index);
      _setStatus(
        _lang.text(
          '已刪除存檔槽 ${index + 1}',
          'Deleted slot ${index + 1}.',
          'スロット ${index + 1} を削除しました',
        ),
      );
    });
  }

  String _formatDate(DateTime date) {
    final local = date.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AtelierSemanticColors.of(context);

    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final slots = widget.controller.localSaveSlots;
        final activeSlot = widget.controller.activeLocalSaveSlot;

        return ListView(
          key: const Key('local_saves_panel'),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
          children: [
            if (_busy) ...[
              const LinearProgressIndicator(),
              const SizedBox(height: 10),
            ],
            if (_statusMessage != null) ...[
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
              const SizedBox(height: 12),
            ],
            for (int i = 0; i < slots.length; i++) ...[
              _SaveSlotCard(
                index: i,
                slot: slots[i],
                isActive: activeSlot == i,
                busy: _busy,
                language: _lang,
                formattedDate: slots[i] != null
                    ? _formatDate(slots[i]!.savedAt)
                    : null,
                onSave: () => _saveToSlot(i, slots[i]),
                onCreateNew: () => _createNewSlot(i),
                onLoad: slots[i] != null ? () => _loadSlot(i) : null,
                onRename: slots[i] != null
                    ? () => _renameSlot(i, slots[i]!)
                    : null,
                onExport: slots[i] != null ? () => _exportSlot(i) : null,
                onImport: () => _importSlot(i),
                onDelete: slots[i] != null ? () => _deleteSlot(i) : null,
                cardColor: activeSlot == i
                    ? theme.colorScheme.primaryContainer.withValues(alpha: 0.48)
                    : semantics.tonalCard,
              ),
              const SizedBox(height: 10),
            ],
          ],
        );
      },
    );
  }
}

class _SaveSlotCard extends StatelessWidget {
  const _SaveSlotCard({
    required this.index,
    required this.slot,
    required this.isActive,
    required this.busy,
    required this.language,
    required this.formattedDate,
    required this.onSave,
    required this.onCreateNew,
    required this.onLoad,
    required this.onRename,
    required this.onExport,
    required this.onImport,
    required this.onDelete,
    required this.cardColor,
  });

  final int index;
  final LocalSaveSlot? slot;
  final bool isActive;
  final bool busy;
  final AppLanguage language;
  final String? formattedDate;
  final VoidCallback onSave;
  final VoidCallback onCreateNew;
  final VoidCallback? onLoad;
  final VoidCallback? onRename;
  final VoidCallback? onExport;
  final VoidCallback onImport;
  final VoidCallback? onDelete;
  final Color cardColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final title = slot == null || slot!.name.trim().isEmpty
        ? language.text(
            '存檔槽 ${index + 1}',
            'Slot ${index + 1}',
            'スロット ${index + 1}',
          )
        : slot!.name.trim();

    return Container(
      key: Key('save_slot_card_$index'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (isActive) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          language.text('目前', 'Active', '現在'),
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onPrimary,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              PopupMenuButton<String>(
                enabled: !busy,
                onSelected: (value) {
                  switch (value) {
                    case 'rename':
                      onRename?.call();
                    case 'new':
                      onCreateNew();
                    case 'export':
                      onExport?.call();
                    case 'import':
                      onImport();
                    case 'delete':
                      onDelete?.call();
                  }
                },
                itemBuilder: (context) => [
                  if (onRename != null)
                    PopupMenuItem(
                      value: 'rename',
                      child: Text(language.text('重命名', 'Rename', '名前変更')),
                    ),
                  PopupMenuItem(
                    value: 'new',
                    child: Text(
                      language.text('建立全新進度', 'Start Fresh Here', '新規作成'),
                    ),
                  ),
                  if (onExport != null)
                    PopupMenuItem(
                      value: 'export',
                      child: Text(
                        language.text('匯出 JSON', 'Export JSON', 'JSON 書き出し'),
                      ),
                    ),
                  PopupMenuItem(
                    value: 'import',
                    child: Text(
                      language.text('匯入 JSON', 'Import JSON', 'JSON 読み込み'),
                    ),
                  ),
                  if (onDelete != null)
                    PopupMenuItem(
                      value: 'delete',
                      child: Text(
                        language.text('刪除存檔', 'Delete', '削除'),
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ),
                ],
              ),
            ],
          ),
          if (slot == null)
            Text(
              language.text('空白存檔槽', 'Empty slot', '空きスロット'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            )
          else ...[
            Text(
              '$formattedDate · ${slot!.messageCount} ${language.text('則訊息', 'messages', '件')}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (slot!.preview.trim().isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                slot!.preview.trim(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall,
              ),
            ],
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              FilledButton.tonalIcon(
                key: Key('save_slot_write_$index'),
                onPressed: busy ? null : onSave,
                icon: const Icon(Icons.save_outlined, size: 16),
                label: Text(
                  slot == null
                      ? language.text('儲存至此', 'Save Here', 'ここに保存')
                      : language.text('覆蓋儲存', 'Overwrite', '上書き保存'),
                ),
              ),
              if (onLoad != null)
                OutlinedButton.icon(
                  key: Key('save_slot_load_$index'),
                  onPressed: busy ? null : onLoad,
                  icon: const Icon(Icons.folder_open_rounded, size: 16),
                  label: Text(language.text('讀取', 'Load', '読み込む')),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
