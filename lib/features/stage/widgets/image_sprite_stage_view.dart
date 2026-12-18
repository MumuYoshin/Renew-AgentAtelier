import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';

import '../../../src/character_expression.dart';
import '../controllers/character_stage_controller.dart';
import '../models/stage_models.dart';

/// Micro-motion stage renderer for single-portrait and multi-expression
/// differential image sprites.
///
/// Features:
/// - **Idle Breathing**: smooth sinusoidal vertical float + volume-preserving
///   chest expansion (`scaleY`/`scaleX`) anchored at the bottom.
/// - **Spring Touch Physics**: Squash & Stretch + gentle head-pat compression
///   or poke recoil driven by [SpringSimulation], plus a soft floating
///   reaction bubble.
/// - **Seamless Expression Cross-Fade**: automatically switches expression
///   differentials when [controller.expression] changes.
/// - **Speaking Rhythm**: subtle nod/bounce modulation from `speechEnergy`.
class ImageSpriteStageView extends StatefulWidget {
  const ImageSpriteStageView({
    super.key,
    required this.pack,
    required this.controller,
    this.fit = BoxFit.contain,
    this.alignment = Alignment.bottomCenter,
    this.crossFadeDuration = const Duration(milliseconds: 220),
    this.imageBuilder,
    this.onReady,
    this.onTouch,
  });

  final ImageSpritePack pack;
  final CharacterStageController controller;
  final BoxFit fit;
  final Alignment alignment;
  final Duration crossFadeDuration;

  /// Optional custom image builder (useful for testing or asset overrides).
  final Widget Function(BuildContext context, String imagePath)? imageBuilder;

  final VoidCallback? onReady;
  final ValueChanged<StageTouchEvent>? onTouch;

  @override
  State<ImageSpriteStageView> createState() => _ImageSpriteStageViewState();
}

