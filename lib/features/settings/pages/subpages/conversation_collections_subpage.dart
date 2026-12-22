import 'dart:async';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../../app/platform_layout.dart';
import '../../../../core/theme/atelier_semantic_colors.dart';
import '../../../../src/android_companion_runtime.dart';
import '../../../../src/app_audio_player.dart';
import '../../../../src/app_controller.dart';
import '../../../../src/app_localization.dart';
import '../../../../src/collection_text_parts.dart';
import '../../../../src/conversation_collection_store.dart';
import '../../../../src/voice_playback_progress.dart';
import '../../widgets/atelier_settings_subpage.dart';

/// M3E × GNOME HIG sub-page for browsing, playing, renaming, exporting, and
/// deleting saved voice & text conversation collections.
class ConversationCollectionsSubpage extends StatefulWidget {
  const ConversationCollectionsSubpage({
    super.key,
    required this.controller,
    this.shellModeOverride,
  });

  final AppController controller;
  final AtelierShellMode? shellModeOverride;

  @override
  State<ConversationCollectionsSubpage> createState() =>
      _ConversationCollectionsSubpageState();
}

class _ConversationCollectionsSubpageState
    extends State<ConversationCollectionsSubpage> {
  final _player = AppAudioPlayer();
  final _companionRuntime = AndroidCompanionRuntime.instance;
  late String _scope;
  bool _companionStopped = false;
  List<Map<String, dynamic>> _cards = [];
  String _query = '';
  final Set<String> _expanded = {};
  bool _busy = false;
  String? _playing;
  int _generation = 0;
  Completer<void>? _cancel;

  String _t(String zh, String en, String ja) =>
      widget.controller.interfaceLanguage.text(zh, en, ja);

  void _cancelPlayback() {
    if (_cancel != null && !_cancel!.isCompleted) _cancel!.complete();
  }

  bool _matches(Map<String, dynamic> card) {
    final query = _query.trim().toLowerCase();
    return query.isEmpty ||
        (card['name'] as String).toLowerCase().contains(query) ||
        (card['items'] as List).any(
          (item) => (item['text'] as String).toLowerCase().contains(query),
        );
  }

  String _countsLabel(Map<String, dynamic> card) {
    final counts = collectionCardCounts(card);
    return _t(
      '${counts.dialogue} 則對話 · ${counts.voice} 則語音 · ${counts.narration} 則旁白',
      '${counts.dialogue} dialogue · ${counts.voice} audio · ${counts.narration} narration',
      '台詞 ${counts.dialogue} 件・音声 ${counts.voice} 件・ナレーション ${counts.narration} 件',
    );
  }

  @override
  void initState() {
    super.initState();
    _scope = widget.controller.activeConversationScopeId;
    widget.controller.addListener(_handleScopeChange);
    _companionStopped = _companionRuntime.stopRequested;
    _companionRuntime.addListener(_handleCompanionRuntimeChange);
    _run(_refresh);
  }

  void _handleScopeChange() {
    final scope = widget.controller.activeConversationScopeId;
    if (scope == _scope) return;
    _scope = scope;
    _generation++;
    _cancelPlayback();
    setState(() {
      _playing = null;
      _cards = [];
      _expanded.clear();
    });
    unawaited(_player.stop());
    unawaited(
      _refresh().catchError((Object error) {
        if (mounted && _scope == scope) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${_t('操作失敗', 'Operation failed', '操作失敗')}: $error',
              ),
            ),
          );
        }
      }),
    );
  }

  void _handleCompanionRuntimeChange() {
    final stopped = _companionRuntime.stopRequested;
    final newlyStopped = stopped && !_companionStopped;
    _companionStopped = stopped;
    if (!mounted || !newlyStopped) return;
    _generation++;
    _cancelPlayback();
    setState(() => _playing = null);
    unawaited(_player.stop());
  }

  @override
  void dispose() {
    widget.controller.removeListener(_handleScopeChange);
    _companionRuntime.removeListener(_handleCompanionRuntimeChange);
    _generation++;
    _cancelPlayback();
    _player.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final characterId = widget.controller.activeCharacterId;
    final modelId = widget.controller.activeModelId;
    final store = await ConversationCollectionStore.open(
      characterId: characterId,
      modelId: modelId,
    );
    final cards = await store.cards();
    if (mounted &&
        widget.controller.activeCharacterId == characterId &&
        widget.controller.activeModelId == modelId) {
      setState(() => _cards = cards.reversed.toList());
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${_t('操作失敗', 'Operation failed', '操作失敗')}: $error'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _play(Map<String, dynamic> card, {int? audioIndex}) async {
    final generation = ++_generation;
    _cancelPlayback();
    final cancellation = Completer<void>();
    _cancel = cancellation;
    final stop = audioIndex == null && _playing == card['id'];
    setState(() => _playing = stop ? null : card['id'] as String);
    await _player.stop();
    if (stop) return;
    try {
      final store = await ConversationCollectionStore.open(
        characterId: widget.controller.activeCharacterId,
        modelId: widget.controller.activeModelId,
      );
      final files = card['audio'] as List;
      for (final audio in audioIndex == null ? files : [files[audioIndex]]) {
        if (!mounted || generation != _generation) return;
        final complete = Completer<void>();
        final subscription = _player.onPlayerComplete.listen((_) {
          if (!complete.isCompleted) complete.complete();
        });
        try {
          await _player.setVolume(widget.controller.voiceVolume);
          if (!mounted || generation != _generation) return;
          await _player.play(DeviceFileSource(store.path(audio as String)));
          await Future.any([
            complete.future,
            cancellation.future,
          ]).timeout(const Duration(minutes: 10));
        } finally {
          await subscription.cancel();
        }
      }
    } catch (error) {
      if (mounted && generation == _generation) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$error')));
      }
    } finally {
      if (mounted && generation == _generation) setState(() => _playing = null);
    }
  }

  Future<void> _action(Map<String, dynamic> card, String action) async {
    final scope = _scope;
    final store = await ConversationCollectionStore.open(
      characterId: widget.controller.activeCharacterId,
      modelId: widget.controller.activeModelId,
    );
    if (!mounted || _scope != scope) return;
    final id = card['id'] as String;
    if (action == 'export') {
      await FilePicker.saveFile(
        fileName: '$id.zip',
        bytes: await store.export(id),
        mimeType: 'application/zip',
      );
    } else if (action == 'rename') {
      var name = card['name'] as String;
      final result = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(_t('重新命名', 'Rename', '名前変更')),
          content: TextFormField(
            initialValue: name,
            maxLength: 60,
            decoration: const InputDecoration(border: OutlineInputBorder()),
            onChanged: (value) => name = value,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(_t('取消', 'Cancel', 'キャンセル')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, name),
              child: Text(_t('儲存', 'Save', '保存')),
            ),
          ],
        ),
      );
      if (mounted && _scope == scope && result != null) {
        await store.rename(id, result);
      }
    } else if (action == 'delete') {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: Text(_t('刪除收藏？', 'Delete collection?', 'お気に入りを削除しますか？')),
          content: Text(
            _t(
              '將永久刪除此卡片與收藏的語音，無法復原。',
              'Deletes this card and its saved audio permanently.',
              'カードと保存音声を削除します。元に戻せません。',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(_t('取消', 'Cancel', 'キャンセル')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(_t('刪除', 'Delete', '削除')),
            ),
          ],
        ),
      );
      if (mounted && _scope == scope && confirmed == true) {
        if (_playing == id) {
          _generation++;
          _cancelPlayback();
          await _player.stop();
          _playing = null;
        }
        await store.delete(id);
      }
    }
    await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final theme = Theme.of(context);
        final semantics = AtelierSemanticColors.of(context);
        final matched = _cards.where(_matches).toList(growable: false);

        return AtelierSettingsSubpage(
          pageKey: const Key('conversation_collections_subpage'),
          title: _t('語音與文字收藏', 'Voice & Text Collections', '音声・テキストのお気に入り'),
          subtitle: _t(
            '共 ${_cards.length} 筆獨立收藏',
            '${_cards.length} saved collections',
            '${_cards.length} 件のお気に入り',
          ),
          leftHanded: widget.controller.leftHandedThumbMode,
          shellModeOverride: widget.shellModeOverride,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _t(
                  '收藏獨立保存，不受存檔覆蓋或語音快取清理影響。匯出 ZIP 會包含文字與所選音訊。',
                  'Collections are stored independently of save slots and voice cache cleanup. ZIP exports include text and selected audio.',
                  'お気に入りはセーブや音声キャッシュ削除の影響を受けません。ZIP にはテキストと音声が含まれます。',
                ),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('collections_search_field'),
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search_rounded),
                  hintText: _t('搜尋收藏名稱或內容…', 'Search names or text…', '名前・テキストを検索…'),
                  filled: true,
                  fillColor: semantics.tonalCard,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              if (_busy) ...[
                const SizedBox(height: 8),
                const LinearProgressIndicator(),
              ],
              const SizedBox(height: 16),
              if (_cards.isEmpty && !_busy)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 48),
                  child: Column(
                    children: [
                      Icon(
                        Icons.collections_bookmark_outlined,
                        size: 44,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _t(
                          '尚無收藏，可在對話中選取訊息進行收藏。',
                          'No collections yet. Select messages in chat to save one.',
                          'お気に入りはまだありません。チャットでメッセージを選択して保存してください。',
                        ),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                )
              else if (_cards.isNotEmpty && matched.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 40),
                  child: Center(
                    child: Text(
                      _t('沒有找到符合的收藏', 'No matching collections', '一致するお気に入りがありません'),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                )
              else
                for (final card in matched) ...[
                  Material(
                    color: semantics.tonalCard,
                    borderRadius: BorderRadius.circular(20),
                    clipBehavior: Clip.antiAlias,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              IconButton(
                                tooltip: _expanded.contains(card['id'])
                                    ? _t('收合', 'Collapse', '閉じる')
                                    : _t('展開', 'Expand', '開く'),
                                icon: Icon(
                                  _expanded.contains(card['id'])
                                      ? Icons.expand_less_rounded
                                      : Icons.expand_more_rounded,
                                ),
                                onPressed: () => setState(() {
                                  final id = card['id'] as String;
                                  if (!_expanded.remove(id)) _expanded.add(id);
                                }),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      (card['name'] as String).isEmpty
                                          ? _t('對話收藏', 'Conversation', '会話')
                                          : card['name'] as String,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.titleSmall?.copyWith(
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${(card['createdAt'] as String).replaceFirst('T', ' ').split('.').first} · ${_countsLabel(card)}',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodySmall?.copyWith(
                                        color: theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if ((card['audio'] as List).isNotEmpty)
                                IconButton.filledTonal(
                                  onPressed: _busy ? null : () => _play(card),
                                  icon: Icon(
                                    _playing == card['id']
                                        ? Icons.stop_rounded
                                        : Icons.play_arrow_rounded,
                                  ),
                                ),
                              PopupMenuButton<String>(
                                enabled: !_busy,
                                onSelected: (action) =>
                                    _run(() => _action(card, action)),
                                itemBuilder: (_) => [
                                  PopupMenuItem(
                                    value: 'rename',
                                    child: Text(_t('重新命名', 'Rename', '名前変更')),
                                  ),
                                  PopupMenuItem(
                                    value: 'export',
                                    child: Text(_t('匯出 ZIP', 'Export ZIP', 'エクスポート')),
                                  ),
                                  PopupMenuItem(
                                    value: 'delete',
                                    child: Text(_t('刪除', 'Delete', '削除')),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          if ((card['audio'] as List).isNotEmpty) ...[
                            const SizedBox(height: 8),
                            _playing == card['id']
                                ? VoicePlaybackProgress(
                                    key: ValueKey(card['id']),
                                    player: _player,
                                  )
                                : const LinearProgressIndicator(
                                    value: 0,
                                    minHeight: 3,
                                  ),
                          ],
                          if (_expanded.contains(card['id'])) ...[
                            const SizedBox(height: 10),
                            Divider(height: 1, color: semantics.subtleDivider),
                            for (final item in card['items'] as List)
                              Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item['isUser'] == true
                                          ? _t('你', 'You', 'あなた')
                                          : _t('角色回覆', 'Reply', '返答'),
                                      style: theme.textTheme.labelSmall?.copyWith(
                                        color: theme.colorScheme.primary,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    for (final part in collectionTextParts(
                                      item['text'] as String,
                                      item['speech'] as List? ?? [],
                                      (card['audio'] as List).length,
                                    ))
                                      if (part.audioIndex == null)
                                        if (part.text.trim().isNotEmpty)
                                          SelectableText(part.text.trim())
                                        else
                                          const SizedBox.shrink()
                                      else
                                        TextButton.icon(
                                          onPressed: _busy
                                              ? null
                                              : () => _play(
                                                  card,
                                                  audioIndex: part.audioIndex!,
                                                ),
                                          icon: const Icon(
                                            Icons.play_arrow_rounded,
                                            size: 18,
                                          ),
                                          label: Text(
                                            part.text,
                                            textAlign: TextAlign.start,
                                          ),
                                        ),
                                  ],
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
            ],
          ),
        );
      },
    );
  }
}
