import 'package:flutter/material.dart';

import '../../../core/navigation/onion_navigation_controller.dart';
import '../../../core/theme/atelier_semantic_colors.dart';
import '../../../src/app_localization.dart';
import '../../companion/models/proactive_companion_models.dart';
import '../../companion/widgets/stage_atmosphere_overlay.dart';
import '../../voice_asmr/controllers/bedtime_asmr_controller.dart';
import '../controllers/pomodoro_companion_controller.dart';

enum ActivitiesOverlayTab {
  pomodoro,
  bedtimeAsmr,
  moments,
}

/// Non-blocking companion activities panel designed to live inside the unified
/// overlay slot (mobile) or floating right card (desktop).
///
/// Unifies:
/// 1. Pomodoro focus companion timer
/// 2. Bedtime ASMR countdown with smooth fade-out
/// 3. Character life moments & one-tap candid snapshot ("隨手拍")
class ActivitiesOverlayPanel extends StatefulWidget {
  const ActivitiesOverlayPanel({
    super.key,
    required this.language,
    required this.pomodoro,
    required this.bedtimeAsmr,
    this.navigation,
    this.initialTab = ActivitiesOverlayTab.pomodoro,
    this.continuousAsmrEnabled = false,
    this.onToggleContinuousAsmr,
    this.currentMoment,
    this.isGeneratingCandid = false,
    this.onTriggerCandidSnapshot,
    this.onChatAboutMoment,
    this.onRefreshMoment,
    this.onOpenImageGallery,
  });

  final AppLanguage language;
  final PomodoroCompanionController pomodoro;
  final BedtimeAsmrController bedtimeAsmr;
  final OnionNavigationController? navigation;
  final ActivitiesOverlayTab initialTab;
  final bool continuousAsmrEnabled;
  final ValueChanged<bool>? onToggleContinuousAsmr;
  final CompanionLifeMoment? currentMoment;
  final bool isGeneratingCandid;
  final VoidCallback? onTriggerCandidSnapshot;
  final VoidCallback? onChatAboutMoment;
  final VoidCallback? onRefreshMoment;
  final VoidCallback? onOpenImageGallery;

  @override
  State<ActivitiesOverlayPanel> createState() => _ActivitiesOverlayPanelState();
}

