import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/platform_layout.dart';
import '../../../core/theme/atelier_semantic_colors.dart';
import '../../../src/app_controller.dart';
import '../../../src/app_localization.dart';
import 'ai_service_settings_group.dart';
import 'appearance_settings_group.dart';
import 'companion_settings_group.dart';
import 'sync_settings_group.dart';
import 'voice_activity_settings_group.dart';

enum AtelierSettingsCategory {
  appearance,
  aiService,
  companion,
  voiceAndActivity,
  syncAndData,
}

class _CloseSettingsIntent extends Intent {
  const _CloseSettingsIntent();
}

/// Dual-platform adaptive settings host following GNOME HIG two-layer
/// progressive disclosure:
/// - **Windows / Desktop**: Two-pane layout (left category rail + right
///   centered `PreferencesGroup` pane). Supports `Esc` to return to stage.
/// - **Android / Mobile**: M3E grouped category cards with a thumb-friendly
///   bottom bar for category switching and single-handed back navigation.
class AtelierSettingsPage extends StatefulWidget {
  const AtelierSettingsPage({
    super.key,
    required this.controller,
    required this.onClose,
    this.initialCategory = AtelierSettingsCategory.appearance,
    this.onRelaunchOnboarding,
    this.onOpenLegacyAdvancedSettings,
    this.onOpenRuntimeLogs,
    this.shellModeOverride,
  });

  final AppController controller;
  final VoidCallback onClose;
  final AtelierSettingsCategory initialCategory;
  final VoidCallback? onRelaunchOnboarding;
  final VoidCallback? onOpenLegacyAdvancedSettings;
  final VoidCallback? onOpenRuntimeLogs;
  final AtelierShellMode? shellModeOverride;

  @override
  State<AtelierSettingsPage> createState() => _AtelierSettingsPageState();
}

class _AtelierSettingsPageState extends State<AtelierSettingsPage> {
  late AtelierSettingsCategory _category;

  @override
  void initState() {
    super.initState();
    _category = widget.initialCategory;
  }

  String _categoryLabel(AtelierSettingsCategory category, AppLanguage lang) =>
      switch (category) {
        AtelierSettingsCategory.appearance =>
          lang.text('外觀與操作', 'Appearance', '外観と操作'),
        AtelierSettingsCategory.aiService =>
          lang.text('AI 服務', 'AI Engine', 'AI エンジン'),
        AtelierSettingsCategory.companion =>
          lang.text('角色與性格', 'Companion', 'キャラクター'),
        AtelierSettingsCategory.voiceAndActivity =>
          lang.text('語音與活動', 'Voice & ASMR', '音声と活動'),
        AtelierSettingsCategory.syncAndData =>
          lang.text('同步與備份', 'Sync & Data', '同期とバックアップ'),
      };

  IconData _categoryIcon(AtelierSettingsCategory category) => switch (category) {
    AtelierSettingsCategory.appearance => Icons.palette_outlined,
    AtelierSettingsCategory.aiService => Icons.hub_outlined,
    AtelierSettingsCategory.companion => Icons.auto_awesome_outlined,
    AtelierSettingsCategory.voiceAndActivity => Icons.headphones_outlined,
    AtelierSettingsCategory.syncAndData => Icons.sync_rounded,
  };

