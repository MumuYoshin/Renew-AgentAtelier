import 'package:flutter/material.dart';

import '../../../src/app_controller.dart';
import '../../../src/app_localization.dart';
import '../../../src/app_theme.dart';
import '../widgets/preferences_widgets.dart';

/// Appearance & Ergonomics settings group:
/// - Theme mode (System / Light / Dark / AMOLED Pure Black)
/// - Same-hue semantic accent color swatches
/// - Interface language (zh-TW / English / 日本語)
/// - Android Thumb-First handedness mirror (Right / Left)
/// - Expandable advanced display options
class AppearanceSettingsGroup extends StatelessWidget {
  const AppearanceSettingsGroup({
    super.key,
    required this.controller,
  });

  final AppController controller;

  @override
  Widget build(BuildContext context) {
    final lang = controller.interfaceLanguage;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PreferencesGroup(
          title: lang.text('外觀與色彩', 'Appearance & Color', '外観とカラー'),
          description: lang.text(
            '低彩度高對比容器讓位給角色，強調色皆同色系動態派生。',
            'Low-chroma tonal surfaces keep focus on the character.',
            '低彩度・高コントラストのサーフェスでキャラクターを引き立てます。',
          ),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    lang.text('深淺與純黑模式', 'Theme Mode', 'テーマモード'),
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final mode in AppThemePreference.values)
                        ChoiceChip(
                          key: Key('settings_theme_${mode.name}'),
                          label: Text(mode.label(lang)),
                          selected: controller.themePreference == mode,
                          onSelected: (_) =>
                              controller.setThemePreference(mode),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    lang.text('語意強調色', 'Semantic Accent', 'アクセントカラー'),
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      for (final accent in AppAccentTheme.values)
                        _AccentSwatchChip(
                          accent: accent,
                          label: accent.label(lang),
                          selected: controller.accentTheme == accent,
                          onTap: () => controller.setAccentTheme(accent),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        PreferencesGroup(
          title: lang.text('語言與操作習慣', 'Language & Ergonomics', '言語と操作性'),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    lang.text('介面語言', 'Interface Language', '表示言語'),
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final option in AppLanguage.values)
                        ChoiceChip(
                          label: Text(option.nativeLabel),
                          selected: controller.interfaceLanguage == option,
                          onSelected: (_) => controller.configureLanguages(
                            interface: option,
                            narrator: controller.narratorLanguage,
                            characterReply: controller.characterReplyLanguage,
                            translation: controller.translationLanguage,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            PreferencesSwitchRow(
              key: const Key('settings_left_handed_switch'),
              leading: const Icon(Icons.pan_tool_alt_outlined),
              title: lang.text(
                '左手單手鏡像模式',
                'Left-Handed Thumb Mirror',
                '左手モード（左右反転）',
              ),
              subtitle: lang.text(
                '行動端主動作中樞移至左下角，發送鍵同步靠攏',
                'Moves the mobile Hub FAB and send key to the left thumb arc.',
                'ハブボタンと送信キーを左手の親指ゾーンへ反転します。',
              ),
              value: controller.leftHandedThumbMode,
              onChanged: controller.setLeftHandedThumbMode,
            ),
            PreferencesExpandableRow(
              key: const Key('settings_appearance_advanced_expander'),
              leading: const Icon(Icons.tune_rounded),
              title: lang.text('進階顯示微調', 'Advanced Display', '詳細表示設定'),
              subtitle: lang.text(
                '台詞字級、背景動畫暫停與玻璃質感',
                'Dialogue scale, background pause, and glass tint.',
                '字幕サイズ、背景アニメーション停止など',
              ),
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            lang.text('台詞字體縮放', 'Dialogue Font Scale', '字幕サイズ'),
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                          const Spacer(),
                          Text(
                            '${(controller.dialogueFontScale * 100).round()}%',
                            style: Theme.of(context).textTheme.labelMedium,
                          ),
                        ],
                      ),
                      Slider(
                        value: controller.dialogueFontScale,
                        min: 0.85,
                        max: 1.35,
                        divisions: 10,
                        onChanged: controller.setDialogueFontScale,
                      ),
                    ],
                  ),
                ),
                PreferencesSwitchRow(
                  title: lang.text(
                    '切換頁面時暫停舞台動畫',
                    'Pause Stage Animation Off-Screen',
                    '別画面でステージ描画を休止',
                  ),
                  subtitle: lang.text(
                    '降低背景耗電與發熱',
                    'Saves battery when browsing settings.',
                    '設定表示中のバッテリー消費を抑えます。',
                  ),
                  value: controller.pauseCharacterAnimationOnFullscreenPages,
                  onChanged: (value) {
                    controller.pauseCharacterAnimationOnFullscreenPages = value;
                    controller.setThemePreference(controller.themePreference);
                  },
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}

class _AccentSwatchChip extends StatelessWidget {
  const _AccentSwatchChip({
    required this.accent,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final AppAccentTheme accent;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      avatar: CircleAvatar(
        radius: 8,
        backgroundColor: accent.color,
        child: selected
            ? const Icon(Icons.check, size: 11, color: Colors.white)
            : null,
      ),
      selectedColor: theme.colorScheme.primaryContainer,
      onSelected: (_) => onTap(),
    );
  }
}
