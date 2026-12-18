import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:renew_atelier/app/platform_layout.dart';
import 'package:renew_atelier/features/companion/companion.dart';
import 'package:renew_atelier/features/settings/settings.dart';
import 'package:renew_atelier/src/app_controller.dart';
import 'package:renew_atelier/src/app_localization.dart';
import 'package:renew_atelier/src/app_theme.dart';

void main() {
  group('CompanionOnboardingFlow (3-step)', () {
    testWidgets('completes all 3 steps and emits OnboardingResult', (
      tester,
    ) async {
      OnboardingResult? captured;

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAtelierM3ETheme(
            accent: AppAccentTheme.jade,
            brightness: Brightness.dark,
          ),
          home: CompanionOnboardingFlow(
            language: AppLanguage.chinese,
            onPickSingleImage: () async => 'my_portrait.png',
            onComplete: (result) => captured = result,
          ),
        ),
      );

      // Step 1: Import character
      expect(find.textContaining('1 / 3'), findsOneWidget);
      await tester.tap(find.byKey(const Key('onboarding_import_single_image')));
      await tester.pumpAndSettle();
      expect(find.textContaining('my_portrait.png'), findsOneWidget);

      await tester.tap(find.byKey(const Key('onboarding_next_btn')));
      await tester.pumpAndSettle();

      // Step 2: Select Gemini preset and enter API key
      expect(find.textContaining('2 / 3'), findsOneWidget);
      await tester.tap(find.byKey(const Key('onboarding_endpoint_gemini')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('onboarding_api_key_field')),
        'AIza-test-key',
      );
      await tester.tap(find.byKey(const Key('onboarding_next_btn')));
      await tester.pumpAndSettle();

      // Step 3: Pick persona preset + one-line note and finish
      expect(find.textContaining('3 / 3'), findsOneWidget);
      await tester.tap(
        find.byKey(const Key('onboarding_persona_calm_strategist')),
      );
      await tester.enterText(
        find.byKey(const Key('onboarding_persona_note_field')),
        '深夜陪讀的冷靜夥伴',
      );
      await tester.tap(find.byKey(const Key('onboarding_finish_btn')));
      await tester.pumpAndSettle();

      expect(captured, isNotNull);
      expect(captured!.endpointPreset.isGemini, isTrue);
      expect(captured!.apiKey, 'AIza-test-key');
      expect(captured!.personaPresetId, 'calm_strategist');
      expect(captured!.personaNote, '深夜陪讀的冷靜夥伴');
      expect(captured!.importedCharacterLabel, 'my_portrait.png');
    });
  });

  group('AtelierSettingsPage (GNOME HIG & M3E)', () {
    testWidgets(
      'renders desktop two-pane layout, toggles AMOLED & handedness, and expands 2nd layer',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final controller = await AppController.load();
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: buildAtelierM3ETheme(
              accent: AppAccentTheme.jade,
              brightness: Brightness.dark,
            ),
            home: AtelierSettingsPage(
              controller: controller,
              onClose: () {},
              shellModeOverride: AtelierShellMode.desktopGnomeHig,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('settings_desktop_two_pane')), findsOneWidget);

        // Toggle AMOLED pure black
        await tester.tap(find.byKey(const Key('settings_theme_amoled')));
        await tester.pumpAndSettle();
        expect(controller.themePreference, AppThemePreference.amoled);

        // Toggle left-handed thumb mirror
        final leftHandedFinder = find.byKey(
          const Key('settings_left_handed_switch'),
        );
        await tester.ensureVisible(leftHandedFinder);
        await tester.tap(leftHandedFinder);
        await tester.pumpAndSettle();
        expect(controller.leftHandedThumbMode, isTrue);

        // Advanced display row starts collapsed and expands on tap
        final expanderFinder = find.byKey(
          const Key('settings_appearance_advanced_expander'),
        );
        await tester.ensureVisible(expanderFinder);
        await tester.tap(expanderFinder);
        await tester.pumpAndSettle();
        expect(find.textContaining('台詞字體縮放'), findsOneWidget);
      },
    );

    testWidgets('renders mobile thumb-first settings layout', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final controller = await AppController.load();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAtelierM3ETheme(
            accent: AppAccentTheme.jade,
            brightness: Brightness.light,
          ),
          home: AtelierSettingsPage(
            controller: controller,
            onClose: () {},
            shellModeOverride: AtelierShellMode.mobileThumbFirst,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const Key('settings_mobile_thumb_layout')),
        findsOneWidget,
      );
    });
  });
}
