import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/platform_layout.dart';
import '../../../../core/theme/atelier_semantic_colors.dart';
import '../../../../src/app_controller.dart';
import '../../../../src/app_localization.dart';
import '../../../../src/character_avatar.dart';
import '../../../../src/character_runtime_profile.dart';
import '../../../../src/chat_segments.dart';
import '../../widgets/atelier_settings_subpage.dart';

enum _HistorySpeaker { user, narrator, character }

class _HistoryEntry {
  const _HistoryEntry({
    required this.speaker,
    required this.text,
    this.translation,
  });

  final _HistorySpeaker speaker;
  final String text;
  final String? translation;
}

class _HistoryGroup {
  const _HistoryGroup({
    required this.slotIndex,
    required this.name,
    required this.savedAt,
    required this.entries,
  });

  final int slotIndex;
  final String name;
  final DateTime savedAt;
  final List<_HistoryEntry> entries;
}

List<_HistoryEntry> _extractVisibleHistory(Iterable<ChatMessage> messages) {
  final result = <_HistoryEntry>[];
  for (final message in messages) {
    if (message.isFailure) continue;
    if (message.isUser) {
      final parts = parseUserComposerParts(message.text);
      if (parts.narration.isNotEmpty) {
        result.add(
          _HistoryEntry(
            speaker: _HistorySpeaker.narrator,
            text: parts.narration,
          ),
        );
      }
      if (parts.speech.isNotEmpty) {
        result.add(
          _HistoryEntry(speaker: _HistorySpeaker.user, text: parts.speech),
        );
      }
      if (parts.bottomNarration.isNotEmpty) {
        result.add(
          _HistoryEntry(
            speaker: _HistorySpeaker.narrator,
            text: parts.bottomNarration,
          ),
        );
      }
      continue;
    }
    int? translatableIndex;
    for (final segment in parseAssistantSegments(message.displayText)) {
      if (segment.speaker == ChatSpeaker.translation) {
        if (translatableIndex != null) {
          final translation = displayTextForAssistantSegment(segment).trim();
          if (translation.isNotEmpty) {
            final prev = result[translatableIndex];
            result[translatableIndex] = _HistoryEntry(
              speaker: prev.speaker,
              text: prev.text,
              translation: [
                if (prev.translation != null) prev.translation!,
                translation,
              ].join('\n'),
            );
          }
        }
        continue;
      }
      translatableIndex = null;
      final speaker = switch (segment.speaker) {
        ChatSpeaker.narrator => _HistorySpeaker.narrator,
        ChatSpeaker.ryza => _HistorySpeaker.character,
        ChatSpeaker.character || ChatSpeaker.translation => null,
      };
      if (speaker == null) continue;
      final text = displayTextForAssistantSegment(segment).trim();
      if (text.isNotEmpty) {
        result.add(_HistoryEntry(speaker: speaker, text: text));
        if (speaker == _HistorySpeaker.character) {
          translatableIndex = result.length - 1;
        }
      }
    }
  }
  return result;
}

List<_HistoryGroup> _loadSavedHistory(AppController controller) {
  final groups = <_HistoryGroup>[];
  for (final slot in controller.localSaveSlots.whereType<LocalSaveSlot>()) {
    final data = controller.exportLocalSlot(slot.index);
    final snapshot = data['snapshot'];
    if (snapshot is! Map) continue;
    final rawMessages = snapshot['messages'];
    final messages = (rawMessages is List ? rawMessages : const <dynamic>[])
        .whereType<Map<String, dynamic>>()
        .map(ChatMessage.fromJson);
    final entries = _extractVisibleHistory(messages);
    if (entries.isEmpty) continue;
    groups.add(
      _HistoryGroup(
        slotIndex: slot.index,
        name: slot.name,
        savedAt: slot.savedAt,
        entries: entries,
      ),
    );
  }
  return groups;
}

/// M3E × GNOME HIG sub-page for browsing and searching saved conversation
/// history across local save slots.
class ConversationHistorySubpage extends StatefulWidget {
  const ConversationHistorySubpage({
    super.key,
    required this.controller,
    this.shellModeOverride,
  });

  final AppController controller;
  final AtelierShellMode? shellModeOverride;

  @override
  State<ConversationHistorySubpage> createState() =>
      _ConversationHistorySubpageState();
}

