import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../../src/app_controller.dart';
import '../../../src/app_localization.dart';
import '../../sync/sync.dart';
import '../widgets/preferences_widgets.dart';

/// Cross-platform Sync, Backup & Proactive Companion settings group following
/// GNOME HIG two-layer progressive disclosure:
/// - Custom sync directory for Syncthing / OneDrive / Google Drive
/// - One-click cross-platform migration ZIP export & import
/// - Contextual proactive companion toggle & advanced sync options
class SyncSettingsGroup extends StatefulWidget {
  const SyncSettingsGroup({
    super.key,
    required this.controller,
    this.syncService,
    this.migrationService,
    this.onPickSyncDirectory,
    this.onPickExportZipPath,
    this.onPickImportZipPath,
  });

  final AppController controller;
  final SyncDirectoryService? syncService;
  final MigrationPackageService? migrationService;
  final Future<String?> Function()? onPickSyncDirectory;
  final Future<String?> Function()? onPickExportZipPath;
  final Future<String?> Function()? onPickImportZipPath;

  @override
  State<SyncSettingsGroup> createState() => _SyncSettingsGroupState();
}

class _SyncSettingsGroupState extends State<SyncSettingsGroup> {
  late final SyncDirectoryService _syncService;
  late final MigrationPackageService _migrationService;

  SyncFolderInspection? _inspection;
  bool _busy = false;
  String? _statusMessage;

  @override
  void initState() {
    super.initState();
    _syncService = widget.syncService ?? SyncDirectoryService();
    _migrationService = widget.migrationService ?? MigrationPackageService();
    _refreshInspection();
  }

  Future<void> _refreshInspection() async {
    final dir = widget.controller.customSyncDirectory;
    if (dir.isEmpty) {
      if (mounted) {
        setState(() => _inspection = null);
      }
      return;
    }
    final result = await _syncService.inspectDirectory(
      dir,
      localUpdatedAt: widget.controller.lastSyncedAt,
    );
    if (mounted) {
      setState(() => _inspection = result);
    }
  }

  Future<void> _chooseDirectory() async {
    final picked = widget.onPickSyncDirectory != null
        ? await widget.onPickSyncDirectory!()
        : await FilePicker.getDirectoryPath();
    if (picked == null || picked.trim().isEmpty) return;
    widget.controller.setCustomSyncDirectory(picked.trim());
    await _refreshInspection();
  }