class _ActivitiesOverlayPanelState extends State<ActivitiesOverlayPanel> {
  late ActivitiesOverlayTab _tab;

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab;
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.language;
    return ListenableBuilder(
      listenable: Listenable.merge([widget.pomodoro, widget.bedtimeAsmr]),
      builder: (context, _) {
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
          children: [
            SegmentedButton<ActivitiesOverlayTab>(
              key: const Key('activities_tab_selector'),
              segments: [
                ButtonSegment(
                  value: ActivitiesOverlayTab.pomodoro,
                  icon: const Icon(Icons.timer_outlined, size: 16),
                  label: Text(lang.text('番茄鐘', 'Focus', 'ポモドーロ')),
                ),
                ButtonSegment(
                  value: ActivitiesOverlayTab.bedtimeAsmr,
                  icon: const Icon(Icons.bedtime_outlined, size: 16),
                  label: Text(lang.text('ASMR', 'ASMR', 'ASMR')),
                ),
                ButtonSegment(
                  value: ActivitiesOverlayTab.moments,
                  icon: const Icon(Icons.auto_awesome_outlined, size: 16),
                  label: Text(lang.text('小動態', 'Moments', 'ひとコマ')),
                ),
              ],
              selected: {_tab},
              onSelectionChanged: (values) =>
                  setState(() => _tab = values.first),
            ),
            const SizedBox(height: 16),
            switch (_tab) {
              ActivitiesOverlayTab.pomodoro => _buildPomodoroSection(context),
              ActivitiesOverlayTab.bedtimeAsmr => _buildBedtimeAsmrSection(
                context,
              ),
              ActivitiesOverlayTab.moments => _buildMomentsSection(context),
            },
          ],
        );
      },
    );
  }

  Widget _buildPomodoroSection(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AtelierSemanticColors.of(context);
    final lang = widget.language;
    final p = widget.pomodoro;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
          decoration: BoxDecoration(
            color: semantics.tonalCard,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            children: [
              Text(
                p.phase.label(lang),
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: 132,
                height: 132,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: p.isActive ? p.progress : 0.0,
                        strokeWidth: 6,
                        backgroundColor: theme.colorScheme.surfaceContainerHighest,
                        color: semantics.focusAura,
                      ),
                    ),
                    Text(
                      p.formattedRemaining,
                      key: const Key('pomodoro_countdown_text'),
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                lang.text(
                  '已完成 ${p.completedFocusCycles} 輪專注',
                  '${p.completedFocusCycles} focus cycles completed',
                  '完了セット: ${p.completedFocusCycles}',
                ),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                    key: const Key('pomodoro_primary_btn'),
                    onPressed: () {
                      if (!p.isActive) {
                        p.startFocus();
                        widget.navigation?.setActivityMode(
                          StageActivityMode.pomodoro,
                        );
                      } else {
                        p.togglePause();
                      }
                    },
                    icon: Icon(
                      p.isRunning
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                    ),
                    label: Text(
                      !p.isActive
                          ? lang.text('開始專注', 'Start Focus', '集中開始')
                          : p.isRunning
                          ? lang.text('暫停', 'Pause', '一時停止')
                          : lang.text('繼續', 'Resume', '再開'),
                    ),
                  ),
                  if (p.isActive) ...[
                    FilledButton.tonalIcon(
                      key: const Key('pomodoro_skip_btn'),
                      onPressed: p.skipPhase,
                      icon: const Icon(Icons.skip_next_rounded, size: 18),
                      label: Text(lang.text('下一階段', 'Skip', '次へ')),
                    ),
                    OutlinedButton(
                      key: const Key('pomodoro_stop_btn'),
                      onPressed: () {
                        p.stop();
                        if (widget.navigation?.activityMode ==
                            StageActivityMode.pomodoro) {
                          widget.navigation?.setActivityMode(
                            StageActivityMode.none,
                          );
                        }
                      },
                      child: Text(lang.text('結束', 'Stop', '終了')),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _PresetChip(
              label: '15 / 3',
              selected: p.config.focusDuration.inMinutes == 15,
              onTap: () => p.applyConfig(PomodoroConfig.quick),
            ),
            _PresetChip(
              label: '25 / 5',
              selected: p.config.focusDuration.inMinutes == 25,
              onTap: () => p.applyConfig(PomodoroConfig.classic),
            ),
            _PresetChip(
              label: '50 / 10',
              selected: p.config.focusDuration.inMinutes == 50,
              onTap: () => p.applyConfig(PomodoroConfig.deepWork),
            ),
          ],
        ),
        if (p.lastCheckIn != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: semantics.tonalCard,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              p.lastCheckIn!.localizedMessage(lang),
              style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildBedtimeAsmrSection(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AtelierSemanticColors.of(context);
    final lang = widget.language;
    final asmr = widget.bedtimeAsmr;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
          decoration: BoxDecoration(
            color: semantics.tonalCard,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.bedtime_rounded,
                    size: 18,
                    color: semantics.asmrAura,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    asmr.isFadingOut
                        ? lang.text('柔和淡出中…', 'Fading out gently…', 'フェードアウト中…')
                        : asmr.isRunning
                        ? lang.text('睡前陪伴倒數中', 'Bedtime countdown', 'おやすみタイマー作動中')
                        : lang.text('睡前 ASMR 倒數', 'Bedtime ASMR Timer', 'おやすみ ASMR'),
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                asmr.formattedRemaining,
                key: const Key('asmr_countdown_text'),
                style: theme.textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                lang.text(
                  '結束前 ${asmr.fadeOutDuration.inSeconds} 秒自動平滑淡出音量',
                  'Smooth volume fade-out during the final ${asmr.fadeOutDuration.inSeconds}s',
                  '終了前 ${asmr.fadeOutDuration.inSeconds} 秒で自動フェードアウト',
                ),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  FilledButton.icon(
                    key: const Key('asmr_primary_btn'),
                    onPressed: () {
                      if (!asmr.isActive) {
                        asmr.start();
                        widget.onToggleContinuousAsmr?.call(true);
                        widget.navigation?.setActivityMode(
                          StageActivityMode.asmr,
                        );
                      } else if (asmr.isRunning) {
                        asmr.pause();
                      } else {
                        asmr.resume();
                      }
                    },
                    icon: Icon(
                      asmr.isRunning
                          ? Icons.pause_rounded
                          : Icons.nights_stay_rounded,
                    ),
                    label: Text(
                      !asmr.isActive
                          ? lang.text('開始助眠倒數', 'Start Sleep Timer', 'タイマー開始')
                          : asmr.isRunning
                          ? lang.text('暫停', 'Pause', '一時停止')
                          : lang.text('繼續', 'Resume', '再開'),
                    ),
                  ),
                  if (asmr.isActive) ...[
                    FilledButton.tonal(
                      key: const Key('asmr_extend_btn'),
                      onPressed: () => asmr.extend(const Duration(minutes: 5)),
                      child: const Text('+5m'),
                    ),
                    OutlinedButton(
                      key: const Key('asmr_stop_btn'),
                      onPressed: () {
                        asmr.stop();
                        widget.onToggleContinuousAsmr?.call(false);
                        if (widget.navigation?.activityMode ==
                            StageActivityMode.asmr) {
                          widget.navigation?.setActivityMode(
                            StageActivityMode.none,
                          );
                        }
                      },
                      child: Text(lang.text('停止', 'Stop', '停止')),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final mins in BedtimeAsmrController.presetMinutes)
              _PresetChip(
                label: '${mins}m',
                selected: asmr.totalDuration.inMinutes == mins,
                onTap: () => asmr.selectDuration(Duration(minutes: mins)),
              ),
          ],
        ),
        if (widget.onToggleContinuousAsmr != null) ...[
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            tileColor: semantics.tonalCard,
            title: Text(lang.text('持續 ASMR 空間音訊', 'Continuous ASMR Audio', '継続 ASMR 音声')),
            value: widget.continuousAsmrEnabled,
            onChanged: widget.onToggleContinuousAsmr,
          ),
        ],
      ],
    );
  }

  Widget _buildMomentsSection(BuildContext context) {
    final lang = widget.language;
    final moment = widget.currentMoment;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (moment != null)
          CompanionLifeMomentCard(
            moment: moment,
            language: lang,
            isGeneratingCandid: widget.isGeneratingCandid,
            onTriggerCandidSnapshot: widget.onTriggerCandidSnapshot,
            onChatAboutMoment: widget.onChatAboutMoment,
            onRefreshMoment: widget.onRefreshMoment,
          )
        else
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                lang.text('尚未產生生活小動態', 'No life moment yet', 'まだひとコマがありません'),
              ),
            ),
          ),
        if (widget.onOpenImageGallery != null) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            key: const Key('activities_open_gallery_btn'),
            onPressed: widget.onOpenImageGallery,
            icon: const Icon(Icons.photo_library_outlined, size: 18),
            label: Text(
              lang.text('開啟生圖相簿', 'Open Image Gallery', 'ギャラリーを開く'),
            ),
          ),
        ],
      ],
    );
  }
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
    );
  }
}
