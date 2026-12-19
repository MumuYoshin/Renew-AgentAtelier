import 'package:flutter/material.dart';

import '../../../src/app_controller.dart';
import '../../../src/app_localization.dart';
import '../../../src/character_prompt_editor.dart';
import '../../../src/personality/personality_editor_page.dart';
import '../../../src/settings_detail_page.dart';
import '../../companion/models/persona_presets.dart';
import '../widgets/preferences_widgets.dart';

/// Companion & Persona settings group:
/// - Active companion summary & quick persona preset switcher
/// - Relaunch 3-step onboarding anytime
/// - Direct access to Personality Radar, Character Profile, Worldbook, NPC
///   interaction frequency, and User Profile settings (no legacy menu jump).
class CompanionSettingsGroup extends StatelessWidget {
  const CompanionSettingsGroup({
    super.key,
    required this.controller,
    this.onRelaunchOnboarding,
    this.onOpenAdvancedCompanion,
    this.onOpenUserProfile,
  });

  final AppController controller;
  final VoidCallback? onRelaunchOnboarding;
  final VoidCallback? onOpenAdvancedCompanion;
  final VoidCallback? onOpenUserProfile;

  Future<void> _showUserProfileDialog(BuildContext context) async {
    final lang = controller.interfaceLanguage;
    final addressController = TextEditingController(
      text: controller.userAddress,
    );
    final portraitController = TextEditingController(
      text: controller.userPortrait,
    );
    final boundariesController = TextEditingController(
      text: controller.userInteractionBoundaries,
    );
    var role = controller.userRelationshipRole;
    var style = controller.userInteractionStyle;

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(lang.text('使用者檔案', 'User Profile', 'ユーザー設定')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: addressController,
                  decoration: InputDecoration(
                    labelText: lang.text('稱呼', 'Preferred Name', '呼び方'),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<UserRelationshipRole>(
                  initialValue: role,
                  decoration: InputDecoration(
                    labelText: lang.text('關係定位', 'Relationship', '関係'),
                  ),
                  items: [
                    for (final item in UserRelationshipRole.values)
                      DropdownMenuItem(value: item, child: Text(item.label)),
                  ],
                  onChanged: (value) {
                    if (value != null) setDialogState(() => role = value);
                  },
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<UserInteractionStyle>(
                  initialValue: style,
                  decoration: InputDecoration(
                    labelText: lang.text('互動風格', 'Interaction Style', '会話スタイル'),
                  ),
                  items: [
                    for (final item in UserInteractionStyle.values)
                      DropdownMenuItem(value: item, child: Text(item.label)),
                  ],
                  onChanged: (value) {
                    if (value != null) setDialogState(() => style = value);
                  },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: portraitController,
                  maxLines: 3,
                  decoration: InputDecoration(
                    labelText: lang.text('自畫像簡介', 'About You', '自己紹介'),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: boundariesController,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: lang.text('互動界線', 'Boundaries', '会話の配慮事項'),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(lang.text('取消', 'Cancel', 'キャンセル')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(lang.text('儲存', 'Save', '保存')),
            ),
          ],
        ),
      ),
    );
    if (saved == true) {
      controller.configureUserProfile(
        address: addressController.text,
        portrait: portraitController.text,
        relationshipRole: role,
        interactionStyle: style,
        boundaries: boundariesController.text,
      );
    }
    addressController.dispose();
    portraitController.dispose();
    boundariesController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final lang = controller.interfaceLanguage;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PreferencesGroup(
          title: lang.text('角色與性格', 'Companion & Persona', 'キャラクターと性格'),
          children: [
            PreferencesRow(
              leading: const Icon(Icons.person_outline_rounded),
              title: controller.activeModelDisplayName,
              subtitle: lang.text(
                '目前陪伴角色 · 支援圖片立繪、Live2D 與 Spine',
                'Active companion · Image Sprite, Live2D & Spine',
                '現在のキャラクター（立ち絵 / Live2D / Spine）',
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    lang.text('快速性格預設', 'Quick Persona Preset', '性格プリセット'),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final preset in kCompanionPersonaPresets)
                        ChoiceChip(
                          label: Text(preset.title(lang)),
                          selected:
                              controller.quickPersonaPresetId == preset.id,
                          onSelected: (_) => controller.setQuickPersona(
                            presetId: preset.id,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (onRelaunchOnboarding != null)
              PreferencesRow(
                key: const Key('settings_relaunch_onboarding_row'),
                leading: const Icon(Icons.auto_awesome_outlined),
                title: lang.text(
                  '重新開啟三步上手引導',
                  'Run 3-Step Quick Setup Again',
                  '3ステップ初期設定をやり直す',
                ),
                subtitle: lang.text(
                  '快速匯入新立繪、切換 API 與性格預設',
                  'Import a portrait, configure API, and pick a preset.',
                  '立ち絵・API・性格をまとめて再設定します。',
                ),
                onTap: onRelaunchOnboarding,
              ),
            PreferencesRow(
              key: const Key('settings_user_profile_row'),
              leading: const Icon(Icons.badge_outlined),
              title: lang.text('使用者檔案與稱呼', 'User Profile', 'ユーザー設定'),
              subtitle:
                  '${controller.userAddress} · ${controller.userRelationshipRole.label} · ${controller.userInteractionStyle.label}',
              onTap: () => _showUserProfileDialog(context),
            ),
            PreferencesExpandableRow(
              leading: const Icon(Icons.psychology_outlined),
              title: lang.text(
                '進階人格、世界書與角色注入',
                'Personality Radar & Worldbook',
                '詳細性格・ワールドブック',
              ),
              subtitle: lang.text(
                '人格雷達圖、提示詞、世界觀注入與 NPC 互動頻率',
                'Personality radar, prompts, worldbook & NPC frequency.',
                '性格レーダー・プロンプト・NPC 頻度',
              ),
              children: [
                PreferencesRow(
                  key: const Key('settings_personality_editor_row'),
                  leading: const Icon(Icons.radar_rounded),
                  title: lang.text(
                    '人格傾向雷達圖與編輯器',
                    'Personality Radar & Editor',
                    '性格傾向エディタ',
                  ),
                  subtitle: controller.personalityEnabled
                      ? controller.personalityConfiguration.activeProfile.name
                      : lang.text('未啟用進階參數', 'Disabled', '無効'),
                  onTap: () => pushSettingsPage<void>(
                    context: context,
                    controller: controller,
                    builder: (_) => PersonalityEditorPage(
                      controller: controller,
                      initialConfiguration: controller.personalityConfiguration,
                      onSave: controller.savePersonalityConfiguration,
                    ),
                  ),
                ),
                PreferencesSwitchRow(
                  leading: const Icon(Icons.person_outline_rounded),
                  title: lang.text('人物設定注入', 'Character Profile Injection', 'キャラクター設定注入'),
                  value: controller.characterPersonaInjectionEnabled,
                  onChanged: controller.setCharacterPersonaInjectionEnabled,
                ),
                PreferencesRow(
                  leading: const Icon(Icons.edit_note_rounded),
                  title: lang.text('編輯人物設定提示詞', 'Edit Character Profile', 'キャラクター設定を編集'),
                  subtitle: controller.characterPersona.isEmpty
                      ? lang.text('目前使用預設設定', 'Using default', 'デフォルト設定')
                      : lang.text('目前使用自訂設定', 'Using custom', 'カスタム設定'),
                  onTap: () => pushSettingsPage<void>(
                    context: context,
                    controller: controller,
                    builder: (_) => CharacterPromptEditor(controller: controller),
                  ),
                ),
                PreferencesSwitchRow(
                  leading: const Icon(Icons.menu_book_outlined),
                  title: lang.text('世界書注入', 'World Book Injection', 'ワールドブック注入'),
                  value: controller.worldSettingInjectionEnabled,
                  onChanged: controller.setWorldSettingInjectionEnabled,
                ),
                PreferencesRow(
                  leading: const Icon(Icons.edit_document),
                  title: lang.text('編輯世界書', 'Edit World Book', 'ワールドブックを編集'),
                  subtitle: controller.worldSetting.isEmpty
                      ? lang.text('目前使用預設設定', 'Using default', 'デフォルト設定')
                      : lang.text('目前使用自訂設定', 'Using custom', 'カスタム設定'),
                  onTap: () => pushSettingsPage<void>(
                    context: context,
                    controller: controller,
                    builder: (_) => CharacterPromptEditor(
                      controller: controller,
                      world: true,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            lang.text('NPC 互動頻率', 'NPC Frequency', 'NPC 会話頻度'),
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const Spacer(),
                          Text(
                            controller.npcInteractionFrequency.label(lang),
                            style: Theme.of(context).textTheme.labelMedium?.copyWith(
                              color: Theme.of(context).colorScheme.primary,
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        value: controller.npcInteractionFrequency.index.toDouble(),
                        min: 0,
                        max: (NpcInteractionFrequency.values.length - 1).toDouble(),
                        divisions: NpcInteractionFrequency.values.length - 1,
                        onChanged: (value) => controller.setNpcInteractionFrequency(
                          NpcInteractionFrequency.values[value.round()],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}
