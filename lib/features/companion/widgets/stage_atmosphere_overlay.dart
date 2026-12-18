import 'package:flutter/material.dart';

import '../../../core/theme/atelier_semantic_colors.dart';
import '../../../src/app_localization.dart';
import '../models/proactive_companion_models.dart';

/// Non-intrusive time-of-day lighting wash layered subtly over the stage
/// canvas so morning/afternoon/evening/late-night atmosphere transitions
/// naturally without obscuring the character.
class StageAtmosphereOverlay extends StatelessWidget {
  const StageAtmosphereOverlay({
    super.key,
    required this.preset,
    this.enabled = true,
  });

  final StageAtmospherePreset preset;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 650),
        curve: Curves.easeInOutCubic,
        opacity: enabled ? 1.0 : 0.0,
        child: AnimatedContainer(
          key: ValueKey('stage_atmosphere_${preset.period.name}'),
          duration: const Duration(milliseconds: 650),
          curve: Curves.easeInOutCubic,
          decoration: BoxDecoration(gradient: preset.gradient),
        ),
      ),
    );
  }
}

/// Compact low-chroma card displaying a proactive character life moment with
/// optional one-tap "隨手拍" (candid snapshot) image generation and reply action.
class CompanionLifeMomentCard extends StatelessWidget {
  const CompanionLifeMomentCard({
    super.key,
    required this.moment,
    required this.language,
    this.isGeneratingCandid = false,
    this.onTriggerCandidSnapshot,
    this.onChatAboutMoment,
    this.onRefreshMoment,
  });

  final CompanionLifeMoment moment;
  final AppLanguage language;
  final bool isGeneratingCandid;
  final VoidCallback? onTriggerCandidSnapshot;
  final VoidCallback? onChatAboutMoment;
  final VoidCallback? onRefreshMoment;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AtelierSemanticColors.of(context);

    return Container(
      key: const Key('companion_life_moment_card'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: semantics.tonalCard,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(
                moment.period.icon,
                size: 18,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  moment.title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (onRefreshMoment != null)
                IconButton(
                  key: const Key('life_moment_refresh_btn'),
                  visualDensity: VisualDensity.compact,
                  tooltip: language.text('換一則動態', 'Refresh moment', '別のひとコマ'),
                  onPressed: onRefreshMoment,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            moment.caption,
            style: theme.textTheme.bodyMedium?.copyWith(height: 1.45),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (moment.hasCandidPrompt && onTriggerCandidSnapshot != null)
                FilledButton.tonalIcon(
                  key: const Key('life_moment_candid_btn'),
                  onPressed: isGeneratingCandid
                      ? null
                      : onTriggerCandidSnapshot,
                  icon: isGeneratingCandid
                      ? SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: semantics.progressRing,
                          ),
                        )
                      : const Icon(Icons.photo_camera_outlined, size: 16),
                  label: Text(
                    isGeneratingCandid
                        ? language.text('拍攝中…', 'Snapping…', '撮影中…')
                        : language.text('隨手拍一張', 'Candid Snapshot', 'スナップを撮る'),
                  ),
                ),
              if (onChatAboutMoment != null)
                OutlinedButton.icon(
                  key: const Key('life_moment_chat_btn'),
                  onPressed: onChatAboutMoment,
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 16),
                  label: Text(
                    language.text('聊聊這個', 'Chat about this', 'これについて話す'),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
