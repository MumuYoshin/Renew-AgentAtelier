import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renew_atelier/features/stage/stage.dart';
import 'package:renew_atelier/src/character_expression.dart';

void main() {
  testWidgets(
    'ImageSpriteStageView cross-fades expressions and reacts to head pats',
    (tester) async {
      final controller = CharacterStageController();
      addTearDown(controller.dispose);

      const pack = ImageSpritePack(
        id: 'pack_aria',
        characterId: 'aria',
        label: '艾莉亞',
        directory: '/virtual/aria',
        defaultImagePath: '/virtual/aria/neutral.png',
        expressionPaths: {
          CharacterExpression.neutral: '/virtual/aria/neutral.png',
          CharacterExpression.happy: '/virtual/aria/happy.png',
          CharacterExpression.shy: '/virtual/aria/shy.png',
        },
      );

      var readyCalled = false;
      final touches = <StageTouchEvent>[];
      final renderedPaths = <String>[];

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 300,
                height: 500,
                child: ImageSpriteStageView(
                  pack: pack,
                  controller: controller,
                  onReady: () => readyCalled = true,
                  onTouch: touches.add,
                  imageBuilder: (context, imagePath) {
                    renderedPaths.add(imagePath);
                    return Container(
                      key: ValueKey('rendered-$imagePath'),
                      color: Colors.transparent,
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      );

      await tester.pump();
      expect(readyCalled, isTrue);
      expect(find.byKey(const ValueKey('rendered-/virtual/aria/neutral.png')), findsOneWidget);

      // Change expression programmatically -> switches to happy sprite.
      controller.setExpression(CharacterExpression.happy);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));
      expect(find.byKey(const ValueKey('rendered-/virtual/aria/happy.png')), findsOneWidget);

      // Reset to neutral, then tap head region (top 15% of the 300x500 box).
      controller.setExpression(CharacterExpression.neutral);
      await tester.pump(const Duration(milliseconds: 250));

      final topLeft = tester.getTopLeft(find.byType(ImageSpriteStageView));
      await tester.tapAt(topLeft + const Offset(150, 60));
      await tester.pump();

      expect(touches, hasLength(1));
      expect(touches.single.zone, StageTouchZone.head);
      expect(controller.reactionBubble?.symbol, '♡');
      expect(find.text('♡'), findsOneWidget);

      // Let timers settle cleanly before teardown.
      controller.clearReactionBubble();
      controller.setExpression(CharacterExpression.neutral);
      await tester.pump(const Duration(milliseconds: 300));
    },
  );
}
