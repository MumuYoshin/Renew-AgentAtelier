import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/atelier_semantic_colors.dart';
import '../../../src/app_localization.dart';
import '../../../src/image_generation_store.dart';

enum _GalleryFilter { all, completed, active, failed }

/// M3E x GNOME HIG AI image generation gallery panel replacing legacy
/// `ImageGenerationManagerPage`.
///
/// Supports:
/// - Prompt input to generate a new image directly from the panel
/// - Status filtering (all / completed / active / failed)
/// - Fullscreen `InteractiveViewer` inspection
/// - Retry (including confirmation for unknown outcomes), export, and delete
class ImageGalleryPanel extends StatefulWidget {
  const ImageGalleryPanel({
    super.key,
    required this.store,
    required this.language,
    this.onGeneratePrompt,
    this.onRetry,
    this.onDelete,
  });

  final ImageGenerationStore store;
  final AppLanguage language;
  final Future<void> Function(String prompt)? onGeneratePrompt;
  final Future<void> Function(ImageGenerationTask task)? onRetry;
  final Future<void> Function(ImageGenerationTask task)? onDelete;

  @override
  State<ImageGalleryPanel> createState() => _ImageGalleryPanelState();
}

class _ImageGalleryPanelState extends State<ImageGalleryPanel> {
  final TextEditingController _promptController = TextEditingController();
  _GalleryFilter _filter = _GalleryFilter.all;
  bool _submitting = false;

