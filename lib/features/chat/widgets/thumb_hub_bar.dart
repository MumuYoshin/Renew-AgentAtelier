import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../core/navigation/onion_navigation_controller.dart';
import '../../../core/theme/atelier_semantic_colors.dart';

/// Action item fanned out from the circular Hub FAB when expanded.
class ThumbHubAction {
  const ThumbHubAction({
    required this.id,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.active = false,
  });

  final String id;
  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool active;
}

/// Android Thumb-First bottom control hub combining:
/// 1. Full-width adaptive input capsule (clamped 56–64dp, `NavigationBar ∪ IME` safe)
/// 2. Circular primary Hub FAB (`+` rotating 135° to `×`, progress ring when busy,
///    same-hue fill shift during activities, staggered fan-out submenu)
/// 3. Full handedness mirroring (left-handed puts Hub FAB on the left and pulls
///    high-frequency controls inside the capsule toward the Hub side).
class ThumbHubBar extends StatefulWidget {
  const ThumbHubBar({
    super.key,
    required this.textController,
    required this.onSend,
    required this.submenuOpen,
    required this.onToggleSubmenu,
    required this.hubActions,
    this.leftHanded = false,
    this.isBusy = false,
    this.activityMode = StageActivityMode.none,
    this.activityProgress,
    this.hintText = '說點什麼…',
    this.sendTooltip = '發送',
    this.hubTooltip = '主動作中樞',
    this.focusNode,
    this.onAttachPressed,
  });

  final TextEditingController textController;
  final VoidCallback onSend;
  final bool submenuOpen;
  final VoidCallback onToggleSubmenu;
  final List<ThumbHubAction> hubActions;
  final bool leftHanded;
  final bool isBusy;
  final StageActivityMode activityMode;
  final double? activityProgress;
  final String hintText;
  final String sendTooltip;
  final String hubTooltip;
  final FocusNode? focusNode;
  final VoidCallback? onAttachPressed;

  @override
  State<ThumbHubBar> createState() => _ThumbHubBarState();
}

class _ThumbHubBarState extends State<ThumbHubBar>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fanController;

  @override
  void initState() {
    super.initState();
    _fanController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
      value: widget.submenuOpen ? 1.0 : 0.0,
    );
  }

  @override
  void didUpdateWidget(ThumbHubBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.submenuOpen != widget.submenuOpen) {
      if (widget.submenuOpen) {
        _fanController.forward();
      } else {
        _fanController.reverse();
      }
    }
  }

  @override
  void dispose() {
    _fanController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final screenHeight = media.size.height;
    // Adaptive capsule/hub height: 8% of viewport height clamped to 56–64dp.
    final barHeight = (screenHeight * 0.08).clamp(56.0, 64.0);
    // Unified NavigationBar ∪ IME keyboard avoidance.
    final bottomInset = math.max(
      media.viewPadding.bottom,
      media.viewInsets.bottom,
    );

    final capsule = Expanded(
      child: _InputCapsule(
        height: barHeight,
        controller: widget.textController,
        focusNode: widget.focusNode,
        leftHanded: widget.leftHanded,
        hintText: widget.hintText,
        sendTooltip: widget.sendTooltip,
        onSend: widget.onSend,
        onAttachPressed: widget.onAttachPressed,
      ),
    );

    final hubButton = _CircularHubFab(
      size: barHeight,
      expanded: widget.submenuOpen,
      isBusy: widget.isBusy,
      activityMode: widget.activityMode,
      activityProgress: widget.activityProgress,
      tooltip: widget.hubTooltip,
      onPressed: widget.onToggleSubmenu,
    );

    return Padding(
      padding: EdgeInsets.fromLTRB(12, 8, 12, bottomInset + 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: widget.leftHanded
            ? CrossAxisAlignment.start
            : CrossAxisAlignment.end,
        children: [
          AnimatedBuilder(
            animation: _fanController,
            builder: (context, _) {
              if (_fanController.value == 0) return const SizedBox.shrink();
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: widget.leftHanded
                      ? CrossAxisAlignment.start
                      : CrossAxisAlignment.end,
                  children: [
                    for (int i = 0; i < widget.hubActions.length; i++)
                      _FannedHubActionChip(
                        action: widget.hubActions[i],
                        animation: _fanController,
                        // Reverse index so items nearest the FAB appear first.
                        staggerIndex: widget.hubActions.length - 1 - i,
                        total: widget.hubActions.length,
                        leftHanded: widget.leftHanded,
                      ),
                  ],
                ),
              );
            },
          ),
          Row(
            key: ValueKey(
              widget.leftHanded ? 'thumb_hub_left' : 'thumb_hub_right',
            ),
            children: widget.leftHanded
                ? [hubButton, const SizedBox(width: 10), capsule]
                : [capsule, const SizedBox(width: 10), hubButton],
          ),
        ],
      ),
    );
  }
}

class _InputCapsule extends StatelessWidget {
  const _InputCapsule({
    required this.height,
    required this.controller,
    required this.leftHanded,
    required this.hintText,
    required this.sendTooltip,
    required this.onSend,
    this.focusNode,
    this.onAttachPressed,
  });

  final double height;
  final TextEditingController controller;
  final FocusNode? focusNode;
  final bool leftHanded;
  final String hintText;
  final String sendTooltip;
  final VoidCallback onSend;
  final VoidCallback? onAttachPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AtelierSemanticColors.of(context);