class _ImageSpriteStageViewState extends State<ImageSpriteStageView>
    with TickerProviderStateMixin {
  late final AnimationController _breathController;
  late final AnimationController _springController;
  late final AnimationController _bubbleController;

  double _impulseScaleX = 0.0;
  double _impulseScaleY = 0.0;
  double _impulseOffsetX = 0.0;
  double _impulseOffsetY = 0.0;
  double _impulseRotation = 0.0;
  Offset _lastTapNormalized = const Offset(0.5, 0.25);
  int _lastHandledTouchNonce = 0;
  bool _readyDispatched = false;

  static const _springDescription = SpringDescription(
    mass: 1.0,
    stiffness: 240.0,
    damping: 15.0,
  );

  @override
  void initState() {
    super.initState();
    _breathController = AnimationController(
      vsync: this,
      duration: _breathingDurationFor(widget.pack),
    );
    _springController = AnimationController.unbounded(vsync: this, value: 0.0);
    _bubbleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    );

    widget.controller.addListener(_onControllerChanged);
    _syncAnimationRunning();
    _notifyReadyOnce();
  }

  @override
  void didUpdateWidget(covariant ImageSpriteStageView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
    }
    if (oldWidget.pack.id != widget.pack.id ||
        oldWidget.pack.breathingPeriodSeconds !=
            widget.pack.breathingPeriodSeconds) {
      _breathController.duration = _breathingDurationFor(widget.pack);
      _readyDispatched = false;
      _notifyReadyOnce();
    }
    _syncAnimationRunning();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    _breathController.dispose();
    _springController.dispose();
    _bubbleController.dispose();
    super.dispose();
  }

  Duration _breathingDurationFor(ImageSpritePack pack) {
    final ms = (pack.breathingPeriodSeconds * 1000).round().clamp(1500, 10000);
    return Duration(milliseconds: ms);
  }

  void _notifyReadyOnce() {
    if (_readyDispatched) return;
    _readyDispatched = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.controller.markReady(true);
      widget.onReady?.call();
    });
  }

  void _onControllerChanged() {
    _syncAnimationRunning();
    final touch = widget.controller.lastTouch;
    if (touch != null && widget.controller.touchNonce != _lastHandledTouchNonce) {
      _lastHandledTouchNonce = widget.controller.touchNonce;
      _triggerSpringReaction(touch);
    }
    if (mounted) {
      setState(() {});
    }
  }

  void _syncAnimationRunning() {
    final shouldRun =
        !widget.controller.paused && widget.pack.breathingAmplitude > 0.001;
    if (shouldRun && !_breathController.isAnimating) {
      _breathController.repeat();
    } else if (!shouldRun && _breathController.isAnimating) {
      _breathController.stop(canceled: false);
    }
  }

  void _triggerSpringReaction(StageTouchEvent event) {
    _lastTapNormalized = event.normalizedPosition;
    final horizontalBias = ((event.normalizedPosition.dx - 0.5) * 2).clamp(
      -1.0,
      1.0,
    );

    switch (event.zone) {
      case StageTouchZone.head:
        // Gentle head-pat squash down + slight warm tilt.
        _impulseScaleX = 0.032;
        _impulseScaleY = -0.042;
        _impulseOffsetX = 0.0;
        _impulseOffsetY = 9.0;
        _impulseRotation = horizontalBias * 0.025;
      case StageTouchZone.face:
        // Subtle shy recoil away from touch.
        _impulseScaleX = -0.022;
        _impulseScaleY = 0.024;
        _impulseOffsetX = -horizontalBias * 8.0;
        _impulseOffsetY = -4.0;
        _impulseRotation = -horizontalBias * 0.03;
      case StageTouchZone.hand:
        // Playful sway.
        _impulseScaleX = 0.018;
        _impulseScaleY = -0.016;
        _impulseOffsetX = horizontalBias * 6.0;
        _impulseOffsetY = 3.0;
        _impulseRotation = horizontalBias * 0.032;
      case StageTouchZone.body:
      case StageTouchZone.other:
        // Springy squash & stretch bounce.
        _impulseScaleX = 0.038;
        _impulseScaleY = -0.036;
        _impulseOffsetX = -horizontalBias * 5.0;
        _impulseOffsetY = 6.0;
        _impulseRotation = -horizontalBias * 0.02;
    }

    // Drive from 1.0 -> 0.0 using damped harmonic spring for natural overshoot.
    final simulation = SpringSimulation(_springDescription, 1.0, 0.0, -1.4);
    _springController.animateWith(simulation);
    _bubbleController.forward(from: 0.0);
  }

  void _handleTapUp(TapUpDetails details, BoxConstraints constraints) {
    final width = math.max(1.0, constraints.maxWidth);
    final height = math.max(1.0, constraints.maxHeight);
    final normalized = Offset(
      (details.localPosition.dx / width).clamp(0.0, 1.0),
      (details.localPosition.dy / height).clamp(0.0, 1.0),
    );
    final event = StageTouchEvent(
      zone: inferStageTouchZone(normalized),
      normalizedPosition: normalized,
      timestamp: DateTime.now(),
    );
    widget.controller.handleTouch(event);
    widget.onTouch?.call(event);
  }

  double _expressionBreathingMultiplier(CharacterExpression expression) =>
      switch (expression) {
        CharacterExpression.laughing => 1.3,
        CharacterExpression.happy || CharacterExpression.tease => 1.15,
        CharacterExpression.sad || CharacterExpression.crying => 0.78,
        CharacterExpression.cuddle || CharacterExpression.shy => 0.9,
        _ => 1.0,
      };

  @override
  Widget build(BuildContext context) {
    final expression = widget.controller.expression;
    final imagePath = widget.pack.resolvePathFor(expression);
    final bubble = widget.controller.reactionBubble;
    final disableAnimations =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;

    return LayoutBuilder(
      builder: (context, constraints) {
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTapUp: (details) => _handleTapUp(details, constraints),
          child: Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              AnimatedBuilder(
                animation: Listenable.merge([
                  _breathController,
                  _springController,
                ]),
                builder: (context, child) {
                  final amp = disableAnimations
                      ? 0.0
                      : widget.pack.breathingAmplitude *
                            _expressionBreathingMultiplier(expression);
                  final phase = _breathController.value * 2 * math.pi;
                  final breathWave = math.sin(phase);
                  final swayWave = math.sin(phase * 0.5 + 0.6);

                  // Speaking adds gentle rhythmic lift.
                  final speechLift = widget.controller.speaking
                      ? (0.35 + widget.controller.speechEnergy * 0.65) *
                            math.sin(phase * 3.0).abs() *
                            3.2
                      : 0.0;

                  final spring = disableAnimations ? 0.0 : _springController.value;

                  final scaleX =
                      1.0 - (0.0045 * amp * breathWave) + (_impulseScaleX * spring);
                  final scaleY =
                      1.0 + (0.0105 * amp * breathWave) + (_impulseScaleY * spring);
                  final offsetX =
                      (1.2 * amp * swayWave) + (_impulseOffsetX * spring);
                  final offsetY =
                      (-3.0 * amp * breathWave) -
                      speechLift +
                      (_impulseOffsetY * spring);
                  final rotation =
                      (0.0035 * amp * swayWave) + (_impulseRotation * spring);

                  return Transform.translate(
                    offset: Offset(offsetX, offsetY),
                    child: Transform(
                      alignment: Alignment.bottomCenter,
                      transform: Matrix4.identity()
                        ..rotateZ(rotation)
                        ..scaleByDouble(scaleX, scaleY, 1.0, 1.0),
                      child: child,
                    ),
                  );
                },
                child: AnimatedSwitcher(
                  duration: disableAnimations
                      ? Duration.zero
                      : widget.crossFadeDuration,
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  layoutBuilder: (currentChild, previousChildren) => Stack(
                    fit: StackFit.expand,
                    alignment: widget.alignment,
                    children: [
                      ...previousChildren,
                      ?currentChild,
                    ],
                  ),
                  child: KeyedSubtree(
                    key: ValueKey('sprite-${widget.pack.id}-$imagePath'),
                    child: _buildSpriteImage(context, imagePath),
                  ),
                ),
              ),
              if (bubble != null)
                _buildReactionBubble(context, bubble, constraints),
            ],
          ),
        );
      },
    );
  }

  Widget _buildSpriteImage(BuildContext context, String imagePath) {
    final custom = widget.imageBuilder;
    if (custom != null) {
      return custom(context, imagePath);
    }
    return Image.file(
      File(imagePath),
      fit: widget.fit,
      alignment: widget.alignment,
      filterQuality: FilterQuality.high,
      gaplessPlayback: true,
      errorBuilder: (context, error, stackTrace) => Center(
        child: Icon(
          Icons.broken_image_outlined,
          size: 42,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _buildReactionBubble(
    BuildContext context,
    StageReactionBubble bubble,
    BoxConstraints constraints,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final anchorX = (_lastTapNormalized.dx * constraints.maxWidth).clamp(
      36.0,
      math.max(36.0, constraints.maxWidth - 36.0),
    );
    final anchorY = (_lastTapNormalized.dy * constraints.maxHeight - 28.0).clamp(
      24.0,
      math.max(24.0, constraints.maxHeight - 60.0),
    );

    return AnimatedBuilder(
      animation: _bubbleController,
      builder: (context, child) {
        final t = _bubbleController.value;
        final opacity = t < 0.18
            ? (t / 0.18)
            : (t > 0.72 ? (1.0 - (t - 0.72) / 0.28).clamp(0.0, 1.0) : 1.0);
        final floatUp = Curves.easeOutCubic.transform(t) * 28.0;
        final scale = t < 0.2
            ? 0.7 + 0.3 * Curves.easeOutBack.transform(t / 0.2)
            : 1.0;

        return Positioned(
          left: anchorX - 24,
          top: anchorY - floatUp,
          child: IgnorePointer(
            child: Opacity(
              opacity: opacity,
              child: Transform.scale(scale: scale, child: child),
            ),
          ),
        );
      },
      child: Container(
        key: ValueKey('stage-reaction-bubble-${bubble.nonce}'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh.withValues(alpha: 0.88),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: scheme.primary.withValues(alpha: 0.18),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Text(
          bubble.message == null || bubble.message!.isEmpty
              ? bubble.symbol
              : '${bubble.symbol} ${bubble.message}',
          style: TextStyle(
            color: scheme.primary,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
