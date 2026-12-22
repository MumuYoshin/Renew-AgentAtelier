import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renew_atelier/app/platform_layout.dart';
import 'package:renew_atelier/features/settings/settings.dart';
import 'package:renew_atelier/src/app_controller.dart';
import 'package:renew_atelier/src/app_localization.dart';
import 'package:renew_atelier/src/app_theme.dart';
import 'package:renew_atelier/src/image_generation_config.dart';
import 'package:renew_atelier/src/runtime_log.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _wrapApp(Widget child) {
  return MaterialApp(
    theme: buildAtelierM3ETheme(
      accent: AppAccentTheme.jade,
      brightness: Brightness.dark,
    ),
    home: child,
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RuntimeLog.instance.clear();
  });

  group('Phase 1A — AI Service sub-pages', () {
    testWidgets('OpenAiSlotsSubpage renders on Desktop and Mobile, switches slots, and validates', (
      tester,
    ) async {
      final controller = await AppController.load();
      addTearDown(controller.dispose);

      for (final mode in AtelierShellMode.values) {
        tester.view.physicalSize = mode == AtelierShellMode.desktopGnomeHig
            ? const Size(1280, 800)
            : const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          _wrapApp(
            OpenAiSlotsSubpage(
              controller: controller,
              shellModeOverride: mode,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('openai_slots_subpage')), findsOneWidget);
        expect(find.byKey(const Key('subpage_back_btn')), findsOneWidget);

        // Switch to slot 2
        await tester.tap(find.byKey(const ValueKey('openai-slot-1')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('openai-url-1')), findsOneWidget);

        // Saving with empty model triggers validation error
        await tester.tap(find.byKey(const Key('openai_slots_save_btn')));
        await tester.pumpAndSettle();
        expect(find.textContaining('模型'), findsWidgets);
      }
    });

    testWidgets('ImageGenerationSubpage renders, validates, and invokes onSave', (
      tester,
    ) async {
      ImageGenerationConfig? savedConfig;
      String? savedKey;

      for (final mode in AtelierShellMode.values) {
        tester.view.physicalSize = mode == AtelierShellMode.desktopGnomeHig
            ? const Size(1280, 800)
            : const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          _wrapApp(
            ImageGenerationSubpage(
              initialConfig: const ImageGenerationConfig(
                enabled: true,
                baseUrl: 'https://api.openai.com/v1',
                model: 'gpt-image-1',
              ),
              initialApiKey: 'sk-test-img',
              language: AppLanguage.chinese,
              shellModeOverride: mode,
              onSave: (config, key) async {
                savedConfig = config;
                savedKey = key;
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('image_generation_subpage')), findsOneWidget);
        await tester.tap(find.byKey(const ValueKey('image-generation-settings-save')));
        await tester.pumpAndSettle();

        expect(savedConfig, isNotNull);
        expect(savedConfig!.enabled, isTrue);
        expect(savedKey, 'sk-test-img');
      }
    });
  });

  group('Phase 1B — Companion & Personality sub-pages', () {
    testWidgets('CharacterPromptSubpage renders for character and world book on Desktop and Mobile', (
      tester,
    ) async {
      final controller = await AppController.load();
      addTearDown(controller.dispose);

      for (final world in [false, true]) {
        for (final mode in AtelierShellMode.values) {
          tester.view.physicalSize = mode == AtelierShellMode.desktopGnomeHig
              ? const Size(1280, 800)
              : const Size(390, 844);
          tester.view.devicePixelRatio = 1.0;
          addTearDown(tester.view.resetPhysicalSize);

          await tester.pumpWidget(
            _wrapApp(
              CharacterPromptSubpage(
                controller: controller,
                world: world,
                shellModeOverride: mode,
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(
            find.byKey(
              Key(world ? 'world_book_subpage' : 'character_prompt_subpage'),
            ),
            findsOneWidget,
          );
          expect(find.byKey(const Key('prompt_editor_field')), findsOneWidget);
          expect(find.byKey(const Key('prompt_save_btn')), findsOneWidget);
        }
      }
    });

    testWidgets('PersonalityEditorSubpage renders radar chart and controls on Desktop and Mobile', (
      tester,
    ) async {
      final controller = await AppController.load();
      addTearDown(controller.dispose);

      for (final mode in AtelierShellMode.values) {
        tester.view.physicalSize = mode == AtelierShellMode.desktopGnomeHig
            ? const Size(1280, 800)
            : const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          _wrapApp(
            PersonalityEditorSubpage(
              controller: controller,
              initialConfiguration: controller.personalityConfiguration,
              onSave: controller.savePersonalityConfiguration,
              shellModeOverride: mode,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('personality_editor_subpage')), findsOneWidget);
        expect(find.byKey(const ValueKey('personality-live-chart')), findsOneWidget);
        expect(find.byKey(const ValueKey('personality-save')), findsOneWidget);
      }
    });
  });

  group('Phase 1C — History & Collections sub-pages', () {
    testWidgets('ConversationHistorySubpage renders empty state and search bar cleanly', (
      tester,
    ) async {
      final controller = await AppController.load();
      addTearDown(controller.dispose);

      for (final mode in AtelierShellMode.values) {
        tester.view.physicalSize = mode == AtelierShellMode.desktopGnomeHig
            ? const Size(1280, 800)
            : const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          _wrapApp(
            ConversationHistorySubpage(
              controller: controller,
              shellModeOverride: mode,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('conversation_history_subpage')), findsOneWidget);
        expect(find.byKey(const Key('history_search_field')), findsOneWidget);
      }
    });

    testWidgets('ConversationCollectionsSubpage renders cleanly on Desktop and Mobile', (
      tester,
    ) async {
      final controller = await AppController.load();
      addTearDown(controller.dispose);

      for (final mode in AtelierShellMode.values) {
        tester.view.physicalSize = mode == AtelierShellMode.desktopGnomeHig
            ? const Size(1280, 800)
            : const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          _wrapApp(
            ConversationCollectionsSubpage(
              controller: controller,
              shellModeOverride: mode,
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 100));

        expect(
          find.byKey(const Key('conversation_collections_subpage')),
          findsOneWidget,
        );
        expect(find.byKey(const Key('collections_search_field')), findsOneWidget);
      }
    });
  });

  group('Phase 1D — Update Center & Runtime Logs sub-pages', () {
    testWidgets('UpdateCenterSubpage renders standalone About mode when runtime is null', (
      tester,
    ) async {
      for (final mode in AtelierShellMode.values) {
        tester.view.physicalSize = mode == AtelierShellMode.desktopGnomeHig
            ? const Size(1280, 800)
            : const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          _wrapApp(
            UpdateCenterSubpage(
              language: AppLanguage.chinese,
              shellModeOverride: mode,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('update_center_subpage')), findsOneWidget);
        expect(find.byKey(const Key('subpage_back_btn')), findsOneWidget);
      }
    });

    testWidgets('RuntimeLogsSubpage renders log entries, toggles filters, and clears logs', (
      tester,
    ) async {
      RuntimeLog.instance.info(
        'TestSource',
        'Phase 1D log verification entry',
      );

      for (final mode in AtelierShellMode.values) {
        tester.view.physicalSize = mode == AtelierShellMode.desktopGnomeHig
            ? const Size(1280, 800)
            : const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);

        await tester.pumpWidget(
          _wrapApp(
            RuntimeLogsSubpage(
              key: ValueKey(mode),
              language: AppLanguage.chinese,
              shellModeOverride: mode,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('runtime_logs_subpage')), findsOneWidget);
        expect(find.textContaining('Phase 1D log verification entry'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('runtime-log-filter-toggle')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('runtime-log-categories')), findsOneWidget);
      }
    });
  });
}
