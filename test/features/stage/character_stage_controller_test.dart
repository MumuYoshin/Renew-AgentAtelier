import 'package:flutter_test/flutter_test.dart';
import 'package:renew_atelier/features/stage/stage.dart';
import 'package:renew_atelier/src/character_expression.dart';
import 'package:renew_atelier/src/character_performance.dart';

void main() {
  test('inferStageTouchZone maps normalized coordinates to semantic zones', () {
    expect(inferStageTouchZone(const Offset(0.5, 0.12)), StageTouchZone.head);
    expect(inferStageTouchZone(const Offset(0.5, 0.35)), StageTouchZone.face);
    expect(inferStageTouchZone(const Offset(0.5, 0.60)), StageTouchZone.body);
    expect(inferStageTouchZone(const Offset(0.15, 0.60)), StageTouchZone.hand);
    expect(inferStageTouchZone(const Offset(0.5, 0.95)), StageTouchZone.other);
  });

  test('CharacterStageController unifies expression, action, speaking, and touch', () async {
    final controller = CharacterStageController();
    addTearDown(controller.dispose);

    final receivedTouches = <StageTouchEvent>[];
    controller.addTouchListener(receivedTouches.add);

    controller.bindAppearance(
      format: StageRenderFormat.imageSprite,
      appearanceId: 'sprite_1',
      supportedExpressions: const {
        CharacterExpression.neutral,
        CharacterExpression.happy,
        CharacterExpression.shy,
      },
      ready: true,
    );

    expect(controller.format, StageRenderFormat.imageSprite);
    expect(controller.isReady, isTrue);
    expect(controller.capabilitySummary.hasMultiExpression, isTrue);

    controller.setExpressionFromTag('shy/strong');
    expect(controller.expression, CharacterExpression.shy);
    expect(controller.expressionIntensity, 'strong');

    controller.triggerAction(CharacterAction.wave);
    expect(controller.action, CharacterAction.wave);
    expect(controller.actionNonce, 1);

    controller.setSpeaking(true, energy: 0.72);
    expect(controller.speaking, isTrue);
    expect(controller.speechEnergy, closeTo(0.72, 0.001));

    controller.setSpeaking(false);
    expect(controller.speaking, isFalse);
    expect(controller.speechEnergy, 0.0);

    // Head-pat triggers happy temporary expression + heart bubble, then restores.
    controller.setExpression(CharacterExpression.neutral);
    controller.handleTouch(
      StageTouchEvent(
        zone: StageTouchZone.head,
        normalizedPosition: const Offset(0.5, 0.15),
        timestamp: DateTime.now(),
      ),
      temporaryExpressionDuration: const Duration(milliseconds: 40),
    );
    expect(receivedTouches, hasLength(1));
    expect(controller.expression, CharacterExpression.happy);
    expect(controller.reactionBubble?.symbol, '♡');

    await Future<void>.delayed(const Duration(milliseconds: 70));
    expect(controller.expression, CharacterExpression.neutral);
  });
}
