import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renew_atelier/app/app.dart';
import 'package:renew_atelier/core/core.dart';
import 'package:renew_atelier/features/activities/activities.dart';
import 'package:renew_atelier/features/chat/chat.dart';
import 'package:renew_atelier/features/voice_asmr/voice_asmr.dart';
import 'package:renew_atelier/src/app_localization.dart';
import 'package:renew_atelier/src/app_theme.dart';

void main() {
  group('PomodoroCompanionController', () {
    test('cycles focus -> shortBreak -> focus -> longBreak and emits check-ins', () {
      final events = <PomodoroCheckInEvent>[];
      final pomodoro = PomodoroCompanionController(
        config: const PomodoroConfig(
          focusDuration: Duration(minutes: 10),
          shortBreakDuration: Duration(minutes: 2),
          longBreakDuration: Duration(minutes: 6),
          cyclesBeforeLongBreak: 2,
        ),
        enableAutoTick: false,
        onCheckIn: events.add,
      );
      addTearDown(pomodoro.dispose);

      expect(pomodoro.phase, PomodoroPhase.idle);
      pomodoro.startFocus();
      expect(pomodoro.phase, PomodoroPhase.focus);
      expect(pomodoro.isRunning, isTrue);

      pomodoro.advance(const Duration(minutes: 5));
      expect(pomodoro.progress, closeTo(0.5, 0.001));
      expect(pomodoro.formattedRemaining, '05:00');

      // Finish first focus cycle -> shortBreak
      pomodoro.advance(const Duration(minutes: 5));
      expect(pomodoro.phase, PomodoroPhase.shortBreak);
      expect(pomodoro.completedFocusCycles, 1);
      expect(events.last.nextPhase, PomodoroPhase.shortBreak);

      // Pause should freeze countdown
      pomodoro.pause();
      pomodoro.advance(const Duration(minutes: 2));
      expect(pomodoro.phase, PomodoroPhase.shortBreak);

      // Resume & finish short break -> focus
      pomodoro.resume();
      pomodoro.advance(const Duration(minutes: 2));
      expect(pomodoro.phase, PomodoroPhase.focus);

      // Finish second focus cycle -> longBreak
      pomodoro.advance(const Duration(minutes: 10));
      expect(pomodoro.phase, PomodoroPhase.longBreak);
      expect(pomodoro.completedFocusCycles, 2);
      expect(events.last.nextPhase, PomodoroPhase.longBreak);
      expect(
        events.last.localizedMessage(AppLanguage.chinese),
        contains('2'),
      );
    });
  });

  group('BedtimeAsmrController', () {
    test('smoothly fades volume during final window and auto-stops at zero', () {
      final volumes = <double>[];
      var autoStopped = false;
      final asmr = BedtimeAsmrController(
        defaultDuration: const Duration(minutes: 5),
        fadeOutDuration: const Duration(seconds: 60),
        enableAutoTick: false,
        onVolumeMultiplierChanged: volumes.add,
        onAutoStop: () => autoStopped = true,
      );
      addTearDown(asmr.dispose);

      asmr.start();
      expect(asmr.status, BedtimeAsmrStatus.active);
      expect(asmr.volumeMultiplier, 1.0);

      // Advance to 30 seconds remaining (mid-fade)
      asmr.advance(const Duration(minutes: 4, seconds: 30));
      expect(asmr.status, BedtimeAsmrStatus.fadingOut);
      expect(asmr.volumeMultiplier, closeTo(0.5, 0.02));
      expect(autoStopped, isFalse);

      // Extending by 5 minutes restores full volume and exits fade-out
      asmr.extend(const Duration(minutes: 5));
      expect(asmr.status, BedtimeAsmrStatus.active);
      expect(asmr.volumeMultiplier, 1.0);

      // Advance all remaining time -> completed + auto-stop
      asmr.advance(const Duration(minutes: 5, seconds: 30));
      expect(asmr.status, BedtimeAsmrStatus.completed);
      expect(asmr.volumeMultiplier, 0.0);
      expect(autoStopped, isTrue);
      expect(volumes, isNotEmpty);
    });
  });

  group('ActivitiesOverlayPanel & Hub determinate progress ring', () {
    testWidgets('starts Pomodoro and Bedtime ASMR and updates navigation activity mode', (
      tester,
    ) async {
      final nav = OnionNavigationController();
      final pomodoro = PomodoroCompanionController(enableAutoTick: false);
      final asmr = BedtimeAsmrController(enableAutoTick: false);
      var continuousAsmr = false;
      addTearDown(() {
        nav.dispose();
        pomodoro.dispose();
        asmr.dispose();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAtelierM3ETheme(
            accent: AppAccentTheme.jade,
            brightness: Brightness.dark,
          ),
          home: Scaffold(
            body: ActivitiesOverlayPanel(
              language: AppLanguage.chinese,
              pomodoro: pomodoro,
              bedtimeAsmr: asmr,
              navigation: nav,
              continuousAsmrEnabled: continuousAsmr,
              onToggleContinuousAsmr: (v) => continuousAsmr = v,
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const Key('pomodoro_primary_btn')));
      await tester.pump();
      expect(pomodoro.isRunning, isTrue);
      expect(nav.activityMode, StageActivityMode.pomodoro);

      // Switch to ASMR tab
      await tester.tap(find.text('ASMR'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('asmr_primary_btn')));
      await tester.pump();
      expect(asmr.isRunning, isTrue);
      expect(continuousAsmr, isTrue);
      expect(nav.activityMode, StageActivityMode.asmr);
    });

    testWidgets('renders determinate activity progress ring on MobileThumbShell Hub FAB', (
      tester,
    ) async {
      final nav = OnionNavigationController()
        ..setActivityMode(StageActivityMode.pomodoro);
      final textController = TextEditingController();
      addTearDown(() {
        nav.dispose();
        textController.dispose();
      });

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAtelierM3ETheme(
            accent: AppAccentTheme.jade,
            brightness: Brightness.dark,
          ),
          home: MediaQuery(
            data: const MediaQueryData(size: Size(412, 915)),
            child: Scaffold(
              body: AtelierAdaptiveShell(
                shellModeOverride: AtelierShellMode.mobileThumbFirst,
                navigation: nav,
                language: AppLanguage.chinese,
                stageWidget: const ColoredBox(color: Colors.black26),
                speakerName: '測試角色',
                latestDialogue: '專注中…',
                messages: const [ChatMessage(text: '專注中…', isUser: false)],
                userLabel: '你',
                textController: textController,
                onSend: () {},
                overlayBuilder: (_, _) => const SizedBox.shrink(),
                onOpenSettings: () {},
                activityProgress: 0.42,
              ),
            ),
          ),
        ),
      );

      expect(find.byKey(const Key('thumb_hub_activity_ring')), findsOneWidget);
    });
  });
}
