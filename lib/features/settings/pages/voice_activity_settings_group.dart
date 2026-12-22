import 'package:flutter/material.dart';

import '../../../src/app_controller.dart';
import '../../../src/app_localization.dart';
import '../../../src/companion_runtime_settings.dart';
import '../../../src/tts_spatial_settings.dart';
import '../widgets/atelier_settings_subpage.dart';
import '../widgets/preferences_widgets.dart';
import 'subpages/runtime_logs_subpage.dart';

/// Voice, ASMR & Activities settings group:
/// - Online TTS toggle & streamlined provider selector (Fish REST / OpenAI)
/// - Continuous ASMR & spatial audio controls
/// - Volume sliders for Voice, BGM, and Ambient soundscape
/// - Expandable advanced speech performance & runtime diagnostics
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
            PreferencesSwitchRow(
              key: const Key('tts-stereo-enabled'),
              leading: const Icon(Icons.spatial_audio_outlined),
              title: lang.text('立體聲空間定位', 'Stereo Spatial Voice', 'ステレオ音声'),
              subtitle: lang.text(
                '建議配戴耳機，普通語音與持續 ASMR 共用',
                'Recommended with headphones; shared with ASMR.',
                'ヘッドホン推奨。通常音声と連続 ASMR で共通。',
              ),
              value: controller.ttsStereoEnabled,
              onChanged: (enabled) =>
                  controller.configureTtsStereo(enabled: enabled),
            ),
            if (controller.ttsStereoEnabled)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: DropdownButtonFormField<TtsStereoPosition>(
                  key: const Key('tts-stereo-position'),
                  initialValue: controller.ttsStereoPosition,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: lang.text(
                      '固定聲音位置',
                      'Fixed Voice Position',
                      '音声の固定位置',
                    ),
                  ),
                  items: [
                    for (final position in TtsStereoPosition.values)
                      DropdownMenuItem(
                        value: position,
                        child: Text(position.label(lang)),
                      ),
                  ],
                  onChanged: (position) {
                    if (position != null) {
                      controller.configureTtsStereo(position: position);
                    }
                  },
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        PreferencesGroup(
          title: lang.text('音量混音與進階音訊', 'Mixer & Advanced Audio', '音量と詳細設定'),
          children: [
            _VolumeSliderRow(
              icon: Icons.volume_up_outlined,
              label: lang.text('語音音量', 'Voice Volume', '音声音量'),
              value: controller.voiceVolume,
              enabled: controller.voiceEnabled,
              onChanged: controller.setVoiceVolume,
            ),
            PreferencesSwitchRow(
              leading: const Icon(Icons.music_note_outlined),
              title: lang.text('背景音樂 (BGM)', 'Background Music', 'BGM'),
              value: controller.bgmEnabled,
              onChanged: controller.setBgmEnabled,
            ),
            _VolumeSliderRow(
              icon: Icons.music_note_rounded,
              label: lang.text('音樂音量', 'Music Volume', 'BGM 音量'),
              value: controller.bgmVolume,
              enabled: controller.bgmEnabled,
              onChanged: controller.setBgmVolume,
            ),
            PreferencesSwitchRow(
              leading: const Icon(Icons.forest_outlined),
              title: lang.text('場景環境音', 'Ambient Soundscape', '環境音'),
              value: controller.ambientEnabled,
              onChanged: controller.setAmbientEnabled,
            ),
            _VolumeSliderRow(
              icon: Icons.surround_sound_outlined,
              label: lang.text('環境音量', 'Ambient Volume', '環境音量'),
              value: controller.ambientVolume,
              enabled: controller.ambientEnabled,
              onChanged: controller.setAmbientVolume,
            ),
            PreferencesExpandableRow(
              leading: const Icon(Icons.graphic_eq_rounded),
              title: lang.text('進階語音演出與診斷', 'Speech Performance & Logs', '詳細演出とログ'),
              subtitle: lang.text(
                '獨立情緒規劃、背景播放、常駐設定與運行日誌',
                'Independent emotion planning, background playback & logs.',
                '独立音声演出・バックグラウンド再生・実行ログ',
              ),
              children: [
                CompanionRuntimeSettings(language: lang),
                PreferencesSwitchRow(
                  leading: const Icon(Icons.auto_awesome_outlined),
                  title: lang.text('獨立語音演出規劃', 'Independent Speech Planning', '独立音声演出'),
                  subtitle: lang.text(
                    '單獨規劃情緒與停頓（每輪多一次請求）',
                    'Plans emotion & pauses separately (+1 request/turn).',
                    '感情と間を個別に計画します。',
                  ),
                  value: controller.independentSpeechPerformance,
                  onChanged: controller.setIndependentSpeechPerformance,
                ),
                PreferencesSwitchRow(
                  leading: const Icon(Icons.play_circle_outline_rounded),
                  title: lang.text('背景語音播放', 'Background Voice Playback', 'バックグラウンド再生'),
                  subtitle: lang.text(
                    '切換至設定等應用內頁面時繼續播放 TTS',
                    'Keep TTS playing when switching in-app pages.',
                    '設定ページ等へ移動しても再生を続けます。',
                  ),
                  value: controller.backgroundVoicePlayback,
                  onChanged: controller.setBackgroundVoicePlayback,
                ),
                PreferencesRow(
                  key: const Key('settings_runtime_logs_row'),
                  leading: const Icon(Icons.bug_report_outlined),
                  title: lang.text('檢視運行日誌', 'View Runtime Logs', '実行ログを表示'),
                  onTap:
                      onOpenRuntimeLogs ??
                      () => pushAtelierSettingsSubpage<void>(
                        context: context,
                        builder: (_) => RuntimeLogsSubpage(
                          language: lang,
                          leftHanded: controller.leftHandedThumbMode,
                        ),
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

class _VolumeSliderRow extends StatelessWidget {
  const _VolumeSliderRow({
    required this.icon,
    required this.label,
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  final IconData icon;
  final String label;
  final double value;
  final bool enabled;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Row(
        children: [
          Icon(
            icon,
            size: 20,
            color: enabled
                ? theme.colorScheme.onSurfaceVariant
                : theme.colorScheme.onSurface.withValues(alpha: 0.35),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(label, style: theme.textTheme.bodyMedium),
                    const Spacer(),
                    Text(
                      '${(value * 100).round()}%',
                      style: theme.textTheme.labelMedium,
                    ),
                  ],
                ),
                Slider(
                  value: value.clamp(0.0, 1.0),
                  onChanged: enabled ? onChanged : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