  AppLanguage get _lang => widget.language;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _promptController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    await widget.store.load();
    await widget.store.markAllCompletedSeen();
  }

  Future<void> _submitPrompt() async {
    final prompt = _promptController.text.trim();
    if (prompt.isEmpty || _submitting || widget.onGeneratePrompt == null) {
      return;
    }
    setState(() => _submitting = true);
    _promptController.clear();
    try {
      await widget.onGeneratePrompt!(prompt);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _openFullImage(ImageGenerationTask task) async {
    if (!task.hasImage || task.localPath == null) return;
    await widget.store.markSeen(task.id);
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => Dialog.fullscreen(
        backgroundColor: Colors.black,
        child: Stack(
          children: [
            Center(
              child: InteractiveViewer(
                minScale: 0.6,
                maxScale: 4.0,
                child: Image.file(
                  File(task.localPath!),
                  fit: BoxFit.contain,
                ),
              ),
            ),
            Positioned(
              top: MediaQuery.paddingOf(context).top + 12,
              right: 12,
              child: IconButton.filledTonal(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.close_rounded),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _exportImage(ImageGenerationTask task) async {
    if (!task.hasImage) return;
    final bytes = await widget.store.readImage(task.id);
    final ext = task.mimeType?.contains('jpeg') == true
        ? 'jpg'
        : task.mimeType?.contains('webp') == true
        ? 'webp'
        : 'png';
    await FilePicker.saveFile(
      fileName: 'atelier-image-${task.id}.$ext',
      bytes: bytes,
    );
  }

  Future<void> _retryTask(ImageGenerationTask task) async {
    if (widget.onRetry == null) return;
    if (task.outcomeUnknown) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(_lang.text('確認重試生圖', 'Retry Generation', '再生成の確認')),
          content: Text(
            _lang.text(
              '前一次請求狀態不明，重試可能會再次消耗 API 額度，確定要繼續嗎？',
              'The previous request outcome is unknown. Retrying may consume API quota again. Continue?',
              '前回のリクエスト結果が不明です。再試行すると API クレジットが再度消費される可能性があります。続行しますか？',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: Text(_lang.text('取消', 'Cancel', 'キャンセル')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(_lang.text('重試', 'Retry', '再試行')),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    await widget.onRetry!(task);
  }

  Future<void> _deleteTask(ImageGenerationTask task) async {
    if (task.isActive) return;
    if (widget.onDelete != null) {
      await widget.onDelete!(task);
    } else {
      await widget.store.delete(task.id);
    }
  }

  List<ImageGenerationTask> _filteredTasks(List<ImageGenerationTask> tasks) {
    return switch (_filter) {
      _GalleryFilter.all => tasks,
      _GalleryFilter.completed =>
        tasks
            .where((t) => t.status == ImageGenerationTaskStatus.completed)
            .toList(growable: false),
      _GalleryFilter.active =>
        tasks.where((t) => t.isActive).toList(growable: false),
      _GalleryFilter.failed =>
        tasks
            .where(
              (t) =>
                  t.status == ImageGenerationTaskStatus.failed ||
                  t.status == ImageGenerationTaskStatus.cancelled,
            )
            .toList(growable: false),
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AtelierSemanticColors.of(context);

    return AnimatedBuilder(
      animation: widget.store,
      builder: (context, _) {
        final tasks = _filteredTasks(widget.store.tasks);

        return ListView(
          key: const Key('image_gallery_panel'),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
          children: [
            if (widget.onGeneratePrompt != null) ...[
              Container(
                padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
                decoration: BoxDecoration(
                  color: semantics.tonalCard,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('gallery_prompt_input'),
                        controller: _promptController,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => _submitPrompt(),
                        decoration: InputDecoration(
                          hintText: _lang.text(
                            '輸入畫面描述以生成圖片…',
                            'Describe an image to generate…',
                            '生成したい画像のプロンプトを入力…',
                          ),
                          border: InputBorder.none,
                          isDense: true,
                        ),
                      ),
                    ),
                    IconButton.filledTonal(
                      key: const Key('gallery_generate_btn'),
                      onPressed: _submitting ? null : _submitPrompt,
                      icon: _submitting
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.auto_awesome_rounded, size: 18),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final filter in _GalleryFilter.values)
                  ChoiceChip(
                    selected: _filter == filter,
                    onSelected: (_) => setState(() => _filter = filter),
                    label: Text(switch (filter) {
                      _GalleryFilter.all => _lang.text('全部', 'All', 'すべて'),
                      _GalleryFilter.completed =>
                        _lang.text('已完成', 'Done', '完了'),
                      _GalleryFilter.active =>
                        _lang.text('進行中', 'Active', '生成中'),
                      _GalleryFilter.failed =>
                        _lang.text('失敗', 'Failed', '失敗'),
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (tasks.isEmpty)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: semantics.tonalCard,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Text(
                  _lang.text(
                    '目前沒有符合條件的生成圖片。',
                    'No generated images matching this filter yet.',
                    '該当する生成画像はありません。',
                  ),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              for (final task in tasks) ...[
                _GalleryTaskCard(
                  task: task,
                  language: _lang,
                  onView: task.hasImage ? () => _openFullImage(task) : null,
                  onExport: task.hasImage ? () => _exportImage(task) : null,
                  onRetry: !task.isActive && widget.onRetry != null
                      ? () => _retryTask(task)
                      : null,
                  onDelete: !task.isActive ? () => _deleteTask(task) : null,
                ),
                const SizedBox(height: 10),
              ],
          ],
        );
      },
    );
  }
}

class _GalleryTaskCard extends StatelessWidget {
  const _GalleryTaskCard({
    required this.task,
    required this.language,
    this.onView,
    this.onExport,
    this.onRetry,
    this.onDelete,
  });

  final ImageGenerationTask task;
  final AppLanguage language;
  final VoidCallback? onView;
  final VoidCallback? onExport;
  final VoidCallback? onRetry;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AtelierSemanticColors.of(context);

    final statusLabel = switch (task.status) {
      ImageGenerationTaskStatus.queued =>
        language.text('排隊中', 'Queued', '待機中'),
      ImageGenerationTaskStatus.generating =>
        language.text('生成中…', 'Generating…', '生成中…'),
      ImageGenerationTaskStatus.completed =>
        language.text('已完成', 'Completed', '完了'),
      ImageGenerationTaskStatus.failed =>
        language.text('生成失敗', 'Failed', '失敗'),
      ImageGenerationTaskStatus.cancelled =>
        language.text('已取消', 'Cancelled', 'キャンセル'),
    };

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: semantics.tonalCard,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (task.hasImage && task.localPath != null) ...[
            GestureDetector(
              onTap: onView,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: AspectRatio(
                  aspectRatio: 16 / 10,
                  child: Image.file(
                    File(task.localPath!),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => const Center(
                      child: Icon(Icons.broken_image_outlined),
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 10),
          ],
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: task.status == ImageGenerationTaskStatus.failed
                      ? theme.colorScheme.errorContainer
                      : theme.colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  statusLabel,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: task.status == ImageGenerationTaskStatus.failed
                        ? theme.colorScheme.onErrorContainer
                        : theme.colorScheme.onSecondaryContainer,
                  ),
                ),
              ),
              const Spacer(),
              if (onExport != null)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: language.text('匯出圖片', 'Export', '保存'),
                  onPressed: onExport,
                  icon: const Icon(Icons.download_outlined, size: 18),
                ),
              if (onRetry != null)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: language.text('重試', 'Retry', '再試行'),
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                ),
              if (onDelete != null)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: language.text('刪除', 'Delete', '削除'),
                  onPressed: onDelete,
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            task.prompt,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
          ),
          if (task.error != null && task.error!.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              task.error!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
