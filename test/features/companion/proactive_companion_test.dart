import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renew_atelier/features/companion/companion.dart';
import 'package:renew_atelier/src/app_localization.dart';
import 'package:renew_atelier/src/app_theme.dart';

void main() {
  group('ProactiveCompanionEngine', () {
    test('maps hours to morning, afternoon, evening, and lateNight periods', () {
      expect(
        CompanionTimePeriod.fromDateTime(DateTime(2026, 12, 18, 6, 30)),
        CompanionTimePeriod.morning,
      );
      expect(
        CompanionTimePeriod.fromDateTime(DateTime(2026, 12, 18, 14, 0)),
        CompanionTimePeriod.afternoon,
      );
      expect(
        CompanionTimePeriod.fromDateTime(DateTime(2026, 12, 18, 19, 15)),
        CompanionTimePeriod.evening,
      );
      expect(
        CompanionTimePeriod.fromDateTime(DateTime(2026, 12, 18, 23, 45)),
        CompanionTimePeriod.lateNight,
      );
      expect(
        CompanionTimePeriod.fromDateTime(DateTime(2026, 12, 19, 2, 10)),
        CompanionTimePeriod.lateNight,
      );
    });

    test('detects absence tiers and weaves recent memory into long-absence greeting', () {
      final now = DateTime(2026, 12, 18, 20, 0);
      final engine = ProactiveCompanionEngine(clock: () => now);

      expect(
        engine.evaluateAbsence(now.subtract(const Duration(hours: 2))),
        AbsenceTier.none,
      );
      expect(
        engine.evaluateAbsence(now.subtract(const Duration(hours: 6))),
        AbsenceTier.shortBreak,
      );
      expect(
        engine.evaluateAbsence(now.subtract(const Duration(hours: 20))),
        AbsenceTier.returning,
      );
      expect(
        engine.evaluateAbsence(now.subtract(const Duration(days: 3))),
        AbsenceTier.longAbsence,
      );

      final greeting = engine.buildProactiveGreeting(
        characterName: '小晴',
        language: AppLanguage.chinese,
        lastInteraction: now.subtract(const Duration(days: 3)),
        recentMemories: const ['週末想去海邊看日落'],
        personaNote: '溫柔體貼',
      );

      expect(greeting.absenceTier, AbsenceTier.longAbsence);
      expect(greeting.period, CompanionTimePeriod.evening);
      expect(greeting.message, contains('週末想去海邊看日落'));
      expect(greeting.llmPrompt, contains('小晴'));
      expect(greeting.llmPrompt, contains('longAbsence'));
    });

    test('respects proactive greeting cooldown and period transitions', () {
      final now = DateTime(2026, 12, 18, 18, 0);
      final engine = ProactiveCompanionEngine(clock: () => now);

      // Within 2-hour cooldown -> suppressed
      expect(
        engine.shouldOfferGreeting(
          lastProactiveAt: now.subtract(const Duration(minutes: 45)),
          lastGreetedPeriod: CompanionTimePeriod.afternoon,
        ),
        isFalse,
      );

      // Past cooldown + new period -> allowed
      expect(
        engine.shouldOfferGreeting(
          lastProactiveAt: now.subtract(const Duration(hours: 3)),
          lastGreetedPeriod: CompanionTimePeriod.afternoon,
        ),
        isTrue,
      );

      // Same period and no long absence -> suppressed
      expect(
        engine.shouldOfferGreeting(
          lastInteraction: now.subtract(const Duration(hours: 1)),
          lastProactiveAt: now.subtract(const Duration(hours: 3)),
          lastGreetedPeriod: CompanionTimePeriod.evening,
        ),
        isFalse,
      );
    });

    test('builds character life moment with candid snapshot prompt', () {
      final now = DateTime(2026, 12, 18, 18, 30);
      final engine = ProactiveCompanionEngine(clock: () => now);

      final moment = engine.buildLifeMoment(
        characterName: 'Luna',
        language: AppLanguage.english,
        recentMemories: const ['baking cinnamon rolls'],
        personaNote: 'cheerful and cozy',
      );

      expect(moment.period, CompanionTimePeriod.evening);
      expect(moment.caption, contains('baking cinnamon rolls'));
      expect(moment.hasCandidPrompt, isTrue);
      expect(moment.candidImagePrompt, contains('Luna'));
      expect(moment.candidImagePrompt, contains('baking cinnamon rolls'));
    });
  });

  group('StageAtmosphereOverlay & CompanionLifeMomentCard', () {
    testWidgets('renders atmosphere preset and triggers candid snapshot callback', (
      tester,
    ) async {
      final engine = ProactiveCompanionEngine(
        clock: () => DateTime(2026, 12, 18, 23, 0),
      );
      final moment = engine.buildLifeMoment(
        characterName: '小晴',
        language: AppLanguage.chinese,
      );
      var candidTapped = false;
      var chatTapped = false;

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAtelierM3ETheme(
            accent: AppAccentTheme.jade,
            brightness: Brightness.dark,
          ),
          home: Scaffold(
            body: Stack(
              children: [
                StageAtmosphereOverlay(preset: engine.currentAtmosphere()),
                Center(
                  child: CompanionLifeMomentCard(
                    moment: moment,
                    language: AppLanguage.chinese,
                    onTriggerCandidSnapshot: () => candidTapped = true,
                    onChatAboutMoment: () => chatTapped = true,
                  ),
                ),
              ],
            ),
          ),
        ),
      );

      expect(
        find.byKey(const ValueKey('stage_atmosphere_lateNight')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const Key('life_moment_candid_btn')));
      await tester.tap(find.byKey(const Key('life_moment_chat_btn')));
      expect(candidTapped, isTrue);
      expect(chatTapped, isTrue);
    });
  });
}
