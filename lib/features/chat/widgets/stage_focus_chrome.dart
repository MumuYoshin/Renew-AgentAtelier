import 'package:flutter/material.dart';

import '../../../core/navigation/onion_navigation_controller.dart';
import '../../../core/theme/atelier_semantic_colors.dart';

/// Ultra-thin top edge scrim protecting system status bar icons without a
/// solid AppBar (`statusBarHeight + 12dp`, fading smoothly from 75% to 0%).
class TopEdgeScrim extends StatelessWidget {
  const TopEdgeScrim({super.key, this.extraHeight = 12});

  final double extraHeight;

  @override
  Widget build(BuildContext context) {
    final semantics = AtelierSemanticColors.of(context);
    final topPadding = MediaQuery.paddingOf(context).top;
    return IgnorePointer(
      child: SizedBox(
        height: topPadding + extraHeight,
        width: double.infinity,
        child: DecoratedBox(
          decoration: BoxDecoration(gradient: semantics.topScrimGradient),
        ),
      ),
    );
  }
}

/// Soft same-hue ambient edge glow indicating an active companion activity
/// (bedtime ASMR or Pomodoro focus) without modal dialogs or harsh banners.
class AmbientEdgeGlow extends StatelessWidget {
  const AmbientEdgeGlow({
    super.key,
    required this.mode,
    this.thickness = 28,
  });

  final StageActivityMode mode;
  final double thickness;

  @override
  Widget build(BuildContext context) {
    final semantics = AtelierSemanticColors.of(context);
    final active = mode != StageActivityMode.none;
    final glowColor = switch (mode) {
      StageActivityMode.asmr => semantics.asmrAura,
      StageActivityMode.pomodoro => semantics.focusAura,
      StageActivityMode.none => Colors.transparent,
    };

    return IgnorePointer(
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeOutCubic,
        opacity: active ? 1.0 : 0.0,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(
              color: glowColor.withValues(alpha: 0.38),
              width: 2.0,
            ),
            boxShadow: [
              BoxShadow(
                color: glowColor.withValues(alpha: 0.28),
                blurRadius: thickness,
                spreadRadius: -4,
              ),
            ],
          ),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

/// Focus-yielding backdrop dimmer: softens the character stage when the user
/// actively opens the full dialogue history, returning attention to reading.
class StageFocusDimmer extends StatelessWidget {
  const StageFocusDimmer({
    super.key,
    required this.dimmed,
    this.onTapToRestore,
  });

  final bool dimmed;
  final VoidCallback? onTapToRestore;

  @override
  Widget build(BuildContext context) {
    final semantics = AtelierSemanticColors.of(context);
    return IgnorePointer(
      ignoring: !dimmed,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: dimmed ? onTapToRestore : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          color: dimmed ? semantics.stageDimOverlay : Colors.transparent,
        ),
      ),
    );
  }
}

/// High-contrast, non-linear bottom scrim displaying the latest companion
/// subtitle in the lower region of the stage without obscuring the face.
class StageDialogueOverlay extends StatelessWidget {
  const StageDialogueOverlay({
    super.key,
    required this.speakerName,
    required this.dialogueText,
    this.translationText,
    this.isStreaming = false,
    this.onTapExpandHistory,
    this.bottomInset = 92,
  });

  final String speakerName;
  final String dialogueText;
  final String? translationText;
  final bool isStreaming;
  final VoidCallback? onTapExpandHistory;
  final double bottomInset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AtelierSemanticColors.of(context);
    if (dialogueText.trim().isEmpty && !isStreaming) {
      return const SizedBox.shrink();
    }

    return Align(
      alignment: Alignment.bottomCenter,
      child: IgnorePointer(
        ignoring: onTapExpandHistory == null,
        child: Container(
          width: double.infinity,
          decoration: BoxDecoration(gradient: semantics.dialogueScrimGradient),
          padding: EdgeInsets.fromLTRB(20, 48, 20, bottomInset),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTapExpandHistory,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withValues(alpha: 0.24),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        speakerName,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: Colors.white.withValues(alpha: 0.94),
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                    if (isStreaming) ...[
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: semantics.progressRing,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  dialogueText,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: Colors.white.withValues(alpha: 0.96),
                    height: 1.48,
                    shadows: const [
                      Shadow(
                        color: Color(0x99000000),
                        blurRadius: 6,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                ),
                if (translationText != null &&
                    translationText!.trim().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    translationText!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: Colors.white.withValues(alpha: 0.78),
                      height: 1.35,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
