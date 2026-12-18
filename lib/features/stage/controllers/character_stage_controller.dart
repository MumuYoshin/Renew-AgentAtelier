import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../src/character_expression.dart';
import '../../../src/character_performance.dart';
import '../models/stage_models.dart';

/// Unified controller for the companion character stage.
///
/// Abstracts expression changes, one-shot semantic actions, speaking/lip-sync
/// energy, and touch reactions across all three first-class render formats:
/// - Image Sprite / Multi-Expression Differential (`StageRenderFormat.imageSprite`)
/// - Live2D Cubism (`StageRenderFormat.live2d`)
/// - Spine (`StageRenderFormat.spine`)
class CharacterStageController extends ChangeNotifier {
  CharacterStageController({
    StageRenderFormat initialFormat = StageRenderFormat.none,
    CharacterExpression initialExpression = CharacterExpression.neutral,
  }) : _format = initialFormat,
       _expression = initialExpression;

  StageRenderFormat _format;
  String? _appearanceId;
  ImageSpritePack? _spritePack;
  Set<CharacterExpression> _supportedExpressions = const {
    CharacterExpression.neutral,
  };
  Set<CharacterAction> _supportedActions = const {};
  bool _ready = false;

  CharacterExpression _expression;
  String _expressionIntensity = 'normal';
  CharacterAction _action = CharacterAction.none;
  String? _actionTag;
  int _actionNonce = 0;

  bool _speaking = false;
  double _speechEnergy = 0.0;
  bool _paused = false;

  StageTouchEvent? _lastTouch;
  int _touchNonce = 0;
  StageReactionBubble? _reactionBubble;
  Timer? _bubbleTimer;
  Timer? _temporaryExpressionTimer;
  CharacterExpression? _expressionBeforeTouch;

  final List<ValueChanged<StageTouchEvent>> _touchListeners = [];

  StageRenderFormat get format => _format;
  String? get appearanceId => _appearanceId;
  ImageSpritePack? get spritePack => _spritePack;
  bool get isReady => _ready;

  CharacterExpression get expression => _expression;
  String get expressionIntensity => _expressionIntensity;
  CharacterAction get action => _action;
  String? get actionTag => _actionTag;
  int get actionNonce => _actionNonce;

  bool get speaking => _speaking;
  double get speechEnergy => _speechEnergy;
  bool get paused => _paused;

  StageTouchEvent? get lastTouch => _lastTouch;
  int get touchNonce => _touchNonce;
  StageReactionBubble? get reactionBubble => _reactionBubble;

  StageCapabilitySummary get capabilitySummary => StageCapabilitySummary(
    format: _format,
    appearanceId: _appearanceId,
    supportedExpressions: Set.unmodifiable(_supportedExpressions),
    supportedActions: Set.unmodifiable(_supportedActions),
    isReady: _ready,
  );

  void addTouchListener(ValueChanged<StageTouchEvent> listener) {
    if (!_touchListeners.contains(listener)) {
      _touchListeners.add(listener);
    }
  }

  void removeTouchListener(ValueChanged<StageTouchEvent> listener) {
    _touchListeners.remove(listener);
  }

  /// Binds a new active character appearance to the stage.
  void bindAppearance({
    required StageRenderFormat format,
    required String? appearanceId,
    ImageSpritePack? spritePack,
    Set<CharacterExpression>? supportedExpressions,
    Set<CharacterAction>? supportedActions,
    bool ready = false,
  }) {
    final nextExpressions =
        supportedExpressions ??
        spritePack?.availableExpressions ??
        const {CharacterExpression.neutral};
    final nextActions = supportedActions ?? const <CharacterAction>{};
    final changed =
        _format != format ||
        _appearanceId != appearanceId ||
        _spritePack?.id != spritePack?.id ||
        _ready != ready ||
        !setEquals(_supportedExpressions, nextExpressions) ||
        !setEquals(_supportedActions, nextActions);
    _format = format;
    _appearanceId = appearanceId;
    _spritePack = spritePack;
    _supportedExpressions = Set<CharacterExpression>.from(nextExpressions);
    _supportedActions = Set<CharacterAction>.from(nextActions);
    _ready = ready;
    if (changed) {
      notifyListeners();
    }
  }

  void markReady(bool ready) {
    if (_ready == ready) return;
    _ready = ready;
    notifyListeners();
  }

  /// Sets the active expression and optional intensity (`weak`/`normal`/`strong`).
  void setExpression(
    CharacterExpression expression, {
    String intensity = 'normal',
  }) {
    final normalizedIntensity = const {'weak', 'normal', 'strong'}.contains(
      intensity.trim().toLowerCase(),
    )
        ? intensity.trim().toLowerCase()
        : 'normal';
    _temporaryExpressionTimer?.cancel();
    _temporaryExpressionTimer = null;
    _expressionBeforeTouch = null;

    if (_expression == expression &&
        _expressionIntensity == normalizedIntensity) {
      return;
    }
    _expression = expression;
    _expressionIntensity = normalizedIntensity;
    notifyListeners();
  }

