import 'package:flutter/material.dart';

import '../core/navigation/onion_navigation_controller.dart';
import '../features/chat/chat.dart';
import '../features/companion/companion.dart';
import '../src/app_localization.dart';

/// Android Thumb-First immersive companion stage shell.
///
/// Enforces:
/// - Zero solid AppBar (ultra-thin [TopEdgeScrim] only)
/// - <= 3 persistent hotspots: character stage, full-width input capsule,
///   circular Hub FAB
/// - Single mutually exclusive non-modal [UnifiedOverlaySlot]
/// - Handedness mirroring (`leftHanded`)
/// - Onion-layer back navigation via [PopScope]
class MobileThumbShell extends StatelessWidget {
  const MobileThumbShell({
    super.key,
    required this.navigation,
    required this.language,
    required this.stageWidget,
    required this.speakerName,
    required this.latestDialogue,
    required this.messages,
    required this.userLabel,
    required this.textController,
    required this.onSend,
    required this.overlayBuilder,
    required this.onOpenSettings,
    this.latestTranslation,
    this.leftHanded = false,
    this.isBusy = false,
    this.isStreaming = false,
    this.activityProgress,
    this.stageAtmosphere,
    this.focusNode,
  });

  final OnionNavigationController navigation;
  final AppLanguage language;
  final Widget stageWidget;
  final String speakerName;
  final String latestDialogue;
  final String? latestTranslation;
  final List<ChatMessage> messages;
  final String userLabel;
  final TextEditingController textController;
  final VoidCallback onSend;
  final Widget Function(BuildContext context, StageOverlayPanel panel)
      overlayBuilder;
  final VoidCallback onOpenSettings;
  final bool leftHanded;
  final bool isBusy;
  final bool isStreaming;
  final double? activityProgress;
  final StageAtmospherePreset? stageAtmosphere;
  final FocusNode? focusNode;

  String _overlayTitle(StageOverlayPanel panel) => switch (panel) {
    StageOverlayPanel.wardrobe => language.text('換裝外觀', 'Wardrobe', '着せ替え'),
    StageOverlayPanel.scene => language.text('切換場景', 'Scene', 'シーン'),
    StageOverlayPanel.characterSwitch =>
      language.text('切換角色', 'Characters', 'キャラクター'),
    StageOverlayPanel.activities =>
      language.text('共同活動', 'Activities', 'アクティビティ'),
    StageOverlayPanel.asmr => language.text('ASMR 助眠', 'ASMR', 'ASMR'),
    StageOverlayPanel.imageGallery =>
      language.text('生圖相簿', 'Gallery', 'ギャラリー'),
    StageOverlayPanel.none => '',
  };

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: navigation,
      builder: (context, _) {
        final hideChrome = navigation.stageUiHidden;
        final showHistory = navigation.dialogueHistoryOpen;
        final activePanel = navigation.overlayPanel;
        final hasOverlay = showHistory || activePanel != StageOverlayPanel.none;

        final hubActions = <ThumbHubAction>[
          ThumbHubAction(
            id: 'wardrobe',
            label: language.text('換裝', 'Wardrobe', '着せ替え'),
            icon: Icons.checkroom_rounded,
            active: activePanel == StageOverlayPanel.wardrobe,
            onPressed: () =>
                navigation.toggleOverlayPanel(StageOverlayPanel.wardrobe),
          ),
          ThumbHubAction(
            id: 'scene',
            label: language.text('場景', 'Scene', 'シーン'),
            icon: Icons.landscape_rounded,
            active: activePanel == StageOverlayPanel.scene,
            onPressed: () =>
                navigation.toggleOverlayPanel(StageOverlayPanel.scene),
          ),
          ThumbHubAction(
            id: 'activities',
            label: language.text('活動 / ASMR', 'Activities', 'アクティビティ'),
            icon: Icons.headphones_rounded,
            active: activePanel == StageOverlayPanel.activities ||
                navigation.hasActiveActivity,
            onPressed: () =>
                navigation.toggleOverlayPanel(StageOverlayPanel.activities),
          ),
          ThumbHubAction(
            id: 'history',
            label: language.text('對話紀錄', 'History', '履歴'),
            icon: Icons.forum_rounded,
            active: showHistory,
            onPressed: navigation.toggleDialogueHistory,
          ),
          ThumbHubAction(
            id: 'settings',
            label: language.text('設定', 'Settings', '設定'),
            icon: Icons.tune_rounded,
            onPressed: () {
              navigation.setSubmenuOpen(false);
              onOpenSettings();
            },
          ),
        ];

        return PopScope(
          canPop: navigation.canExitApp,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) {
              navigation.handleBack();
            }
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Hotspot 1: Full-screen edge-to-edge interactive character stage.
              stageWidget,

              // Subtle time-of-day lighting atmosphere wash.
              if (stageAtmosphere != null)
                StageAtmosphereOverlay(preset: stageAtmosphere!),

              // Focus-yielding dimmer when full history takes attention.
              StageFocusDimmer(
                dimmed: navigation.shouldDimStage,
                onTapToRestore: () => navigation.setDialogueHistoryOpen(false),
              ),

              // Non-blocking activity edge aura (ASMR / Pomodoro).
              AmbientEdgeGlow(mode: navigation.activityMode),

              // Zero-AppBar ultra-thin status bar scrim.
              const Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: TopEdgeScrim(),
              ),

              // Dialogue reading overlay (hidden when full history/panel open).
              if (!hideChrome && !hasOverlay)
                Positioned.fill(
                  child: StageDialogueOverlay(
                    speakerName: speakerName,
                    dialogueText: latestDialogue,
                    translationText: latestTranslation,
                    isStreaming: isStreaming,
                    onTapExpandHistory: navigation.toggleDialogueHistory,
                    bottomInset: 96,
                  ),
                ),

              // Bottom stack: Unified non-modal overlay slot + Thumb Hub Bar.
              if (!hideChrome)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (showHistory)
                        UnifiedOverlaySlot(
                          title: language.text('對話紀錄', 'Conversation', '会話履歴'),
                          onClose: () =>
                              navigation.setDialogueHistoryOpen(false),
                          child: InvertedDialogueHistoryPanel(
                            messages: messages,
                            characterName: speakerName,
                            userLabel: userLabel,
                            searchHint: language.text(
                              '篩選對話紀錄…',
                              'Filter history…',
                              '履歴を検索…',
                            ),
                            emptyLabel: language.text(
                              '尚無對話紀錄',
                              'No messages yet',
                              'まだ会話がありません',
                            ),
                          ),
                        )
                      else if (activePanel != StageOverlayPanel.none)
                        UnifiedOverlaySlot(
                          title: _overlayTitle(activePanel),
                          onClose: navigation.closeOverlayPanel,
                          child: overlayBuilder(context, activePanel),
                        ),
                      ThumbHubBar(
                        textController: textController,
                        focusNode: focusNode,
                        onSend: onSend,
                        submenuOpen: navigation.submenuOpen,
                        onToggleSubmenu: navigation.toggleSubmenu,
                        hubActions: hubActions,
                        leftHanded: leftHanded,
                        isBusy: isBusy || isStreaming,
                        activityMode: navigation.activityMode,
                        activityProgress: activityProgress,
                        hintText: language.text(
                          '說點什麼…',
                          'Say something…',
                          '話しかける…',
                        ),
                        sendTooltip: language.text('發送', 'Send', '送信'),
                        hubTooltip: language.text('主動作中樞', 'Action Hub', 'ハブ'),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
