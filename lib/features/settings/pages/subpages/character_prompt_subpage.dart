import 'package:flutter/material.dart';

import '../../../../app/platform_layout.dart';
import '../../../../core/theme/atelier_semantic_colors.dart';
import '../../../../src/app_controller.dart';
import '../../../../src/app_identity.dart';
import '../../../../src/app_localization.dart';
import '../../../../src/settings_slots.dart';
import '../../widgets/atelier_settings_subpage.dart';
import '../../widgets/preferences_widgets.dart';

/// M3E × GNOME HIG sub-page for editing Character Profile (`world: false`) or
/// World Book (`world: true`) system prompts with 3-slot management.
class CharacterPromptSubpage extends StatefulWidget {
  const CharacterPromptSubpage({
    super.key,
    required this.controller,
    this.world = false,
    this.shellModeOverride,
  });

  final AppController controller;
  final bool world;
  final AtelierShellMode? shellModeOverride;

  @override
  State<CharacterPromptSubpage> createState() => _CharacterPromptSubpageState();
}

class _CharacterPromptSubpageState extends State<CharacterPromptSubpage> {
  SettingsSlotKind get _kind =>
      widget.world ? SettingsSlotKind.world : SettingsSlotKind.character;

  String get _defaultText => widget.world
      ? widget.controller.activeCharacterProfile.defaultWorldSetting
      : widget.controller.activeCharacterProfile.defaultPersona;

  late final SettingsSlots _slots = widget.controller.settingsSlots(_kind);
  late final TextEditingController _text = TextEditingController(
    text: widget.world
        ? widget.controller.editableWorldSetting
        : widget.controller.editableCharacterPersona,
  );

  AppLanguage get _lang => widget.controller.interfaceLanguage;

  @override
  void initState() {
    super.initState();
    _text.addListener(_refreshStats);
  }

