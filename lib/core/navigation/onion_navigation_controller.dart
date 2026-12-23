import 'package:flutter/foundation.dart';

/// Mutually exclusive non-modal overlay panels hosted in the unified overlay
/// slot above the bottom control hub (mobile) or floating/sidebar card (desktop).
enum StageOverlayPanel {
  none,
  wardrobe,
  scene,
  characterSwitch,
  activities,
  asmr,
  imageGallery,
  saves,
  importResources,
}

/// Active companion activity mode shown via subtle ambient edge glow & hub ring
/// rather than blocking modal dialogs.
enum StageActivityMode {
  none,
  asmr,
  pomodoro,
}

/// Result returned when processing an onion-layer back / `Esc` action.
enum OnionBackAction {
  /// Collapsed the circular Hub FAB fan-out submenu.
  collapsedSubmenu,

  /// Collapsed the active non-modal overlay panel (wardrobe/scene/ASMR/gallery).
  collapsedOverlayPanel,

  /// Collapsed the expanded full dialogue history view.
  collapsedDialogueHistory,

  /// Exited the active companion activity mode (ASMR / Pomodoro).
  exitedActivityMode,

  /// Restored hidden stage UI or left a secondary destination (e.g. settings).
  restoredStageOrPoppedPage,

  /// Nothing left to peel; the system may exit the application.
  allowAppExit,
}

/// Onion-layer back / `Esc` navigation controller.
///
/// Enforces the strict unwinding priority specified by the design constitution:
/// `submenu -> overlayPanel -> dialogueHistory -> activityMode -> secondary/hiddenUi -> exit`
class OnionNavigationController extends ChangeNotifier {
  bool _submenuOpen = false;
  StageOverlayPanel _overlayPanel = StageOverlayPanel.none;
  bool _dialogueHistoryOpen = false;
  StageActivityMode _activityMode = StageActivityMode.none;
  bool _stageUiHidden = false;
  bool _settingsOpen = false;
  bool _desktopSidebarOpen = true;

  bool get submenuOpen => _submenuOpen;
  StageOverlayPanel get overlayPanel => _overlayPanel;
  bool get hasOverlayPanel => _overlayPanel != StageOverlayPanel.none;
  bool get dialogueHistoryOpen => _dialogueHistoryOpen;
  StageActivityMode get activityMode => _activityMode;
  bool get hasActiveActivity => _activityMode != StageActivityMode.none;
  bool get stageUiHidden => _stageUiHidden;
  bool get settingsOpen => _settingsOpen;
  bool get desktopSidebarOpen => _desktopSidebarOpen;

  /// Whether the system back button can exit the app immediately.
  bool get canExitApp =>
      !_submenuOpen &&
      _overlayPanel == StageOverlayPanel.none &&
      !_dialogueHistoryOpen &&
      _activityMode == StageActivityMode.none &&
      !_stageUiHidden &&
      !_settingsOpen;

  /// Whether the stage background should softly dim/defocus to yield visual
  /// attention to text reading.
  bool get shouldDimStage => _dialogueHistoryOpen;

  void toggleSubmenu() {
    _submenuOpen = !_submenuOpen;
    if (_submenuOpen) {
      // Unified overlay slot is mutually exclusive with the fan-out submenu.
      _overlayPanel = StageOverlayPanel.none;
    }
    notifyListeners();
  }

  void setSubmenuOpen(bool open) {
    if (_submenuOpen == open) return;
    _submenuOpen = open;
    if (open) {
      _overlayPanel = StageOverlayPanel.none;
    }
    notifyListeners();
  }

  /// Opens [panel] inside the single non-modal overlay slot (or closes it if
  /// already active). Automatically collapses the fan-out submenu.
  void toggleOverlayPanel(StageOverlayPanel panel) {
    if (panel == StageOverlayPanel.none || _overlayPanel == panel) {
      if (_overlayPanel != StageOverlayPanel.none) {
        _overlayPanel = StageOverlayPanel.none;
        notifyListeners();
      }
      return;
    }
    _overlayPanel = panel;
    _submenuOpen = false;
    _dialogueHistoryOpen = false;
    _stageUiHidden = false;
    notifyListeners();
  }

  void closeOverlayPanel() {
    if (_overlayPanel == StageOverlayPanel.none) return;
    _overlayPanel = StageOverlayPanel.none;
    notifyListeners();
  }

  void toggleDialogueHistory() {
    setDialogueHistoryOpen(!_dialogueHistoryOpen);
  }

  void setDialogueHistoryOpen(bool open) {
    if (_dialogueHistoryOpen == open) return;
    _dialogueHistoryOpen = open;
    if (open) {
      _submenuOpen = false;
      _overlayPanel = StageOverlayPanel.none;
      _stageUiHidden = false;
    }
    notifyListeners();
  }

  void setActivityMode(StageActivityMode mode) {
    if (_activityMode == mode) return;
    _activityMode = mode;
    notifyListeners();
  }

  void setStageUiHidden(bool hidden) {
    if (_stageUiHidden == hidden) return;
    _stageUiHidden = hidden;
    if (hidden) {
      _submenuOpen = false;
      _overlayPanel = StageOverlayPanel.none;
      _dialogueHistoryOpen = false;
    }
    notifyListeners();
  }

  void setSettingsOpen(bool open) {
    if (_settingsOpen == open) return;
    _settingsOpen = open;
    if (open) {
      _submenuOpen = false;
      _overlayPanel = StageOverlayPanel.none;
    }
    notifyListeners();
  }

  void toggleDesktopSidebar() {
    _desktopSidebarOpen = !_desktopSidebarOpen;
    notifyListeners();
  }

  void setDesktopSidebarOpen(bool open) {
    if (_desktopSidebarOpen == open) return;
    _desktopSidebarOpen = open;
    notifyListeners();
  }

  /// Peels exactly one layer according to the strict onion-layer hierarchy.
  OnionBackAction handleBack() {
    if (_settingsOpen) {
      _settingsOpen = false;
      notifyListeners();
      return OnionBackAction.restoredStageOrPoppedPage;
    }
    if (_submenuOpen) {
      _submenuOpen = false;
      notifyListeners();
      return OnionBackAction.collapsedSubmenu;
    }
    if (_overlayPanel != StageOverlayPanel.none) {
      _overlayPanel = StageOverlayPanel.none;
      notifyListeners();
      return OnionBackAction.collapsedOverlayPanel;
    }
    if (_dialogueHistoryOpen) {
      _dialogueHistoryOpen = false;
      notifyListeners();
      return OnionBackAction.collapsedDialogueHistory;
    }
    if (_activityMode != StageActivityMode.none) {
      _activityMode = StageActivityMode.none;
      notifyListeners();
      return OnionBackAction.exitedActivityMode;
    }
    if (_stageUiHidden) {
      _stageUiHidden = false;
      notifyListeners();
      return OnionBackAction.restoredStageOrPoppedPage;
    }
    return OnionBackAction.allowAppExit;
  }
}
