import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renew_atelier/app/app.dart';
import 'package:renew_atelier/core/core.dart';
import 'package:renew_atelier/features/chat/chat.dart';
import 'package:renew_atelier/src/app_localization.dart';
import 'package:renew_atelier/src/app_theme.dart';

void main() {
  Widget wrapApp(Widget child, {Size size = const Size(412, 915)}) {
    return MaterialApp(
      theme: buildAtelierM3ETheme(
        accent: AppAccentTheme.jade,
        brightness: Brightness.dark,
      ),
      home: MediaQuery(
        data: MediaQueryData(size: size),
        child: Scaffold(body: child),
      ),
    );
  }

  group('MobileThumbShell', () {
    testWidgets(
      'mirrors Hub FAB and capsule controls between right-handed and left-handed modes',
      (tester) async {
        final nav = OnionNavigationController();
        final textController = TextEditingController();
        addTearDown(() {
          nav.dispose();
          textController.dispose();
        });

        await tester.pumpWidget(
          wrapApp(
            AtelierAdaptiveShell(
              shellModeOverride: AtelierShellMode.mobileThumbFirst,
              navigation: nav,
              language: AppLanguage.chinese,
              stageWidget: const ColoredBox(color: Colors.black26),
              speakerName: '測試角色',
              latestDialogue: '你好呀！',
              messages: const [
                ChatMessage(text: '你好呀！', isUser: false),
              ],
              userLabel: '你',
              textController: textController,
              onSend: () {},
              overlayBuilder: (_, _) => const SizedBox.shrink(),
              onOpenSettings: () {},
              leftHanded: false,
            ),
          ),
        );

        final rightFabX = tester.getCenter(find.byKey(const Key('thumb_hub_fab'))).dx;
        final rightInputX =
            tester.getCenter(find.byKey(const Key('thumb_capsule_input'))).dx;
        expect(rightFabX, greaterThan(rightInputX));

        await tester.pumpWidget(
          wrapApp(
            AtelierAdaptiveShell(
              shellModeOverride: AtelierShellMode.mobileThumbFirst,
              navigation: nav,
              language: AppLanguage.chinese,
              stageWidget: const ColoredBox(color: Colors.black26),
              speakerName: '測試角色',
              latestDialogue: '你好呀！',
              messages: const [
                ChatMessage(text: '你好呀！', isUser: false),
              ],
              userLabel: '你',
              textController: textController,
              onSend: () {},
              overlayBuilder: (_, _) => const SizedBox.shrink(),
              onOpenSettings: () {},
              leftHanded: true,
            ),
          ),
        );

        final leftFabX = tester.getCenter(find.byKey(const Key('thumb_hub_fab'))).dx;
        final leftInputX =
            tester.getCenter(find.byKey(const Key('thumb_capsule_input'))).dx;
        expect(leftFabX, lessThan(leftInputX));
      },
    );

    testWidgets(
      'fans out Hub actions, shows busy progress ring, and opens non-modal overlay slot',
      (tester) async {
        final nav = OnionNavigationController();
        final textController = TextEditingController();
        addTearDown(() {
          nav.dispose();
          textController.dispose();
        });

        await tester.pumpWidget(
          wrapApp(
            AtelierAdaptiveShell(
              shellModeOverride: AtelierShellMode.mobileThumbFirst,
              navigation: nav,
              language: AppLanguage.chinese,
              stageWidget: const ColoredBox(color: Colors.black26),
              speakerName: '測試角色',
              latestDialogue: '晚安',
              messages: const [
                ChatMessage(text: '早安', isUser: true),
                ChatMessage(text: '晚安', isUser: false),
              ],
              userLabel: '你',
              textController: textController,
              onSend: () {},
              overlayBuilder: (_, panel) => Center(child: Text('Panel:${panel.name}')),
              onOpenSettings: () {},
              isBusy: true,
            ),
          ),
        );

        // Busy indicator renders around the Hub FAB without blocking modal.
        expect(find.byKey(const Key('thumb_hub_progress_ring')), findsOneWidget);

        // Tap Hub FAB -> submenu fans out
        await tester.tap(find.byKey(const Key('thumb_hub_fab')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byKey(const Key('hub_action_wardrobe')), findsOneWidget);

        // Tap Wardrobe -> submenu collapses and unified overlay slot appears
        await tester.tap(find.byKey(const Key('hub_action_wardrobe')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byKey(const Key('unified_overlay_slot')), findsOneWidget);
        expect(find.text('Panel:wardrobe'), findsOneWidget);
        expect(nav.submenuOpen, isFalse);

        // Toggle history -> replaces wardrobe panel in unified slot & decouples filter input
        nav.toggleDialogueHistory();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        expect(find.byKey(const Key('inverted_history_list')), findsOneWidget);
        expect(find.byKey(const Key('history_decoupled_filter_input')), findsOneWidget);
      },
    );
  });

  group('DesktopGnomeShell', () {
    testWidgets(
      'supports Ctrl+B sidebar toggle, Ctrl+H history, Esc onion back, and Ctrl+, settings',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final nav = OnionNavigationController();
        final textController = TextEditingController();
        var settingsOpened = false;
        addTearDown(() {
          nav.dispose();
          textController.dispose();
        });

        await tester.pumpWidget(
          wrapApp(
            AtelierAdaptiveShell(
              shellModeOverride: AtelierShellMode.desktopGnomeHig,
              navigation: nav,
              language: AppLanguage.chinese,
              stageWidget: const ColoredBox(color: Colors.black26),
              speakerName: '測試角色',
              latestDialogue: '歡迎回來',
              messages: const [
                ChatMessage(text: '歡迎回來', isUser: false),
              ],
              userLabel: '你',
              textController: textController,
              onSend: () {},
              overlayBuilder: (_, panel) => Text('Overlay:${panel.name}'),
              onOpenSettings: () => settingsOpened = true,
            ),
            size: const Size(1280, 800),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byKey(const Key('desktop_gnome_sidebar')), findsOneWidget);
        expect(nav.desktopSidebarOpen, isTrue);

        // Ctrl+B collapses sidebar
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
        expect(nav.desktopSidebarOpen, isFalse);

        // Ctrl+H opens floating history card
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyH);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
        expect(nav.dialogueHistoryOpen, isTrue);
        expect(find.byKey(const Key('desktop_floating_card')), findsOneWidget);

        // Escape peels history layer
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(nav.dialogueHistoryOpen, isFalse);

        // Ctrl+, opens settings
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.comma);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pumpAndSettle();
        expect(settingsOpened, isTrue);
      },
    );
  });
}
