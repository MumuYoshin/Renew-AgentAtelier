import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/navigation/onion_navigation_controller.dart';
import '../core/theme/atelier_semantic_colors.dart';
import '../features/chat/chat.dart';
import '../features/companion/companion.dart';
import '../src/app_localization.dart';

class _OnionEscapeIntent extends Intent {
  const _OnionEscapeIntent();
}

class _OpenSettingsIntent extends Intent {
  const _OpenSettingsIntent();
}

class _ToggleSidebarIntent extends Intent {
  const _ToggleSidebarIntent();
}

class _ToggleHistoryIntent extends Intent {
  const _ToggleHistoryIntent();
}

/// Windows / Desktop GNOME HIG adaptive shell:
/// - Spacious centered companion stage
/// - Collapsible translucent sidebar (Characters, History, Wardrobe/Scene,
///   Activities, Settings)
/// - Non-blocking floating side card for overlays & history without covering
///   the character's center
/// - First-class keyboard shortcuts (`Enter`, `Esc`, `Ctrl+,`, `Ctrl+B`, `Ctrl+H`)
class DesktopGnomeShell extends StatelessWidget {
  const DesktopGnomeShell({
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
    this.isBusy = false,
    this.isStreaming = false,
    this.stageAtmosphere,
    this.focusNode,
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
  final bool isBusy;
  final bool isStreaming;
  final StageAtmospherePreset? stageAtmosphere;
  final FocusNode? focusNode;
  final Widget? composerAccessory;
  final VoidCallback? onAttachPressed;

  String _overlayTitle(StageOverlayPanel panel) => switch (panel) {
    StageOverlayPanel.wardrobe => language.text('角色與外觀', 'Wardrobe', '着せ替え'),
    StageOverlayPanel.scene => language.text('切換場景', 'Scene', 'シーン'),
    StageOverlayPanel.characterSwitch =>
      language.text('角色與模型', 'Characters', 'キャラクター'),
    StageOverlayPanel.activities =>
      language.text('共同活動', 'Activities', 'アクティビティ'),
    StageOverlayPanel.asmr => language.text('ASMR 助眠', 'ASMR', 'ASMR'),
    StageOverlayPanel.imageGallery =>
      language.text('生圖相簿', 'Gallery', 'ギャラリー'),
    StageOverlayPanel.saves => language.text('本地存檔槽', 'Local Saves', 'セーブデータ'),
    StageOverlayPanel.importResources =>
      language.text('導入立繪與模型', 'Import Resources', 'リソース導入'),
    StageOverlayPanel.none => '',
  };

  @override
  Widget build(BuildContext context) {
    return Shortcuts(
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.escape): _OnionEscapeIntent(),
        SingleActivator(LogicalKeyboardKey.comma, control: true):
            _OpenSettingsIntent(),
        SingleActivator(LogicalKeyboardKey.comma, meta: true):
            _OpenSettingsIntent(),
        SingleActivator(LogicalKeyboardKey.keyB, control: true):
            _ToggleSidebarIntent(),
        SingleActivator(LogicalKeyboardKey.keyB, meta: true):
            _ToggleSidebarIntent(),
        SingleActivator(LogicalKeyboardKey.keyH, control: true):
            _ToggleHistoryIntent(),
        SingleActivator(LogicalKeyboardKey.keyH, meta: true):
            _ToggleHistoryIntent(),
      },
      child: Actions(
        actions: <Type, Action<Intent>>{
          _OnionEscapeIntent: CallbackAction<_OnionEscapeIntent>(
            onInvoke: (_) => navigation.handleBack(),
          ),
          _OpenSettingsIntent: CallbackAction<_OpenSettingsIntent>(
            onInvoke: (_) {
              onOpenSettings();
              return null;
            },
          ),
          _ToggleSidebarIntent: CallbackAction<_ToggleSidebarIntent>(
            onInvoke: (_) {
              navigation.toggleDesktopSidebar();
              return null;
            },
          ),
          _ToggleHistoryIntent: CallbackAction<_ToggleHistoryIntent>(
            onInvoke: (_) {
              navigation.toggleDialogueHistory();
              return null;
            },
          ),
        },
        child: Focus(
          autofocus: true,
          child: ListenableBuilder(
            listenable: navigation,
            builder: (context, _) {
              final theme = Theme.of(context);
              final semantics = AtelierSemanticColors.of(context);
              final sidebarOpen =
                  navigation.desktopSidebarOpen && !navigation.stageUiHidden;
              final showRightCard = !navigation.stageUiHidden &&
                  (navigation.dialogueHistoryOpen ||
                      navigation.hasOverlayPanel);

              return Stack(
                fit: StackFit.expand,
                children: [
                  // Centered spacious stage
                  stageWidget,

                  // Subtle time-of-day lighting atmosphere wash
                  if (stageAtmosphere != null)
                    StageAtmosphereOverlay(preset: stageAtmosphere!),

                  // Subtle activity edge aura
                  AmbientEdgeGlow(mode: navigation.activityMode),

                  // Subtle top scrim for fused header strip
                  const Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: TopEdgeScrim(extraHeight: 20),
                  ),

                  // Collapsible translucent GNOME HIG left sidebar
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    top: 16,
                    bottom: 16,
                    left: sidebarOpen ? 16 : -268,
                    width: 248,
                    child: _DesktopSidebar(
                      key: const Key('desktop_gnome_sidebar'),
                      speakerName: speakerName,
                      language: language,
                      navigation: navigation,
                      onOpenSettings: onOpenSettings,
                    ),
                  ),

                  // Compact floating sidebar toggle when collapsed
                  if (!sidebarOpen && !navigation.stageUiHidden)
                    Positioned(
                      top: 16,
                      left: 16,
                      child: Material(
                        color: semantics.tonalElevated.withValues(alpha: 0.88),
                        borderRadius: BorderRadius.circular(14),
                        clipBehavior: Clip.antiAlias,
                        child: IconButton(
                          key: const Key('desktop_sidebar_expand_btn'),
                          tooltip: language.text(
                            '展開側邊欄 (Ctrl+B)',
                            'Show sidebar (Ctrl+B)',
                            'サイドバーを表示 (Ctrl+B)',
                          ),
                          onPressed: navigation.toggleDesktopSidebar,
                          icon: const Icon(Icons.view_sidebar_outlined),
                        ),
                      ),
                    ),

                  // Non-blocking floating right card for history or overlay panel
                  if (showRightCard)
                    Positioned(
                      top: 16,
                      right: 16,
                      bottom: 92,
                      width: 340,
                      child: Material(
                        key: const Key('desktop_floating_card'),
                        color: semantics.tonalElevated.withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(24),
                        clipBehavior: Clip.antiAlias,
                        child: Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(
                                18,
                                14,
                                10,
                                10,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      navigation.dialogueHistoryOpen
                                          ? language.text(
                                              '對話紀錄',
                                              'Conversation',
                                              '会話履歴',
                                            )
                                          : _overlayTitle(
                                              navigation.overlayPanel,
                                            ),
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    tooltip: 'Esc',
                                    onPressed: navigation.handleBack,
                                    icon: const Icon(
                                      Icons.close_rounded,
                                      size: 18,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Divider(height: 1, color: semantics.subtleDivider),
                            Expanded(
                              child: navigation.dialogueHistoryOpen
                                  ? InvertedDialogueHistoryPanel(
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
                                    )
                                  : overlayBuilder(
                                      context,
                                      navigation.overlayPanel,
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  // Restore button when stage UI is hidden
                  if (navigation.stageUiHidden)
                    Positioned(
                      left: 16,
                      bottom: 16,
                      child: IconButton.filledTonal(
                        key: const Key('stage_restore_ui_btn'),
                        tooltip: language.text(
                          '顯示介面 (Esc)',
                          'Show UI (Esc)',
                          'UI を表示 (Esc)',
                        ),
                        onPressed: () => navigation.setStageUiHidden(false),
                        icon: const Icon(Icons.visibility_outlined),
                      ),
                    ),

                  // Subtitle + desktop centered composer bar
                  if (!navigation.stageUiHidden)
                    Positioned(
                      left: sidebarOpen ? 280 : 24,
                      right: showRightCard ? 372 : 24,
                      bottom: 16,
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 680),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!navigation.dialogueHistoryOpen &&
                                  latestDialogue.trim().isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(22),
                                    child: StageDialogueOverlay(
                                      speakerName: speakerName,
                                      dialogueText: latestDialogue,
                                      translationText: latestTranslation,
                                      isStreaming: isStreaming,
                                      onTapExpandHistory:
                                          navigation.toggleDialogueHistory,
                                      bottomInset: 16,
                                    ),
                                  ),
                                ),
                              if (composerAccessory != null)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: composerAccessory!,
                                ),
                              _DesktopComposerBar(
                                controller: textController,
                                focusNode: focusNode,
                                onSend: onSend,
                                onAttachPressed: onAttachPressed,
                                isBusy: isBusy || isStreaming,
                                hintText: language.text(
                                  '輸入訊息，按 Enter 發送…',
                                  'Type a message, press Enter to send…',
                                  'メッセージを入力（Enter で送信）…',
                                ),
                                sendTooltip:
                                    language.text('發送', 'Send', '送信'),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _DesktopSidebar extends StatelessWidget {
  const _DesktopSidebar({
    super.key,
    required this.speakerName,
    required this.language,
    required this.navigation,
    required this.onOpenSettings,
  });

  final String speakerName;
  final AppLanguage language;
  final OnionNavigationController navigation;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AtelierSemanticColors.of(context);

    return Material(
      color: semantics.tonalElevated.withValues(alpha: 0.88),
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 8, 12),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: theme.colorScheme.primaryContainer,
                  child: Icon(
                    Icons.auto_awesome_rounded,
                    size: 16,
                    color: theme.colorScheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    speakerName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: language.text(
                    '收合側邊欄 (Ctrl+B)',
                    'Collapse sidebar (Ctrl+B)',
                    'サイドバーを閉じる (Ctrl+B)',
                  ),
                  onPressed: navigation.toggleDesktopSidebar,
                  icon: const Icon(Icons.menu_open_rounded, size: 18),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: semantics.subtleDivider),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              children: [
                _SidebarNavItem(
                  icon: Icons.forum_rounded,
                  label: language.text('對話紀錄', 'History', '会話履歴'),
                  shortcut: 'Ctrl+H',
                  selected: navigation.dialogueHistoryOpen,
                  onTap: navigation.toggleDialogueHistory,
                ),
                _SidebarNavItem(
                  icon: Icons.people_outline_rounded,
                  label: language.text('切換角色', 'Characters', 'キャラクター'),
                  selected:
                      navigation.overlayPanel ==
                      StageOverlayPanel.characterSwitch,
                  onTap: () => navigation.toggleOverlayPanel(
                    StageOverlayPanel.characterSwitch,
                  ),
                ),
                _SidebarNavItem(
                  icon: Icons.checkroom_rounded,
                  label: language.text('換裝外觀', 'Wardrobe', '着せ替え'),
                  selected:
                      navigation.overlayPanel == StageOverlayPanel.wardrobe,
                  onTap: () =>
                      navigation.toggleOverlayPanel(StageOverlayPanel.wardrobe),
                ),
                _SidebarNavItem(
                  icon: Icons.landscape_rounded,
                  label: language.text('切換場景', 'Scene', 'シーン'),
                  selected: navigation.overlayPanel == StageOverlayPanel.scene,
                  onTap: () =>
                      navigation.toggleOverlayPanel(StageOverlayPanel.scene),
                ),
                _SidebarNavItem(
                  icon: Icons.headphones_rounded,
                  label: language.text('共同活動 / ASMR', 'Activities', 'アクティビティ'),
                  selected:
                      navigation.overlayPanel == StageOverlayPanel.activities ||
                      navigation.hasActiveActivity,
                  onTap: () => navigation.toggleOverlayPanel(
                    StageOverlayPanel.activities,
                  ),
                ),
                _SidebarNavItem(
                  icon: Icons.photo_library_outlined,
                  label: language.text('生圖相簿', 'Gallery', 'ギャラリー'),
                  selected:
                      navigation.overlayPanel == StageOverlayPanel.imageGallery,
                  onTap: () => navigation.toggleOverlayPanel(
                    StageOverlayPanel.imageGallery,
                  ),
                ),
                _SidebarNavItem(
                  icon: Icons.save_outlined,
                  label: language.text('本地存檔槽', 'Local Saves', 'セーブデータ'),
                  selected: navigation.overlayPanel == StageOverlayPanel.saves,
                  onTap: () =>
                      navigation.toggleOverlayPanel(StageOverlayPanel.saves),
                ),
                _SidebarNavItem(
                  icon: Icons.upload_file_outlined,
                  label: language.text('導入立繪 / 模型', 'Import', 'リソース導入'),
                  selected:
                      navigation.overlayPanel ==
                      StageOverlayPanel.importResources,
                  onTap: () => navigation.toggleOverlayPanel(
                    StageOverlayPanel.importResources,
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, color: semantics.subtleDivider),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _SidebarNavItem(
                  icon: Icons.visibility_off_outlined,
                  label: language.text('隱藏介面', 'Hide UI', 'UI を隠す'),
                  selected: false,
                  onTap: () => navigation.setStageUiHidden(true),
                ),
                _SidebarNavItem(
                  key: const Key('desktop_sidebar_settings_btn'),
                  icon: Icons.tune_rounded,
                  label: language.text('系統設定', 'Settings', '設定'),
                  shortcut: 'Ctrl+,',
                  selected: navigation.settingsOpen,
                  onTap: onOpenSettings,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SidebarNavItem extends StatelessWidget {
  const _SidebarNavItem({
    super.key,
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.shortcut,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final String? shortcut;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected
            ? theme.colorScheme.primaryContainer.withValues(alpha: 0.72)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 19,
                  color: selected
                      ? theme.colorScheme.onPrimaryContainer
                      : theme.colorScheme.onSurfaceVariant,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected
                          ? theme.colorScheme.onPrimaryContainer
                          : theme.colorScheme.onSurface,
                    ),
                  ),
                ),
                if (shortcut != null)
                  Text(
                    shortcut!,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.7,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DesktopComposerBar extends StatelessWidget {
  const _DesktopComposerBar({
    required this.controller,
    required this.onSend,
    required this.isBusy,
    required this.hintText,
    required this.sendTooltip,
    this.focusNode,
    this.onAttachPressed,
  });

  final TextEditingController controller;
  final FocusNode? focusNode;
  final VoidCallback onSend;
  final VoidCallback? onAttachPressed;
  final bool isBusy;
  final String hintText;
  final String sendTooltip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AtelierSemanticColors.of(context);

    return Material(
      color: semantics.tonalElevated.withValues(alpha: 0.94),
      borderRadius: BorderRadius.circular(28),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          onAttachPressed != null ? 8 : 18,
          6,
          8,
          6,
        ),
        child: Row(
          children: [
            if (onAttachPressed != null)
              IconButton(
                key: const Key('desktop_composer_attach_btn'),
                onPressed: onAttachPressed,
                icon: Icon(
                  Icons.attach_file_rounded,
                  size: 20,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            Expanded(
              child: TextField(
                key: const Key('desktop_composer_input'),
                controller: controller,
                focusNode: focusNode,
                textInputAction: TextInputAction.send,
                onSubmitted: (_) => onSend(),
                maxLines: 3,
                minLines: 1,
                style: theme.textTheme.bodyMedium,
                decoration: InputDecoration(
                  hintText: hintText,
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 10),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox.square(
              dimension: 40,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  if (isBusy)
                    SizedBox.square(
                      dimension: 40,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: semantics.progressRing,
                      ),
                    ),
                  IconButton.filled(
                    key: const Key('desktop_composer_send_btn'),
                    tooltip: sendTooltip,
                    onPressed: onSend,
                    icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