  Future<void> _pushSync() async {
    final dir = widget.controller.customSyncDirectory;
    if (dir.isEmpty || _busy) return;
    final lang = widget.controller.interfaceLanguage;
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    try {
      final result = await _syncService.pushToDirectory(
        directoryPath: dir,
        appState: widget.controller.exportData(),
        includeGeneratedImages: widget.controller.syncIncludeGeneratedImages,
      );
      if (result.success) {
        widget.controller.markSyncedAt(result.timestamp);
      }
      await _refreshInspection();
      if (mounted) {
        setState(() {
          _statusMessage = result.success
              ? lang.text(
                  '已同步 ${result.filesTransferred} 個檔案至同步目錄',
                  'Synced ${result.filesTransferred} files to directory.',
                  '${result.filesTransferred} 件を同期フォルダへ保存しました。',
                )
              : lang.text(
                  '同步失敗：${result.error}',
                  'Sync failed: ${result.error}',
                  '同期に失敗しました: ${result.error}',
                );
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pullSync() async {
    final dir = widget.controller.customSyncDirectory;
    if (dir.isEmpty || _busy) return;
    final lang = widget.controller.interfaceLanguage;
    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    try {
      final result = await _syncService.pullFromDirectory(directoryPath: dir);
      if (result.success && result.restoredState != null) {
        await widget.controller.importData(result.restoredState!);
        widget.controller.markSyncedAt(result.timestamp);
      }
      await _refreshInspection();
      if (mounted) {
        setState(() {
          _statusMessage = result.success
              ? lang.text(
                  '已從同步目錄還原最新資料',
                  'Pulled latest snapshot from sync directory.',
                  '同期フォルダから最新データを読み込みました。',
                )
              : lang.text(
                  '讀取失敗：${result.error}',
                  'Pull failed: ${result.error}',
                  '読み込みに失敗しました: ${result.error}',
                );
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _exportMigrationZip() async {
    if (_busy) return;
    final lang = widget.controller.interfaceLanguage;

    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    try {
      if (widget.onPickExportZipPath != null) {
        final outputPath = await widget.onPickExportZipPath!();
        if (outputPath == null || outputPath.trim().isEmpty) return;
        final report = await _migrationService.exportMigrationZip(
          outputPath: outputPath.trim(),
          appState: widget.controller.exportData(),
          includeGeneratedImages: widget.controller.syncIncludeGeneratedImages,
        );
        if (mounted) {
          setState(() {
            _statusMessage = report.success
                ? lang.text(
                    '已匯出遷移包（${report.entryCount} 項）',
                    'Exported migration package (${report.entryCount} entries).',
                    '移行パッケージを書き出しました（${report.entryCount} 件）。',
                  )
                : lang.text(
                    '匯出失敗：${report.error}',
                    'Export failed: ${report.error}',
                    '書き出しに失敗しました: ${report.error}',
                  );
          });
        }
        return;
      }

      final tempDir = await Directory.systemTemp.createTemp('atelier_export_');
      try {
        final tempZip = File(
          '${tempDir.path}${Platform.pathSeparator}renew_atelier_migration.zip',
        );
        final report = await _migrationService.exportMigrationZip(
          outputPath: tempZip.path,
          appState: widget.controller.exportData(),
          includeGeneratedImages: widget.controller.syncIncludeGeneratedImages,
        );
        if (!report.success) {
          if (mounted) {
            setState(() {
              _statusMessage = lang.text(
                '匯出失敗：${report.error}',
                'Export failed: ${report.error}',
                '書き出しに失敗しました: ${report.error}',
              );
            });
          }
          return;
        }
        final bytes = Uint8List.fromList(await tempZip.readAsBytes());
        final savedUri = await FilePicker.saveFile(
          dialogTitle: lang.text(
            '匯出跨端遷移包',
            'Export Migration Package',
            '移行パッケージを書き出し',
          ),
          fileName: 'renew_atelier_migration.zip',
          bytes: bytes,
          mimeType: 'application/zip',
        );
        if (savedUri == null) return;
        if (mounted) {
          setState(() {
            _statusMessage = lang.text(
              '已匯出遷移包（${report.entryCount} 項）',
              'Exported migration package (${report.entryCount} entries).',
              '移行パッケージを書き出しました（${report.entryCount} 件）。',
            );
          });
        }
      } finally {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _importMigrationZip() async {
    if (_busy) return;
    final lang = widget.controller.interfaceLanguage;
    String? archivePath;
    Directory? tempDir;
    if (widget.onPickImportZipPath != null) {
      archivePath = await widget.onPickImportZipPath!();
    } else {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['zip'],
      );
      if (picked == null) return;
      if (picked.path != null && picked.path!.trim().isNotEmpty) {
        archivePath = picked.path;
      } else {
        tempDir = await Directory.systemTemp.createTemp('atelier_import_');
        final tempFile = File(
          '${tempDir.path}${Platform.pathSeparator}import.zip',
        );
        await tempFile.writeAsBytes(await picked.readAsBytes(), flush: true);
        archivePath = tempFile.path;
      }
    }
    if (archivePath == null || archivePath.trim().isEmpty) return;

    setState(() {
      _busy = true;
      _statusMessage = null;
    });
    try {
      final report = await _migrationService.importMigrationZip(
        archivePath: archivePath.trim(),
      );
      if (report.success && report.restoredState != null) {
        await widget.controller.importData(report.restoredState!);
      }
      if (mounted) {
        setState(() {
          _statusMessage = report.success
              ? lang.text(
                  '已成功匯入跨端遷移包（來源：${report.sourcePlatform ?? 'unknown'}）',
                  'Imported migration package from ${report.sourcePlatform ?? 'unknown'}.',
                  '移行パッケージを取り込みました（元: ${report.sourcePlatform ?? 'unknown'}）。',
                )
              : lang.text(
                  '匯入失敗：${report.error}',
                  'Import failed: ${report.error}',
                  '取り込みに失敗しました: ${report.error}',
                );
        });
      }
    } finally {
      if (tempDir != null && await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
      if (mounted) setState(() => _busy = false);
    }
  }

  String _inspectionSubtitle(AppLanguage lang) {
    final dir = widget.controller.customSyncDirectory;
    if (dir.isEmpty) {
      return lang.text(
        '指定 Syncthing / OneDrive / Google Drive 資料夾以雙端互通',
        'Pick a Syncthing, OneDrive, or Google Drive folder for Android/Windows sync.',
        'Syncthing / OneDrive / Google Drive フォルダを指定して同期します。',
      );
    }
    final statusLabel = switch (_inspection?.status) {
      SyncComparisonStatus.inSync => lang.text('已同步', 'In sync', '同期済み'),
      SyncComparisonStatus.localNewer =>
        lang.text('本機較新', 'Local newer', 'ローカルが新しい'),
      SyncComparisonStatus.remoteNewer =>
        lang.text('目錄有更新', 'Remote newer', '更新あり'),
      SyncComparisonStatus.uninitialized =>
        lang.text('尚未建立快照', 'Ready to initialize', '未初期化'),
      SyncComparisonStatus.directoryUnavailable =>
        lang.text('目錄無法存取', 'Unavailable', 'アクセス不可'),
      _ => lang.text('檢查中…', 'Checking…', '確認中…'),
    };
    return '$statusLabel · $dir';
  }

  @override
  Widget build(BuildContext context) {
    final lang = widget.controller.interfaceLanguage;
    final hasDir = widget.controller.customSyncDirectory.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PreferencesGroup(
          title: lang.text(
            '跨端同步目錄 (Android / Windows)',
            'Cross-Platform Sync Folder',
            'クロスプラットフォーム同期フォルダ',
          ),
          children: [
            PreferencesRow(
              key: const Key('sync_pick_dir_row'),
              leading: const Icon(Icons.folder_shared_outlined),
              title: lang.text('自訂同步目錄', 'Custom Sync Directory', 'カスタム同期フォルダ'),
              subtitle: _inspectionSubtitle(lang),
              onTap: _busy ? null : _chooseDirectory,
            ),
            if (hasDir)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      key: const Key('sync_push_btn'),
                      onPressed: _busy ? null : _pushSync,
                      icon: const Icon(Icons.cloud_upload_outlined, size: 18),
                      label: Text(lang.text('推送至目錄', 'Push to Folder', 'フォルダへ同期')),
                    ),
                    OutlinedButton.icon(
                      key: const Key('sync_pull_btn'),
                      onPressed: _busy ? null : _pullSync,
                      icon: const Icon(Icons.cloud_download_outlined, size: 18),
                      label: Text(lang.text('從目錄拉取', 'Pull from Folder', 'フォルダから取得')),
                    ),
                    TextButton(
                      key: const Key('sync_clear_dir_btn'),
                      onPressed: _busy
                          ? null
                          : () {
                              widget.controller.setCustomSyncDirectory('');
                              setState(() {
                                _inspection = null;
                                _statusMessage = null;
                              });
                            },
                      child: Text(lang.text('清除設定', 'Clear', 'クリア')),
                    ),
                  ],
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        PreferencesGroup(
          title: lang.text('一鍵跨端遷移包', 'One-Click Migration Package', '移行パッケージ'),
          children: [
            PreferencesRow(
              key: const Key('migration_export_row'),
              leading: const Icon(Icons.archive_outlined),
              title: lang.text('匯出遷移包 (.zip)', 'Export Migration ZIP', '移行 ZIP を書き出し'),
              subtitle: lang.text(
                '打包角色檔、記憶、對話與設定並附帶完整性校驗',
                'Bundle profiles, memories, dialogues, and SHA-256 checksums.',
                'キャラ設定・記憶・会話履歴を整合性チェック付きで保存します。',
              ),
              onTap: _busy ? null : _exportMigrationZip,
            ),
            PreferencesRow(
              key: const Key('migration_import_row'),
              leading: const Icon(Icons.unarchive_outlined),
              title: lang.text('匯入遷移包 (.zip)', 'Import Migration ZIP', '移行 ZIP を取り込み'),
              subtitle: lang.text(
                '從 Android 或 Windows 匯出的遷移包一鍵還原',
                'Restore seamlessly from an Android or Windows migration archive.',
                'Android / Windows で書き出した移行包を復元します。',
              ),
              onTap: _busy ? null : _importMigrationZip,
            ),
          ],
        ),
        const SizedBox(height: 16),
        PreferencesGroup(
          title: lang.text('情境主動陪伴與進階選項', 'Proactive Companion & Options', '能動コンパニオンと詳細'),
          children: [
            PreferencesSwitchRow(
              key: const Key('proactive_companion_switch'),
              leading: const Icon(Icons.wb_twilight_rounded),
              title: lang.text('情境主動陪伴', 'Contextual Proactive Companion', '時間帯アンビエント＆声かけ'),
              subtitle: lang.text(
                '依時段柔和過渡舞台光影，並在久違回來時主動問候',
                'Soft time-of-day stage lighting and warm return greetings.',
                '時間帯に応じた光演出と、久しぶりの挨拶を有効にします。',
              ),
              value: widget.controller.proactiveCompanionEnabled,
              onChanged: widget.controller.setProactiveCompanionEnabled,
            ),
            PreferencesExpandableRow(
              leading: const Icon(Icons.tune_rounded),
              title: lang.text('進階同步選項', 'Advanced Sync Options', '詳細な同期設定'),
              subtitle: lang.text(
                '決定是否一併同步生圖相簿檔案',
                'Choose whether to include generated gallery images.',
                '生成ギャラリー画像を同期対象に含めるか設定します。',
              ),
              children: [
                PreferencesSwitchRow(
                  key: const Key('sync_include_images_switch'),
                  title: lang.text(
                    '包含生圖相簿檔案',
                    'Include Generated Images',
                    '生成画像を含める',
                  ),
                  subtitle: lang.text(
                    '檔案體積較大，建議於 Wi-Fi 或區域網同步時開啟',
                    'Larger archive size; recommended on Wi-Fi or local sync.',
                    '容量が大きくなるため Wi-Fi 環境での利用を推奨します。',
                  ),
                  value: widget.controller.syncIncludeGeneratedImages,
                  onChanged: widget.controller.setSyncIncludeGeneratedImages,
                ),
              ],
            ),
          ],
        ),
        if (_statusMessage != null) ...[
          const SizedBox(height: 12),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Text(
              _statusMessage!,
              key: const Key('sync_status_message'),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
