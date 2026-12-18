import 'package:flutter/material.dart';

import '../../../src/app_controller.dart';
import '../../../src/app_localization.dart';
import '../../companion/models/persona_presets.dart';
import '../widgets/preferences_widgets.dart';

/// Companion & Persona settings group:
/// - Active companion summary & quick persona preset switcher
/// - Relaunch 3-step onboarding anytime
/// - Expandable advanced companion tools (personality radar, prompts, memory)
class CompanionSettingsGroup extends StatelessWidget {
  const CompanionSettingsGroup({
    super.key,
    required this.controller,
    this.onRelaunchOnboarding,
    this.onOpenAdvancedCompanion,
  });

  final AppController controller;
  final VoidCallback? onRelaunchOnboarding;
  final VoidCallback? onOpenAdvancedCompanion;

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
            PreferencesExpandableRow(
              leading: const Icon(Icons.psychology_outlined),
              title: lang.text(
                '進階人格與記憶整理',
                'Advanced Personality & Memory',
                '詳細性格と記憶管理',
              ),
              subtitle: lang.text(
                '人格雷達圖、情境規則、提示詞與記憶帳本',
                'Personality radar, situational rules, prompts & ledger.',
                '性格レーダー・プロンプト・記憶整理',
              ),
              children: [
                if (onOpenAdvancedCompanion != null)
                  PreferencesRow(
                    leading: const Icon(Icons.tune_rounded),
                    title: lang.text(
                      '開啟完整人格與記憶管理',
                      'Open Full Personality & Memory Editor',
                      '詳細な性格・記憶エディタを開く',
                    ),
                    onTap: onOpenAdvancedCompanion,
                  ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}