  void _refreshStats() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _text.removeListener(_refreshStats);
    _text.dispose();
    super.dispose();
  }

  void _stashSlot() {
    _slots.entries[_slots.active] = {
      'text': _text.text.trim() == _defaultText.trim() ? '' : _text.text,
    };
  }

  void _selectSlot(int index) {
    if (index == _slots.active) return;
    _stashSlot();
    setState(() {
      _slots.active = index;
      final value = _slots.entries[index]?['text'] ?? '';
      _text.text = value.isEmpty ? _defaultText : value;
    });
  }

  Future<void> _expandEditor() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final lang = _lang;
    await pushAtelierSettingsSubpage<void>(
      context: context,
      builder: (ctx) => AtelierSettingsSubpage(
        pageKey: const Key('prompt_fullscreen_subpage'),
        title: widget.world
            ? lang.text('世界書（全螢幕編輯）', 'World Book (Fullscreen)', 'ワールドブック（全画面）')
            : lang.text(
                '人物設定（全螢幕編輯）',
                'Character Profile (Fullscreen)',
                'キャラクター設定（全画面）',
              ),
        scrollable: false,
        maxWidth: 960,
        leftHanded: widget.controller.leftHandedThumbMode,
        shellModeOverride: widget.shellModeOverride,
        footerActions: [
          FilledButton.tonalIcon(
            onPressed: () => Navigator.of(ctx).pop(),
            icon: const Icon(Icons.fullscreen_exit_rounded, size: 18),
            label: Text(lang.text('收起全螢幕', 'Exit Fullscreen', '全画面を閉じる')),
          ),
        ],
        body: Padding(
          padding: const EdgeInsets.all(16),
          child: TextField(
            key: const ValueKey('fullscreen-prompt-input'),
            controller: _text,
            expands: true,
            minLines: null,
            maxLines: null,
            textAlignVertical: TextAlignVertical.top,
            decoration: InputDecoration(
              border: const OutlineInputBorder(),
              hintText: widget.world
                  ? lang.text('輸入世界書內容…', 'Enter world book content…', 'ワールドブック内容を入力…')
                  : lang.text('輸入人物設定…', 'Enter character profile…', 'キャラクター設定を入力…'),
            ),
          ),
        ),
      ),
    );
    if (mounted) FocusManager.instance.primaryFocus?.unfocus();
  }

  Future<void> _restore() async {
    final lang = _lang;
    final restore = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          widget.world
              ? lang.text(
                  '還原預設世界書？',
                  'Restore default world book?',
                  'ワールドブックを既定に戻しますか？',
                )
              : lang.text(
                  '還原預設人物設定？',
                  'Restore default character profile?',
                  'キャラクター設定を既定に戻しますか？',
                ),
        ),
        content: Text(
          lang.text(
            '將取代編輯框中的內容，點擊「儲存並使用」後生效。',
            'This replaces the editor content. Save to apply changes.',
            '編集内容を置き換えます。保存すると反映されます。',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: Text(lang.text('取消', 'Cancel', 'キャンセル')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: Text(lang.text('還原預設', 'Restore Defaults', '既定に戻す')),
          ),
        ],
      ),
    );
    if (restore == true && mounted) {
      _text.text = _defaultText;
    }
  }

  void _save() {
    final lang = _lang;
    if (_text.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            lang.text(
              '請填寫設定內容，或點擊「還原預設」。',
              'Enter content or restore defaults.',
              '設定を入力するか、既定に戻してください。',
            ),
          ),
        ),
      );
      return;
    }
    _stashSlot();
    widget.controller.saveSettingsSlots(_kind, _slots);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AtelierSemanticColors.of(context);
    final lang = _lang;
    final isDefault = _text.text.trim() == _defaultText.trim();
    final charCount = _text.text.runes.length;
    final estimatedTokens = (charCount / 2.5).ceil();

    final cardTitle = widget.world
        ? lang.text(
            '$appDisplayName 世界書',
            '$appDisplayName World Book',
            '$appDisplayName ワールドブック',
          )
        : lang.text(
            '${widget.controller.activeCharacterProfile.names.chinese} 人物卡',
            '${widget.controller.activeCharacterProfile.names.english} Character Card',
            '${widget.controller.activeCharacterProfile.names.japanese} キャラクターカード',
          );

    return AtelierSettingsSubpage(
      pageKey: Key(
        widget.world ? 'world_book_subpage' : 'character_prompt_subpage',
      ),
      title: widget.world
          ? lang.text('世界書編輯器', 'World Book Editor', 'ワールドブック編集')
          : lang.text('人物設定提示詞', 'Character Profile Prompt', 'キャラクター設定'),
      subtitle: '$charCount ${lang.text('字', 'chars', '文字')} · ≈ $estimatedTokens tokens',
      leftHanded: widget.controller.leftHandedThumbMode,
      shellModeOverride: widget.shellModeOverride,
      headerActions: [
        IconButton(
          key: const ValueKey('expand-prompt-input'),
          tooltip: lang.text('全螢幕編輯', 'Fullscreen editor', '全画面で編集'),
          onPressed: _expandEditor,
          icon: const Icon(Icons.fullscreen_rounded),
        ),
      ],
      footerActions: [
        OutlinedButton.icon(
          onPressed: _restore,
          icon: const Icon(Icons.restore_rounded, size: 18),
          label: Text(lang.text('還原預設', 'Restore Defaults', '既定に戻す')),
        ),
        FilledButton.icon(
          key: const Key('prompt_save_btn'),
          onPressed: _save,
          icon: const Icon(Icons.save_outlined, size: 18),
          label: Text(lang.text('儲存並使用', 'Save & Use', '保存して使用')),
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PreferencesGroup(
            title: lang.text('設定槽位', 'Prompt Slots', 'スロット切替'),
            description: lang.text(
              '可保存最多 3 組設定並快速切換。',
              'Store up to 3 prompt slots and switch anytime.',
              '最大 3 つの設定を保存して切り替えられます。',
            ),
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<int>(
                    segments: [
                      for (var i = 0; i < SettingsSlots.count; i++)
                        ButtonSegment<int>(
                          value: i,
                          label: Text(
                            lang.text('槽位 ${i + 1}', 'Slot ${i + 1}', '設定 ${i + 1}'),
                            key: ValueKey('settings-slot-$i'),
                          ),
                        ),
                    ],
                    selected: {_slots.active},
                    onSelectionChanged: (selection) =>
                        _selectSlot(selection.first),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Material(
            color: semantics.tonalCard,
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primaryContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      widget.world
                          ? Icons.menu_book_rounded
                          : Icons.person_rounded,
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          cardTitle,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            _MetaBadge(
                              icon: widget.world
                                  ? Icons.public_rounded
                                  : Icons.badge_outlined,
                              label: isDefault
                                  ? lang.text('預設', 'Default', 'デフォルト')
                                  : lang.text('自訂', 'Custom', 'カスタム'),
                            ),
                            _MetaBadge(
                              icon: Icons.vertical_align_top_rounded,
                              label: lang.text(
                                '系統提示詞',
                                'System prompt',
                                'システムプロンプト',
                              ),
                            ),
                            _MetaBadge(
                              icon: Icons.lock_outline_rounded,
                              label: lang.text(
                                '底層規則受保護',
                                'Core rules protected',
                                '基本ルール保護',
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          PreferencesGroup(
            title: widget.world
                ? lang.text('世界書內容', 'World Book Content', 'ワールドブック内容')
                : lang.text('角色描述與扮演資料', 'Character Description', 'キャラクター説明'),
            description: widget.world
                ? lang.text(
                    '於啟用世界書的對話請求中注入，用於描述時代、地點、社會背景與世界規則。',
                    'Injected when world book is enabled. Describe era, locations, society, and rules.',
                    'ワールドブック有効時に注入されます。時代・場所・社会背景・世界ルールを記述します。',
                  )
                : lang.text(
                    '於啟用人物設定的對話請求中注入，用於描述身份、性格、背景與互動方式。',
                    'Injected when character profile is enabled. Describe identity, personality, and style.',
                    'キャラクター設定有効時に注入されます。身元・性格・背景・交流方法を記述します。',
                  ),
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: TextField(
                  key: const Key('prompt_editor_field'),
                  controller: _text,
                  minLines: 12,
                  maxLines: 22,
                  textAlignVertical: TextAlignVertical.top,
                  decoration: InputDecoration(
                    border: const OutlineInputBorder(),
                    hintText: widget.world
                        ? lang.text('輸入世界書內容…', 'Enter world book content…', 'ワールドブック内容を入力…')
                        : lang.text('輸入人物設定…', 'Enter character profile…', 'キャラクター設定を入力…'),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MetaBadge extends StatelessWidget {
  const _MetaBadge({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: theme.colorScheme.onSecondaryContainer),
          const SizedBox(width: 4),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSecondaryContainer,
            ),
          ),
        ],
      ),
    );
  }
}
