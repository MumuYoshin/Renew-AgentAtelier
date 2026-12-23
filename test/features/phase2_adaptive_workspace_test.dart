import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:renew_atelier/app/app.dart';
import 'package:renew_atelier/features/settings/settings.dart';
import 'package:renew_atelier/src/app_controller.dart';
import 'package:renew_atelier/src/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  Widget wrapRoot(Widget child, {Size size = const Size(412, 915)}) {
    return MaterialApp(
      theme: buildAtelierM3ETheme(
        accent: AppAccentTheme.jade,
        brightness: Brightness.dark,
      ),
      home: MediaQuery(
        data: MediaQueryData(size: size),
        child: child,
      ),
    );
  }

  group('Phase 2 AtelierRootShell (Mobile)', () {
    testWidgets(
      'renders empty stage placeholder, sends demo message, and opens Phase 2 overlay panels',
      (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final controller = await AppController.load();
        var characterReady = false;

        await tester.pumpWidget(
          wrapRoot(
            AtelierRootShell(
              controller: controller,
              shellModeOverride: AtelierShellMode.mobileThumbFirst,
              enableLifecycleEffects: false,
              onCharacterReady: () => characterReady = true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(characterReady, isTrue);
        expect(
          find.byKey(const ValueKey('character-model-import-placeholder')),
          findsOneWidget,
        );

        // Tap empty-stage import CTA -> opens ResourceImportPanel
        await tester.tap(find.byKey(const Key('stage_empty_import_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('resource_import_panel')), findsOneWidget);

        // Send a demo message via ThumbHubBar
        await tester.enterText(
          find.byKey(const Key('thumb_capsule_input')),
          '你好，測試 Phase 2',
        );
        await tester.tap(find.byKey(const Key('thumb_capsule_send_button')));
        await tester.pump(const Duration(milliseconds: 400));
        await tester.pumpAndSettle();
        expect(controller.messages.length, greaterThanOrEqualTo(2));

        // Open Hub FAB -> open Saves panel -> write slot 0
        await tester.tap(find.byKey(const Key('thumb_hub_fab')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byKey(const Key('hub_action_saves')), findsOneWidget);

        await tester.tap(find.byKey(const Key('hub_action_saves')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('local_saves_panel')), findsOneWidget);

        await tester.tap(find.byKey(const Key('save_slot_write_0')));
        await tester.pumpAndSettle();
        expect(controller.localSaveSlots.first, isNotNull);

        // Open Hub FAB -> open Wardrobe panel
        await tester.tap(find.byKey(const Key('thumb_hub_fab')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.tap(find.byKey(const Key('hub_action_wardrobe')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('model_wardrobe_panel')), findsOneWidget);

        // Open Hub FAB -> open Scene panel and toggle auto scene time
        await tester.tap(find.byKey(const Key('thumb_hub_fab')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.tap(find.byKey(const Key('hub_action_scene')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('scene_selector_panel')), findsOneWidget);
      },
    );
  });

  group('Phase 2 AtelierRootShell (Desktop GNOME HIG)', () {
    testWidgets(
      'navigates Gallery, Saves, Import, Hide UI, Settings, and Esc onion-back cleanly',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final controller = await AppController.load();

        await tester.pumpWidget(
          wrapRoot(
            AtelierRootShell(
              controller: controller,
              shellModeOverride: AtelierShellMode.desktopGnomeHig,
              enableLifecycleEffects: false,
            ),
            size: const Size(1280, 800),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('desktop_gnome_sidebar')), findsOneWidget);

        // Open Image Gallery from sidebar
        await tester.tap(find.text('生圖相簿'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('image_gallery_panel')), findsOneWidget);

        // Open Local Saves from sidebar
        await tester.tap(find.text('本地存檔槽'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('local_saves_panel')), findsOneWidget);

        // Escape closes floating overlay card
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('desktop_floating_card')), findsNothing);

        // Hide UI shows restore button; clicking restore brings back sidebar
        await tester.tap(find.text('隱藏介面'));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('stage_restore_ui_btn')), findsOneWidget);

        await tester.tap(find.byKey(const Key('stage_restore_ui_btn')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('desktop_gnome_sidebar')), findsOneWidget);

        // Open Settings from sidebar
        await tester.tap(find.byKey(const Key('desktop_sidebar_settings_btn')));
        await tester.pumpAndSettle();
        expect(find.byType(AtelierSettingsPage), findsOneWidget);
      },
    );
  });
}