  /// Parses an LLM expression tag such as `happy/strong` or `shy` and applies it.
  void setExpressionFromTag(String tag) {
    setExpression(
      characterExpressionFromTag(tag),
      intensity: characterExpressionIntensityFromTag(tag),
    );
  }

  /// Triggers a one-shot semantic action (and optional raw motion group tag).
  void triggerAction(CharacterAction action, {String? rawTag}) {
    _action = action;
    _actionTag = rawTag ?? (action == CharacterAction.none ? null : action.name);
    _actionNonce += 1;
    notifyListeners();
  }

  /// Updates the speaking flag and optional speech loudness energy (`0.0..1.0`).
  void setSpeaking(bool speaking, {double? energy}) {
    final nextEnergy = speaking
        ? (energy ?? _speechEnergy).clamp(0.0, 1.0)
        : 0.0;
    if (_speaking == speaking && (_speechEnergy - nextEnergy).abs() < 0.001) {
      return;
    }
    _speaking = speaking;
    _speechEnergy = nextEnergy;
    notifyListeners();
  }

  /// Fast-path update for lip-sync / speaking rhythm energy (`0.0..1.0`).
  void updateSpeechEnergy(double energy) {
    final clamped = energy.clamp(0.0, 1.0);
    if ((_speechEnergy - clamped).abs() < 0.01) return;
    _speechEnergy = clamped;
    notifyListeners();
  }

  void setPaused(bool paused) {
    if (_paused == paused) return;
    _paused = paused;
    notifyListeners();
  }

  /// Handles a touch interaction from the stage widget.
  ///
  /// When [triggerDefaultReaction] is true (default), displays a subtle
  /// reaction bubble and briefly shifts expression for tactile responsiveness
  /// (especially noticeable for single/multi-expression image sprites).
  void handleTouch(
    StageTouchEvent event, {
    bool triggerDefaultReaction = true,
    Duration? temporaryExpressionDuration = const Duration(milliseconds: 1800),
  }) {
    _lastTouch = event;
    _touchNonce += 1;

    if (triggerDefaultReaction) {
      final reaction = _defaultReactionForZone(event.zone);
      _showReactionBubble(
        StageReactionBubble(
          nonce: _touchNonce,
          symbol: reaction.symbol,
          zone: event.zone,
        ),
      );
      if (temporaryExpressionDuration != null) {
        _applyTemporaryExpression(
          reaction.expression,
          duration: temporaryExpressionDuration,
        );
      }
    }

    notifyListeners();

    for (final listener in List<ValueChanged<StageTouchEvent>>.of(
      _touchListeners,
    )) {
      listener(event);
    }
  }

  void showReactionBubble({
    required String symbol,
    StageTouchZone zone = StageTouchZone.other,
    String? message,
    Duration duration = const Duration(milliseconds: 1600),
  }) {
    _touchNonce += 1;
    _showReactionBubble(
      StageReactionBubble(
        nonce: _touchNonce,
        symbol: symbol,
        zone: zone,
        message: message,
        duration: duration,
      ),
    );
    notifyListeners();
  }

  void clearReactionBubble() {
    _bubbleTimer?.cancel();
    _bubbleTimer = null;
    if (_reactionBubble == null) return;
    _reactionBubble = null;
    notifyListeners();
  }

  void _showReactionBubble(StageReactionBubble bubble) {
    _bubbleTimer?.cancel();
    _reactionBubble = bubble;
    _bubbleTimer = Timer(bubble.duration, () {
      if (_reactionBubble?.nonce != bubble.nonce) return;
      _reactionBubble = null;
      notifyListeners();
    });
  }

  void _applyTemporaryExpression(
    CharacterExpression target, {
    required Duration duration,
  }) {
    if (_expression == target) return;
    _expressionBeforeTouch ??= _expression;
    _expression = target;
    _temporaryExpressionTimer?.cancel();
    _temporaryExpressionTimer = Timer(duration, () {
      final restore = _expressionBeforeTouch;
      _expressionBeforeTouch = null;
      _temporaryExpressionTimer = null;
      if (restore != null && _expression != restore) {
        _expression = restore;
        notifyListeners();
      }
    });
  }

  ({String symbol, CharacterExpression expression}) _defaultReactionForZone(
    StageTouchZone zone,
  ) => switch (zone) {
    StageTouchZone.head => (
      symbol: '♡',
      expression: CharacterExpression.happy,
    ),
    StageTouchZone.face => (
      symbol: '✦',
      expression: CharacterExpression.shy,
    ),
    StageTouchZone.hand => (
      symbol: '♪',
      expression: CharacterExpression.cuddle,
    ),
    StageTouchZone.body => (
      symbol: '!',
      expression: CharacterExpression.tease,
    ),
    StageTouchZone.other => (
      symbol: '·',
      expression: CharacterExpression.happy,
    ),
  };

  @override
  void dispose() {
    _bubbleTimer?.cancel();
    _temporaryExpressionTimer?.cancel();
    _touchListeners.clear();
    super.dispose();
  }
}
