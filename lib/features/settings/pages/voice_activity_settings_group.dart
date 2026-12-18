import 'package:flutter/material.dart';

import '../../../src/app_controller.dart';
import '../../../src/app_localization.dart';
import '../widgets/preferences_widgets.dart';

/// Voice, ASMR & Activities settings group:
/// - Online TTS toggle & streamlined provider selector (Fish REST / OpenAI)
/// - Continuous ASMR & spatial audio toggle
/// - Expandable ambient soundscape & diagnostics
class VoiceActivitySettingsGroup extends StatelessWidget {
  const VoiceActivitySettingsGroup({
    super.key,
    required this.controller,
    this.onOpenAdvancedVoice,
    this.onOpenRuntimeLogs,
  });

  final AppController controller;
  final VoidCallback? onOpenAdvancedVoice;
  final VoidCallback? onOpenRuntimeLogs;

  @override
  Widget build(BuildContext context) {
    final lang = controller.interfaceLanguage;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PreferencesGroup(
          title: lang.text('語音與 ASMR 陪伴', 'Voice & ASMR', '音声と ASMR'),
          children: [
            PreferencesSwitchRow(
              leading: const Icon(Icons.record_voice_over_outlined),
              title: lang.text('角色語音朗讀', 'Companion Voice (TTS)', '音声読み上げ'),
              subtitle: lang.text(
                '回覆時自動合成語音並驅動嘴型同步',
                'Synthesize speech with automatic lip-sync.',
                '返答を読み上げ、リップシンクを連動させます。',
              ),
              value: controller.voiceEnabled,
              onChanged: controller.setVoiceEnabled,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    lang.text('線上 TTS 引擎', 'Online TTS Engine', 'TTS エンジン'),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SegmentedButton<TtsProvider>(
                    segments: const [
                      ButtonSegment(
                        value: TtsProvider.fishAudio,
                        label: Text('Fish REST'),
                      ),
                      ButtonSegment(
                        value: TtsProvider.generic,
                        label: Text('OpenAI / Generic'),
                      ),
                    ],
                    selected: {controller.ttsProvider},
                    onSelectionChanged: (values) =>
                        controller.setTtsProvider(values.first),
                  ),
                ],
              ),
            ),
            PreferencesSwitchRow(
              leading: const Icon(Icons.headphones_rounded),
              title: lang.text('持續 ASMR 助眠模式', 'Continuous ASMR Mode', '継続 ASMR モード'),
              subtitle: lang.text(
                '啟用低亮柔光氛圍與空間音訊陪伴',
                'Soothing ambient aura with spatial audio.',
                '落ち着いた雰囲気光と立体音響でリラックスできます。',
              ),
              value: controller.continuousAsmr,
              onChanged: controller.setContinuousAsmr,
            ),
            PreferencesExpandableRow(
              leading: const Icon(Icons.graphic_eq_rounded),
              title: lang.text('環境音與進階音訊', 'Soundscape & Advanced', '環境音と詳細設定'),
              subtitle: lang.text(
                'BGM、環境音開關與運行日誌',
                'BGM, ambient audio, and runtime diagnostics.',
                'BGM・環境音・実行ログ',
              ),
              children: [
                PreferencesSwitchRow(
                  title: lang.text('背景音樂 (BGM)', 'Background Music', 'BGM'),
                  value: controller.bgmEnabled,
                  onChanged: controller.setBgmEnabled,
                ),
                PreferencesSwitchRow(
                  title: lang.text('場景環境音', 'Ambient Soundscape', '環境音'),
                  value: controller.ambientEnabled,
                  onChanged: controller.setAmbientEnabled,
                ),
                if (onOpenAdvancedVoice != null)
                  PreferencesRow(
                    leading: const Icon(Icons.spatial_audio_outlined),
                    title: lang.text(
                      '語音節奏、空間音訊與生圖細調',
                      'Voice Rhythm, Spatial & Image Gen Details',
                      '音声・空間音響・画像生成の詳細',
                    ),
                    onTap: onOpenAdvancedVoice,
                  ),
                if (onOpenRuntimeLogs != null)
                  PreferencesRow(
                    leading: const Icon(Icons.bug_report_outlined),
                    title: lang.text('檢視運行日誌', 'View Runtime Logs', '実行ログを表示'),
                    onTap: onOpenRuntimeLogs,
                  ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}
