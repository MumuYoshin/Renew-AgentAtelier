import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:renew_atelier/app/app.dart';
import 'package:renew_atelier/features/settings/settings.dart';
import 'package:renew_atelier/features/sync/sync.dart';
import 'package:renew_atelier/src/app_controller.dart';
import 'package:renew_atelier/src/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('SyncDirectoryService', () {
    test('pushes and pulls state + sprites across platforms with SHA-256 verification', () async {
      final tempRoot = await Directory.systemTemp.createTemp(
        'atelier_sync_test_',
      );
      addTearDown(() => tempRoot.delete(recursive: true));

      final syncDir = Directory('${tempRoot.path}/shared_sync_folder');
      final localSprites = Directory('${tempRoot.path}/local_sprites')
        ..createSync(recursive: true);
      final restoredSprites = Directory('${tempRoot.path}/restored_sprites');

      final spriteFile = File('${localSprites.path}/pack1/happy.png');
      await spriteFile.parent.create(recursive: true);
      await spriteFile.writeAsBytes([137, 80, 78, 71, 1, 2, 3, 4]);

      final androidSync = SyncDirectoryService(
        platformName: 'android',
        clock: () => DateTime.utc(2026, 12, 18, 12, 0, 0),
      );

      final initialInspect = await androidSync.inspectDirectory(syncDir.path);
      expect(initialInspect.status, SyncComparisonStatus.directoryUnavailable);

      final sampleState = <String, dynamic>{
        'characterId': 'custom_luna',
        'messages': [
          {'text': 'Hello from Android!', 'isUser': false},
        ],
        'memories': ['Likes stargazing'],
      };

      final pushResult = await androidSync.pushToDirectory(
        directoryPath: syncDir.path,
        appState: sampleState,
        imageSpritesDir: localSprites,
      );
      expect(pushResult.success, isTrue);
      expect(pushResult.filesTransferred, 2);

      final windowsSync = SyncDirectoryService(
        platformName: 'windows',
        clock: () => DateTime.utc(2026, 12, 18, 12, 5, 0),
      );
      final remoteInspect = await windowsSync.inspectDirectory(
        syncDir.path,
        localUpdatedAt: DateTime.utc(2026, 12, 18, 11, 0, 0),
      );
      expect(remoteInspect.exists, isTrue);
      expect(remoteInspect.writable, isTrue);
      expect(remoteInspect.status, SyncComparisonStatus.remoteNewer);
      expect(remoteInspect.remoteManifest?.sourcePlatform, 'android');

      final pullResult = await windowsSync.pullFromDirectory(
        directoryPath: syncDir.path,
        targetImageSpritesDir: restoredSprites,
      );
      expect(pullResult.success, isTrue);
      expect(pullResult.restoredState?['characterId'], 'custom_luna');
      expect(
        await File('${restoredSprites.path}/pack1/happy.png').readAsBytes(),
        [137, 80, 78, 71, 1, 2, 3, 4],
      );

      // Tampering with synced file must fail SHA-256 verification
      await File(
        '${syncDir.path}/state/app_state.json',
      ).writeAsString('{"tampered":true}');
      final tamperedPull = await windowsSync.pullFromDirectory(
        directoryPath: syncDir.path,
      );
      expect(tamperedPull.success, isFalse);
      expect(tamperedPull.error, contains('Checksum mismatch'));
    });
  });

  group('MigrationPackageService', () {
    test('exports and imports verified cross-platform ZIP archive', () async {
      final tempRoot = await Directory.systemTemp.createTemp(
        'atelier_migration_test_',
      );
      addTearDown(() => tempRoot.delete(recursive: true));

      final spritesDir = Directory('${tempRoot.path}/sprites')
        ..createSync(recursive: true);
      final galleryDir = Directory('${tempRoot.path}/gallery')
        ..createSync(recursive: true);
      await File('${spritesDir.path}/base.png').writeAsBytes([1, 2, 3]);
      await File('${galleryDir.path}/candid_01.png').writeAsBytes([9, 8, 7]);

      final zipPath = '${tempRoot.path}/backup.zip';
      final exporter = MigrationPackageService(
        platformName: 'windows',
        clock: () => DateTime.utc(2026, 12, 18, 14, 0, 0),
      );

      final exportReport = await exporter.exportMigrationZip(
        outputPath: zipPath,
        appState: {
          'characterId': 'luna',
          'messages': [
            {'text': 'See you on Android!', 'isUser': false},
          ],
          'memories': ['Morning coffee ritual'],
        },
        imageSpritesDir: spritesDir,
        generatedImagesDir: galleryDir,
        includeGeneratedImages: true,
      );
      expect(exportReport.success, isTrue);
      expect(exportReport.entryCount, 4); // state + sprite + gallery + manifest

      final restoredSprites = Directory('${tempRoot.path}/out_sprites');
      final restoredGallery = Directory('${tempRoot.path}/out_gallery');
      final importer = MigrationPackageService(platformName: 'android');
      final importReport = await importer.importMigrationZip(
        archivePath: zipPath,
        targetImageSpritesDir: restoredSprites,
        targetGeneratedImagesDir: restoredGallery,
      );

      expect(importReport.success, isTrue);
      expect(importReport.sourcePlatform, 'windows');
      expect(importReport.restoredState?['characterId'], 'luna');
      expect(importReport.restoredSpriteFiles, 1);
      expect(importReport.restoredGalleryFiles, 1);
      expect(
        await File('${restoredGallery.path}/candid_01.png').readAsBytes(),
        [9, 8, 7],
      );
    });

    test('rejects ZIP-slip path traversal entries during import', () async {
      final tempRoot = await Directory.systemTemp.createTemp(
        'atelier_zipslip_test_',
      );
      addTearDown(() => tempRoot.delete(recursive: true));

      final archive = Archive()
        ..addFile(ArchiveFile('../escape.txt', 4, [1, 2, 3, 4]));
      final zipFile = File('${tempRoot.path}/evil.zip');
      await zipFile.writeAsBytes(ZipEncoder().encode(archive));

      final service = MigrationPackageService();
      final report = await service.importMigrationZip(
        archivePath: zipFile.path,
      );
      expect(report.success, isFalse);
      expect(report.error, contains('Unsafe'));
    });
  });

  group('SyncSettingsGroup in AtelierSettingsPage', () {
    setUp(() {
      SharedPreferences.setMockInitialValues({});
    });

    testWidgets('shows Sync & Data tab and persists proactive companion toggle', (
      tester,
    ) async {
      final controller = await AppController.load();
      addTearDown(controller.dispose);

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAtelierM3ETheme(
            accent: AppAccentTheme.jade,
            brightness: Brightness.dark,
          ),
          home: AtelierSettingsPage(
            shellModeOverride: AtelierShellMode.desktopGnomeHig,
            initialCategory: AtelierSettingsCategory.syncAndData,
            controller: controller,
            onClose: () {},
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('sync_pick_dir_row')), findsOneWidget);
      expect(find.byKey(const Key('migration_export_row')), findsOneWidget);
      expect(find.byKey(const Key('migration_import_row')), findsOneWidget);

      expect(controller.proactiveCompanionEnabled, isTrue);
      final proactiveSwitch = find.byKey(const Key('proactive_companion_switch'));
      await tester.ensureVisible(proactiveSwitch);
      await tester.tap(proactiveSwitch);
      await tester.pump();
      expect(controller.proactiveCompanionEnabled, isFalse);
    });
  });
}