    final sendButton = IconButton(
      key: const Key('thumb_capsule_send_button'),
      tooltip: sendTooltip,
      onPressed: onSend,
      icon: Icon(
        Icons.arrow_upward_rounded,
        color: theme.colorScheme.primary,
      ),
    );

    final attachButton = onAttachPressed == null
        ? null
        : IconButton(
            key: const Key('thumb_capsule_attach_button'),
            onPressed: onAttachPressed,
            icon: Icon(
              Icons.attach_file_rounded,
              size: 20,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          );

    final textField = Expanded(
      child: TextField(
        key: const Key('thumb_capsule_input'),
        controller: controller,
        focusNode: focusNode,
        textInputAction: TextInputAction.send,
        onSubmitted: (_) => onSend(),
        maxLines: 3,
        minLines: 1,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: theme.colorScheme.onSurface,
        ),
        decoration: InputDecoration(
          hintText: hintText,
          hintStyle: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 12,
          ),
          border: InputBorder.none,
          isDense: true,
        ),
      ),
    );

    return Material(
      color: semantics.tonalElevated.withValues(alpha: 0.94),
      elevation: 0,
      borderRadius: BorderRadius.circular(height / 2),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: height),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            // High-frequency send button always hugs the Hub FAB side.
            children: leftHanded
                ? [sendButton, textField, ?attachButton]
                : [?attachButton, textField, sendButton],
          ),
        ),
      ),
    );
  }
}

class _CircularHubFab extends StatelessWidget {
  const _CircularHubFab({
    required this.size,
    required this.expanded,
    required this.isBusy,
    required this.activityMode,
    this.activityProgress,
    required this.tooltip,
    required this.onPressed,
  });

  final double size;
  final bool expanded;
  final bool isBusy;
  final StageActivityMode activityMode;
  final double? activityProgress;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AtelierSemanticColors.of(context);

    final fillColor = switch (activityMode) {
      StageActivityMode.asmr => semantics.asmrAura,
      StageActivityMode.pomodoro => semantics.focusAura,
      StageActivityMode.none =>
        expanded ? semantics.deepConfirm : theme.colorScheme.primaryContainer,
    };

    final iconColor = activityMode != StageActivityMode.none
        ? Colors.white
        : theme.colorScheme.onPrimaryContainer;

    final iconData = switch (activityMode) {
      StageActivityMode.asmr when !expanded => Icons.headphones_rounded,
      StageActivityMode.pomodoro when !expanded => Icons.timer_rounded,
      _ => Icons.add_rounded,
    };

    final showActivityRing =
        !isBusy &&
        activityMode != StageActivityMode.none &&
        activityProgress != null;
    final showRing = isBusy || showActivityRing;

    return Tooltip(
      message: tooltip,
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (isBusy)
              SizedBox.square(
                key: const Key('thumb_hub_progress_ring'),
                dimension: size,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  color: semantics.progressRing,
                ),
              )
            else if (showActivityRing)
              SizedBox.square(
                key: const Key('thumb_hub_activity_ring'),
                dimension: size,
                child: CircularProgressIndicator(
                  value: activityProgress!.clamp(0.0, 1.0),
                  strokeWidth: 3,
                  backgroundColor: theme.colorScheme.onSurface.withValues(
                    alpha: 0.14,
                  ),
                  color: semantics.progressRing,
                ),
              ),
            SizedBox.square(
              dimension: showRing ? size - 6 : size,
              child: Material(
                key: const Key('thumb_hub_fab'),
                color: fillColor,
                shape: const CircleBorder(),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: onPressed,
                  child: Center(
                    child: AnimatedRotation(
                      duration: const Duration(milliseconds: 240),
                      curve: Curves.easeOutBack,
                      turns: expanded ? 0.375 : 0.0, // 135 degrees
                      child: Icon(iconData, color: iconColor, size: 26),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FannedHubActionChip extends StatelessWidget {
  const _FannedHubActionChip({
    required this.action,
    required this.animation,
    required this.staggerIndex,
    required this.total,
    required this.leftHanded,
  });

  final ThumbHubAction action;
  final Animation<double> animation;
  final int staggerIndex;
  final int total;
  final bool leftHanded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AtelierSemanticColors.of(context);
    final step = total > 1 ? 0.45 / total : 0.0;
    final start = (staggerIndex * step).clamp(0.0, 0.55);
    final end = (start + 0.55).clamp(start + 0.1, 1.0);
    final curved = CurvedAnimation(
      parent: animation,
      curve: Interval(start, end, curve: Curves.easeOutBack),
      reverseCurve: Interval(start, end, curve: Curves.easeInCubic),
    );

    final bg = action.active
        ? theme.colorScheme.primaryContainer
        : semantics.tonalElevated.withValues(alpha: 0.96);
    final fg = action.active
        ? theme.colorScheme.onPrimaryContainer
        : theme.colorScheme.onSurface;

    return FadeTransition(
      opacity: curved,
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.82, end: 1.0).animate(curved),
        alignment: leftHanded ? Alignment.centerLeft : Alignment.centerRight,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Material(
            color: bg,
            borderRadius: BorderRadius.circular(999),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: Key('hub_action_${action.id}'),
              onTap: action.onPressed,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 11,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: leftHanded
                      ? [
                          Icon(action.icon, size: 18, color: fg),
                          const SizedBox(width: 10),
                          Text(
                            action.label,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: fg,
                            ),
                          ),
                        ]
                      : [
                          Text(
                            action.label,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: fg,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Icon(action.icon, size: 18, color: fg),
                        ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
