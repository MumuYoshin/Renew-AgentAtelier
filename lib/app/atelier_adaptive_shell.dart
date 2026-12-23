import 'package:flutter/material.dart';

import '../core/navigation/onion_navigation_controller.dart';
import '../features/chat/models/chat_models.dart';
import '../features/companion/companion.dart';
import '../src/app_localization.dart';
import 'desktop_gnome_shell.dart';
import 'mobile_thumb_shell.dart';
import 'platform_layout.dart';

/// Unified dual-platform adaptive shell that automatically selects between
/// [MobileThumbShell] (Android / handheld) and [DesktopGnomeShell] (Windows /
/// desktop GNOME HIG) while sharing a single [OnionNavigationController].
class AtelierAdaptiveShell extends StatelessWidget {
  const AtelierAdaptiveShell({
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
    this.shellModeOverride,
    this.composerAccessory,
    this.onAttachPressed,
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
  final AtelierShellMode? shellModeOverride;
  final Widget? composerAccessory;
  final VoidCallback? onAttachPressed;

  @override
  Widget build(BuildContext context) {
    final mode = resolveAtelierShellMode(
      context,
      override: shellModeOverride,
    );

    return switch (mode) {
      AtelierShellMode.desktopGnomeHig => DesktopGnomeShell(
        navigation: navigation,
        language: language,
        stageWidget: stageWidget,
        speakerName: speakerName,
        latestDialogue: latestDialogue,
        latestTranslation: latestTranslation,
        messages: messages,
        userLabel: userLabel,
        textController: textController,
        onSend: onSend,
        overlayBuilder: overlayBuilder,
        onOpenSettings: onOpenSettings,
        isBusy: isBusy,
        isStreaming: isStreaming,
        stageAtmosphere: stageAtmosphere,
        focusNode: focusNode,
        composerAccessory: composerAccessory,
        onAttachPressed: onAttachPressed,
      ),
      AtelierShellMode.mobileThumbFirst => MobileThumbShell(
        navigation: navigation,
        language: language,
        stageWidget: stageWidget,
        speakerName: speakerName,
        latestDialogue: latestDialogue,
        latestTranslation: latestTranslation,
        messages: messages,
        userLabel: userLabel,
        textController: textController,
        onSend: onSend,
        overlayBuilder: overlayBuilder,
        onOpenSettings: onOpenSettings,
        leftHanded: leftHanded,
        isBusy: isBusy,
        isStreaming: isStreaming,
        activityProgress: activityProgress,
        stageAtmosphere: stageAtmosphere,
        focusNode: focusNode,
        composerAccessory: composerAccessory,
        onAttachPressed: onAttachPressed,
      ),
    };
  }
}