  Widget _buildActiveGroup() {
    return switch (_category) {
      AtelierSettingsCategory.appearance => AppearanceSettingsGroup(
        controller: widget.controller,
      ),
      AtelierSettingsCategory.aiService => AiServiceSettingsGroup(
        controller: widget.controller,
        onOpenFullLegacySettings: widget.onOpenLegacyAdvancedSettings,
      ),
      AtelierSettingsCategory.companion => CompanionSettingsGroup(
        controller: widget.controller,
        onRelaunchOnboarding: widget.onRelaunchOnboarding,
        onOpenAdvancedCompanion: widget.onOpenLegacyAdvancedSettings,
      ),
      AtelierSettingsCategory.voiceAndActivity => VoiceActivitySettingsGroup(
        controller: widget.controller,
        onOpenAdvancedVoice: widget.onOpenLegacyAdvancedSettings,
        onOpenRuntimeLogs: widget.onOpenRuntimeLogs,
      ),
      AtelierSettingsCategory.syncAndData => SyncSettingsGroup(
        controller: widget.controller,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final mode = resolveAtelierShellMode(
      context,
      override: widget.shellModeOverride,
    );

    return Shortcuts(
      shortcuts: const <ShortcutActivator, Intent>{
        SingleActivator(LogicalKeyboardKey.escape): _CloseSettingsIntent(),
      },
      child: Actions(
        actions: <Type, Action<Intent>>{
          _CloseSettingsIntent: CallbackAction<_CloseSettingsIntent>(
            onInvoke: (_) {
              widget.onClose();
              return null;
            },
          ),
        },
        child: Focus(
          autofocus: true,
          child: AnimatedBuilder(
            animation: widget.controller,
            builder: (context, _) {
              return mode == AtelierShellMode.desktopGnomeHig
                  ? _buildDesktopLayout(context)
                  : _buildMobileLayout(context);
            },
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopLayout(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AtelierSemanticColors.of(context);
    final lang = widget.controller.interfaceLanguage;

    return Scaffold(
      key: const Key('settings_desktop_two_pane'),
      backgroundColor: semantics.tonalSurface,
      body: SafeArea(
        child: Row(
          children: [
            // GNOME HIG left navigation pane
            Container(
              width: 248,
              color: semantics.tonalCard,
              padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      IconButton(
                        key: const Key('settings_back_btn'),
                        tooltip: lang.text('返回舞台 (Esc)', 'Back (Esc)', '戻る'),
                        onPressed: widget.onClose,
                        icon: const Icon(Icons.arrow_back_rounded),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        lang.text('系統設定', 'Preferences', '設定'),
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  for (final cat in AtelierSettingsCategory.values)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Material(
                        color: _category == cat
                            ? theme.colorScheme.primaryContainer.withValues(
                                alpha: 0.72,
                              )
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(14),
                        clipBehavior: Clip.antiAlias,
                        child: InkWell(
                          key: Key('settings_nav_${cat.name}'),
                          onTap: () => setState(() => _category = cat),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 11,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  _categoryIcon(cat),
                                  size: 19,
                                  color: _category == cat
                                      ? theme.colorScheme.onPrimaryContainer
                                      : theme.colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    _categoryLabel(cat, lang),
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: _category == cat
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            VerticalDivider(width: 1, color: semantics.subtleDivider),
            // Centered GNOME HIG preference pane
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 32,
                  vertical: 28,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 660),
                    child: _buildActiveGroup(),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMobileLayout(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AtelierSemanticColors.of(context);
    final lang = widget.controller.interfaceLanguage;
    final leftHanded = widget.controller.leftHandedThumbMode;

    final backPill = Material(
      color: theme.colorScheme.primaryContainer,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: IconButton(
        key: const Key('settings_back_btn'),
        tooltip: lang.text('返回舞台', 'Back to stage', 'ステージに戻る'),
        onPressed: widget.onClose,
        icon: Icon(
          Icons.arrow_back_rounded,
          color: theme.colorScheme.onPrimaryContainer,
        ),
      ),
    );

    final categoryStrip = Expanded(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final cat in AtelierSettingsCategory.values) ...[
              ChoiceChip(
                key: Key('settings_nav_${cat.name}'),
                avatar: Icon(_categoryIcon(cat), size: 16),
                label: Text(_categoryLabel(cat, lang)),
                selected: _category == cat,
                onSelected: (_) => setState(() => _category = cat),
              ),
              const SizedBox(width: 6),
            ],
          ],
        ),
      ),
    );

    return Scaffold(
      key: const Key('settings_mobile_thumb_layout'),
      backgroundColor: semantics.tonalSurface,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
                child: _buildActiveGroup(),
              ),
            ),
            // Thumb-friendly bottom navigation & back bar (mirrors handedness)
            Container(
              color: semantics.tonalCard,
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
              child: Row(
                children: leftHanded
                    ? [backPill, const SizedBox(width: 10), categoryStrip]
                    : [categoryStrip, const SizedBox(width: 10), backPill],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
