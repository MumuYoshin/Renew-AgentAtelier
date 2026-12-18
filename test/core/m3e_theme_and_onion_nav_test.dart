import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renew_atelier/core/core.dart';
import 'package:renew_atelier/src/app_theme.dart';

void main() {
  group('M3E theme & same-hue semantic colors', () {
    test('derives stageGlow and deepConfirm dynamically from primary', () {
      final theme = buildAtelierM3ETheme(
        accent: AppAccentTheme.jade,
        brightness: Brightness.dark,
      );
      final semantics = theme.extension<AtelierSemanticColors>()!;
      expect(
        semantics.stageGlow,
        Color.lerp(theme.colorScheme.primary, Colors.white, 0.35),
      );
      expect(
        semantics.deepConfirm,
        Color.lerp(theme.colorScheme.primaryContainer, Colors.black, 0.18),
      );
      expect(semantics.isAmoled, isFalse);
    });

    test('supports AMOLED pure-black dark surface', () {
      final theme = atelierTheme(
        AppAccentTheme.ocean,
        Brightness.dark,
        amoledBlack: true,
      );
      final semantics = theme.extension<AtelierSemanticColors>()!;
      expect(semantics.isAmoled, isTrue);
      expect(theme.scaffoldBackgroundColor, const Color(0xFF000000));
      expect(semantics.tonalSurface, const Color(0xFF000000));
    });
  });

  group('OnionNavigationController', () {
    test('peels layers in strict onion priority order', () {
      final nav = OnionNavigationController();
      nav.setStageUiHidden(true);
      nav.setActivityMode(StageActivityMode.asmr);
      nav.setDialogueHistoryOpen(true);
      // Opening an overlay closes history; re-open activity + overlay + submenu
      nav.setDialogueHistoryOpen(false);
      nav.toggleOverlayPanel(StageOverlayPanel.wardrobe);
      nav.setSubmenuOpen(true);
      nav.setSettingsOpen(true);

      // Priority 1: settings closes first
      expect(nav.handleBack(), OnionBackAction.restoredStageOrPoppedPage);
      expect(nav.settingsOpen, isFalse);

      // Re-open submenu and verify submenu -> overlay -> history -> activity -> exit
      nav.setSubmenuOpen(true);
      expect(nav.handleBack(), OnionBackAction.collapsedSubmenu);
      expect(nav.submenuOpen, isFalse);

      nav.toggleOverlayPanel(StageOverlayPanel.scene);
      expect(nav.handleBack(), OnionBackAction.collapsedOverlayPanel);
      expect(nav.hasOverlayPanel, isFalse);

      nav.setDialogueHistoryOpen(true);
      expect(nav.shouldDimStage, isTrue);
      expect(nav.handleBack(), OnionBackAction.collapsedDialogueHistory);
      expect(nav.dialogueHistoryOpen, isFalse);
      expect(nav.shouldDimStage, isFalse);

      expect(nav.handleBack(), OnionBackAction.exitedActivityMode);
      expect(nav.activityMode, StageActivityMode.none);

      expect(nav.canExitApp, isTrue);
      expect(nav.handleBack(), OnionBackAction.allowAppExit);
    });
  });
}
