import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/platform_layout.dart';
import '../../../core/theme/atelier_semantic_colors.dart';

class _PopSubpageIntent extends Intent {
  const _PopSubpageIntent();
}

/// Pushes an M3E × GNOME HIG settings sub-page onto the Navigator stack.
Future<T?> pushAtelierSettingsSubpage<T>({
  required BuildContext context,
  required WidgetBuilder builder,
}) {
  return Navigator.of(context).push<T>(
    MaterialPageRoute<T>(builder: builder),
  );
}

/// Unified adaptive host for second-level settings pages.
///
/// - **Desktop (`desktopGnomeHig`)**: Top GNOME HIG header bar with back
///   navigation, centered content column (`maxWidth`), optional footer action
///   bar, and `Esc` shortcut support.
/// - **Mobile (`mobileThumbFirst`)**: Zero-top-bar immersion with a bottom
///   thumb-zone navigation bar mirroring `leftHanded` preference, optional
///   thumb-zone action strip, and non-clipping layout.
class AtelierSettingsSubpage extends StatelessWidget {
  const AtelierSettingsSubpage({
    super.key,
    required this.title,
    required this.body,
    this.subtitle,
    this.headerActions = const [],
    this.footerActions = const [],
    this.scrollable = true,
    this.maxWidth = 720,
    this.canPop = true,
    this.leftHanded = false,
    this.backTooltip,
    this.onBack,
    this.shellModeOverride,
    this.pageKey,
  });

  final String title;
  final String? subtitle;
  final Widget body;
  final List<Widget> headerActions;
  final List<Widget> footerActions;
  final bool scrollable;
  final double maxWidth;
  final bool canPop;
  final bool leftHanded;
  final String? backTooltip;
  final VoidCallback? onBack;
  final AtelierShellMode? shellModeOverride;
  final Key? pageKey;

  void _handleBack(BuildContext context) {
    if (!canPop) return;
    if (onBack != null) {
      onBack!();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final mode = resolveAtelierShellMode(context, override: shellModeOverride);

    return PopScope(
      canPop: canPop,
      child: Shortcuts(
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.escape): _PopSubpageIntent(),
        },
        child: Actions(
          actions: <Type, Action<Intent>>{
            _PopSubpageIntent: CallbackAction<_PopSubpageIntent>(
              onInvoke: (_) {
                _handleBack(context);
                return null;
              },
            ),
          },
          child: Focus(
            autofocus: true,
            child: mode == AtelierShellMode.desktopGnomeHig
                ? _buildDesktop(context)
                : _buildMobile(context),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context, {required EdgeInsets padding}) {
    if (!scrollable) {
      return Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: body,
        ),
      );
    }
    return SingleChildScrollView(
      padding: padding,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: body,
        ),
      ),
    );
  }

  Widget _buildDesktop(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AtelierSemanticColors.of(context);
    final tooltip =
        backTooltip ?? MaterialLocalizations.of(context).backButtonTooltip;

    return Scaffold(
      key: pageKey ?? const Key('settings_subpage_desktop'),
      backgroundColor: semantics.tonalSurface,
      body: SafeArea(
        child: Column(
          children: [
            Container(
              decoration: BoxDecoration(
                color: semantics.tonalCard,
                border: Border(
                  bottom: BorderSide(color: semantics.subtleDivider),
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  IconButton(
                    key: const Key('subpage_back_btn'),
                    tooltip: tooltip,
                    onPressed: canPop ? () => _handleBack(context) : null,
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (subtitle != null && subtitle!.isNotEmpty)
                          Text(
                            subtitle!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (headerActions.isNotEmpty) ...[
                    const SizedBox(width: 12),
                    Wrap(
                      spacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: headerActions,
                    ),
                  ],
                ],
              ),
            ),
            Expanded(
              child: _buildContent(
                context,
                padding: const EdgeInsets.symmetric(
                  horizontal: 32,
                  vertical: 24,
                ),
              ),
            ),
            if (footerActions.isNotEmpty)
              Container(
                decoration: BoxDecoration(
                  color: semantics.tonalCard,
                  border: Border(
                    top: BorderSide(color: semantics.subtleDivider),
                  ),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: maxWidth),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Flexible(
                          child: Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            alignment: WrapAlignment.end,
                            children: footerActions,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildMobile(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AtelierSemanticColors.of(context);
    final tooltip =
        backTooltip ?? MaterialLocalizations.of(context).backButtonTooltip;

    final backPill = Material(
      color: theme.colorScheme.primaryContainer,
      shape: const CircleBorder(),
      clipBehavior: Clip.antiAlias,
      child: IconButton(
        key: const Key('subpage_back_btn'),
        tooltip: tooltip,
        onPressed: canPop ? () => _handleBack(context) : null,
        icon: Icon(
          Icons.arrow_back_rounded,
          color: theme.colorScheme.onPrimaryContainer,
        ),
      ),
    );

    final titleBlock = Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          if (subtitle != null && subtitle!.isNotEmpty)
            Text(
              subtitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );

    return Scaffold(
      key: pageKey ?? const Key('settings_subpage_mobile'),
      backgroundColor: semantics.tonalSurface,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: _buildContent(
                context,
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
              ),
            ),
            if (footerActions.isNotEmpty)
              Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: semantics.tonalCard,
                  border: Border(
                    top: BorderSide(color: semantics.subtleDivider),
                  ),
                ),
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.end,
                  children: footerActions,
                ),
              ),
            Container(
              decoration: BoxDecoration(
                color: semantics.tonalCard,
                border: Border(
                  top: BorderSide(
                    color: footerActions.isEmpty
                        ? semantics.subtleDivider
                        : semantics.subtleDivider.withValues(alpha: 0.45),
                  ),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Row(
                children: leftHanded
                    ? [
                        backPill,
                        const SizedBox(width: 10),
                        titleBlock,
                        if (headerActions.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          ...headerActions,
                        ],
                      ]
                    : [
                        titleBlock,
                        if (headerActions.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          ...headerActions,
                        ],
                        const SizedBox(width: 10),
                        backPill,
                      ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
