import 'package:flutter/material.dart';

import '../../../src/app_controller.dart';
import '../../../src/app_identity.dart';
import '../../../src/app_localization.dart';
import '../../../src/app_theme.dart';
import '../../../src/frame_rate_controller.dart';
import '../widgets/preferences_widgets.dart';

/// Appearance & Ergonomics settings group:
/// - Theme mode (System / Light / Dark / AMOLED Pure Black)
/// - Same-hue semantic accent color swatches
/// - Interface language (zh-TW / English / 日本語)
/// - Android Thumb-First handedness mirror (Right / Left)
/// - Expandable advanced display, interaction, scene clock & update controls
class AppearanceSettingsGroup extends StatelessWidget {
  const AppearanceSettingsGroup({
    super.key,
    required this.controller,
    this.onOpenUpdateCenter,
  });

  final AppController controller;
  final VoidCallback? onOpenUpdateCenter;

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
                '台詞字級、玻璃質感、視線追蹤、幀率與輸入行為',
                'Font scale, glass tint, gaze, frame rate & input.',
                '字幕サイズ・ガラス・視線・フレームレートなど',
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
                  leading: const Icon(Icons.blur_on_rounded),
                  title: lang.text('液態玻璃對話質感', 'Liquid Glass UI', 'リキッドグラス UI'),
                  subtitle: lang.text(
                    '關閉可降低模糊運算與耗電',
                    'Disable to reduce blur overhead and battery use.',
                    'オフにすると描画負荷と消費電力を抑えます。',
                  ),
                  value: controller.liquidGlassChatUi,
                  onChanged: controller.setLiquidGlassChatUi,
                ),
                PreferencesSwitchRow(
                  leading: const Icon(Icons.visibility_outlined),
                  title: lang.text('角色視線追蹤', 'Gaze Tracking', '視線追跡'),
                  subtitle: lang.text(
                    '讓角色眼神跟隨指標或觸控位置移動',
                    'Have the character follow pointer or touch position.',
                    'カーソルやタッチ位置に視線を追従させます。',
                  ),
                  value: controller.gazeTrackingEnabled,
                  onChanged: controller.setGazeTrackingEnabled,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        lang.text('幀率模式', 'Frame Rate Mode', 'フレームレート'),
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final mode in AppFrameRateMode.values)
                            ChoiceChip(
                              label: Text(switch (mode) {
                                AppFrameRateMode.high =>
                                  lang.text('高流暢', 'High', '高'),
                                AppFrameRateMode.adaptive =>
                                  lang.text('自適應', 'Adaptive', '自動'),
                                AppFrameRateMode.low =>
                                  lang.text('省電', 'Battery saver', '省電力'),
                              }),
                              selected: controller.frameRateMode == mode,
                              onSelected: (_) =>
                                  controller.setFrameRateMode(mode),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                PreferencesSwitchRow(
                  leading: const Icon(Icons.mic_none_rounded),
                  title: lang.text(
                    '顯示麥克風按鈕',
                    'Show Microphone Button',
                    'マイクボタンを表示',
                  ),
                  value: controller.showMicrophoneButton,
                  onChanged: controller.setShowMicrophoneButton,
                ),
                PreferencesSwitchRow(
                  leading: const Icon(Icons.edit_outlined),
                  title: lang.text(
                    '回覆時解鎖輸入框',
                    'Unlock Input While Replying',
                    '応答中も入力を許可',
                  ),
                  subtitle: lang.text(
                    '可於角色回覆期間先草擬下一句對話',
                    'Compose the next message while waiting for a reply.',
                    '返答生成中でも次のメッセージを入力できます。',
                  ),
                  value: controller.unlockInputWhileReplying,
                  onChanged: controller.setUnlockInputWhileReplying,
                ),
                PreferencesSwitchRow(
                  leading: const Icon(Icons.pause_circle_outline_rounded),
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
                  onChanged:
                      controller.setPauseCharacterAnimationOnFullscreenPages,
                ),
              ],
            ),
            PreferencesExpandableRow(
              leading: const Icon(Icons.schedule_outlined),
              title: lang.text('場景時鐘與多語輸出', 'Scene Clock & Languages', '時間と出力言語'),
              subtitle: lang.text(
                '劇情時鐘、自動日夜切換與旁白／回覆語言',
                'Story clock, day/night switch, narrator & reply languages.',
                '物語時計・昼夜切替・ナレーション／返答言語',
              ),
              children: [
                PreferencesSwitchRow(
                  leading: const Icon(Icons.hourglass_bottom_rounded),
                  title: lang.text('啟用劇情時鐘', 'Story Clock', '物語時計'),
                  value: controller.storyClockEnabled,
                  onChanged: controller.setStoryClockEnabled,
                ),
                PreferencesSwitchRow(
                  leading: const Icon(Icons.wb_twilight_rounded),
                  title: lang.text(
                    '依時間自動切換日夜場景',
                    'Follow Time of Day',
                    '時刻に合わせて背景を切替',
                  ),
                  value: controller.automaticSceneTime,
                  onChanged: controller.setAutomaticSceneTime,
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        lang.text('旁白語言', 'Narrator Language', 'ナレーション言語'),
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final option in AppLanguage.values)
                            ChoiceChip(
                              label: Text(option.nativeLabel),
                              selected: controller.narratorLanguage == option,
                              onSelected: (_) => controller.configureLanguages(
                                interface: controller.interfaceLanguage,
                                narrator: option,
                                characterReply:
                                    controller.characterReplyLanguage,
                                translation: controller.translationLanguage,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        lang.text(
                          '角色回覆語言',
                          'Character Reply Language',
                          'キャラクター返答言語',
                        ),
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final option in AppLanguage.values)
                            ChoiceChip(
                              label: Text(option.nativeLabel),
                              selected:
                                  controller.characterReplyLanguage == option,
                              onSelected: (_) => controller.configureLanguages(
                                interface: controller.interfaceLanguage,
                                narrator: controller.narratorLanguage,
                                characterReply: option,
                                translation: controller.translationLanguage,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 20),
        PreferencesGroup(
          title: lang.text('關於', 'About', 'アプリ情報'),
          children: [
            PreferencesRow(
              leading: const Icon(Icons.info_outline_rounded),
              title: appDisplayName,
              subtitle: lang.text('版本 2.0.0', 'Version 2.0.0', 'バージョン 2.0.0'),
              onTap: onOpenUpdateCenter,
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