class _ConversationHistorySubpageState
    extends State<ConversationHistorySubpage> {
  final _searchController = TextEditingController();
  String _query = '';

  AppLanguage get _lang => widget.controller.interfaceLanguage;
  String _t(String zh, String en, String ja) => _lang.text(zh, en, ja);

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _slotName(_HistoryGroup group) => group.name.trim().isEmpty
      ? _t(
          '存檔 ${group.slotIndex + 1}',
          'Save ${group.slotIndex + 1}',
          'セーブ ${group.slotIndex + 1}',
        )
      : group.name.trim();

  String _speakerLabel(_HistorySpeaker speaker) => switch (speaker) {
    _HistorySpeaker.user => _t('你', 'You', 'あなた'),
    _HistorySpeaker.narrator => _t('旁白', 'Narration', 'ナレーション'),
    _HistorySpeaker.character =>
      widget.controller.activeCharacterProfile.names.forLocale(_lang.name),
  };

  String _formatTime(DateTime value) {
    final local = value.toLocal();
    String two(int number) => number.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  Future<void> _copyGroup(_HistoryGroup group) async {
    final buffer = StringBuffer();
    for (final entry in group.entries) {
      buffer.writeln('${_speakerLabel(entry.speaker)}：${entry.text}');
      if (entry.translation != null && entry.translation!.isNotEmpty) {
        buffer.writeln('  (${entry.translation})');
      }
    }
    await Clipboard.setData(ClipboardData(text: buffer.toString().trim()));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(_t('已複製對話內容', 'Copied conversation text', '会話をコピーしました')),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final theme = Theme.of(context);
        final semantics = AtelierSemanticColors.of(context);
        final normalizedQuery = _query.trim().toLowerCase();
        final groups = _loadSavedHistory(widget.controller)
            .map((group) {
              if (normalizedQuery.isEmpty) return group;
              final nameMatches = _slotName(
                group,
              ).toLowerCase().contains(normalizedQuery);
              final entries = nameMatches
                  ? group.entries
                  : group.entries
                        .where(
                          (entry) =>
                              entry.text.toLowerCase().contains(
                                normalizedQuery,
                              ) ||
                              (entry.translation?.toLowerCase().contains(
                                    normalizedQuery,
                                  ) ??
                                  false) ||
                              _speakerLabel(
                                entry.speaker,
                              ).toLowerCase().contains(normalizedQuery),
                        )
                        .toList(growable: false);
              return _HistoryGroup(
                slotIndex: group.slotIndex,
                name: group.name,
                savedAt: group.savedAt,
                entries: entries,
              );
            })
            .where((group) => group.entries.isNotEmpty)
            .toList(growable: false);

        return AtelierSettingsSubpage(
          pageKey: const Key('conversation_history_subpage'),
          title: _t('歷史對話瀏覽與搜尋', 'Conversation History', '会話履歴'),
          subtitle: _t(
            '共 ${groups.length} 組存檔紀錄',
            '${groups.length} saved groups',
            '${groups.length} 件のセーブ履歴',
          ),
          leftHanded: widget.controller.leftHandedThumbMode,
          shellModeOverride: widget.shellModeOverride,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const Key('history_search_field'),
                controller: _searchController,
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _query.isEmpty
                      ? null
                      : IconButton(
                          tooltip: _t('清除搜尋', 'Clear search', '検索を消去'),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _query = '');
                          },
                          icon: const Icon(Icons.close_rounded),
                        ),
                  hintText: _t(
                    '搜尋存檔名稱或對話內容…',
                    'Search save names or dialogue…',
                    'セーブ名または会話を検索…',
                  ),
                  filled: true,
                  fillColor: semantics.tonalCard,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              if (groups.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 48),
                  child: Column(
                    children: [
                      Icon(
                        Icons.history_toggle_off_rounded,
                        size: 44,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        normalizedQuery.isEmpty
                            ? _t(
                                '尚無已儲存的歷史對話',
                                'No saved conversation history',
                                '保存された会話履歴はありません',
                              )
                            : _t(
                                '找不到符合條件的歷史對話',
                                'No matching conversations',
                                '一致する会話はありません',
                              ),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                )
              else
                for (final group in groups) ...[
                  Material(
                    color: semantics.tonalCard,
                    borderRadius: BorderRadius.circular(20),
                    clipBehavior: Clip.antiAlias,
                    child: ExpansionTile(
                      key: PageStorageKey((
                        widget.controller.activeConversationScopeId,
                        group.slotIndex,
                        normalizedQuery,
                      )),
                      initiallyExpanded: normalizedQuery.isNotEmpty,
                      leading: const Icon(Icons.save_outlined),
                      title: Text(
                        _slotName(group),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(
                        '${_formatTime(group.savedAt)} · ${group.entries.length} ${_t('則', 'entries', '件')}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: _t('複製整段對話', 'Copy conversation', '会話をコピー'),
                            onPressed: () => _copyGroup(group),
                            icon: const Icon(Icons.copy_outlined, size: 18),
                          ),
                          const Icon(Icons.expand_more_rounded),
                        ],
                      ),
                      children: [
                        Divider(height: 1, color: semantics.subtleDivider),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (final entry in group.entries)
                                _HistoryBubble(
                                  entry: entry,
                                  language: _lang,
                                  profile:
                                      widget.controller.activeCharacterProfile,
                                ),
                            ],
                          ),
                        ),
                      ],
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

class _HistoryBubble extends StatelessWidget {
  const _HistoryBubble({
    required this.entry,
    required this.language,
    required this.profile,
  });

  final _HistoryEntry entry;
  final AppLanguage language;
  final CharacterRuntimeProfile profile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: switch (entry.speaker) {
        _HistorySpeaker.narrator => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2, right: 8),
              child: Icon(
                Icons.notes_rounded,
                size: 16,
                color: colors.onSurfaceVariant,
              ),
            ),
            Expanded(
              child: SelectableText(
                entry.text,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontStyle: FontStyle.italic,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
        _HistorySpeaker.user => Align(
          alignment: Alignment.centerRight,
          child: Container(
            constraints: const BoxConstraints(maxWidth: 500),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: colors.primaryContainer.withValues(alpha: 0.72),
              borderRadius: BorderRadius.circular(14),
            ),
            child: SelectableText(
              entry.text,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onPrimaryContainer,
                height: 1.4,
              ),
            ),
          ),
        ),
        _HistorySpeaker.character => Align(
          alignment: Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CharacterAvatar(profile: profile, language: language),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        language.text(
                          profile.names.chinese,
                          profile.names.english,
                          profile.names.japanese,
                        ),
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerHighest.withValues(
                            alpha: 0.65,
                          ),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SelectableText(
                              entry.text,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                height: 1.4,
                              ),
                            ),
                            if (entry.translation != null &&
                                entry.translation!.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              SelectableText(
                                entry.translation!,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      },
    );
  }
}
