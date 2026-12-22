import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/platform_layout.dart';
import '../../../../src/app_identity.dart';
import '../../../../src/app_localization.dart';
import '../../../../src/update/update_dialog.dart';
import '../../../../src/update/update_models.dart';
import '../../../../src/update/update_runtime.dart';
import '../../../../src/update/update_service.dart';
import '../../widgets/atelier_settings_subpage.dart';
import '../../widgets/preferences_widgets.dart';

/// M3E × GNOME HIG sub-page for About, Version Info & Self-Hosted Update Center.
class UpdateCenterSubpage extends StatefulWidget {
  const UpdateCenterSubpage({
    super.key,
    required this.language,
    this.runtime,
    this.leftHanded = false,
    this.launchExternal,
    this.shellModeOverride,
  });

  final UpdateRuntime? runtime;
  final AppLanguage language;
  final bool leftHanded;
  final UpdateExternalLauncher? launchExternal;
  final AtelierShellMode? shellModeOverride;

  @override
  State<UpdateCenterSubpage> createState() => _UpdateCenterSubpageState();
}

class _UpdateCenterSubpageState extends State<UpdateCenterSubpage> {
  UpdatePreferences? _preferences;
  bool _loadingPreferences = true;
  bool _savingPreferences = false;
  bool _clearingCache = false;
  String? _localMessage;

  AppLanguage get _lang => widget.language;
  String _t(String zh, String en, String ja) => _lang.text(zh, en, ja);

  @override
  void initState() {
    super.initState();
    if (widget.runtime != null) {
      unawaited(_loadPreferences());
    } else {
      _loadingPreferences = false;
    }
  }

  @override
  void didUpdateWidget(UpdateCenterSubpage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.runtime, widget.runtime)) {
      _preferences = null;
      _loadingPreferences = widget.runtime != null;
      if (widget.runtime != null) {
        unawaited(_loadPreferences());
      }
    }
  }

  Future<void> _loadPreferences() async {
    final runtime = widget.runtime;
    if (runtime == null) return;
    final value = await runtime.preferences();
    if (!mounted) return;
    setState(() {
      _preferences = value;
      _loadingPreferences = false;
    });
  }

  Future<void> _setAutoCheck(bool value) async {
    final runtime = widget.runtime;
    final current = _preferences;
    if (runtime == null || current == null || _savingPreferences) return;
    setState(() {
      _savingPreferences = true;
      _preferences = current.copyWith(autoCheck: value);
    });
    try {
      await runtime.setAutoCheck(value);
    } on Object {
      if (mounted) {
        setState(() {
          _preferences = current;
          _localMessage = _t(
            '儲存更新設定失敗',
            'Could not save update settings',
            '更新設定を保存できませんでした',
          );
        });
      }
    } finally {
      if (mounted) setState(() => _savingPreferences = false);
    }
  }

  Future<void> _setSource(UpdateSourcePreference? value) async {
    final runtime = widget.runtime;
    final current = _preferences;
    if (runtime == null ||
        value == null ||
        current == null ||
        _savingPreferences) {
      return;
    }
    setState(() {
      _savingPreferences = true;
      _preferences = current.copyWith(sourcePreference: value);
    });
    try {
      await runtime.setSourcePreference(value);
    } on Object {
      if (mounted) {
        setState(() {
          _preferences = current;
          _localMessage = _t(
            '儲存更新來源失敗',
            'Could not save the update source',
            '更新元を保存できませんでした',
          );
        });
      }
    } finally {
      if (mounted) setState(() => _savingPreferences = false);
    }
  }

  Future<void> _checkNow() async {
    final runtime = widget.runtime;
    if (runtime == null) return;
    setState(() => _localMessage = null);
    final result = await runtime.check(
      trigger: UpdateCheckTrigger.manual,
      manual: true,
    );
    if (!mounted) return;
    if (result.status == UpdateCheckStatus.failed) return;
    setState(() {
      _localMessage = switch (result.status) {
        UpdateCheckStatus.updateAvailable || UpdateCheckStatus.suppressed =>
          _t('發現可用更新', 'An update is available', '更新があります'),
        UpdateCheckStatus.upToDate => _t(
          '目前已是最新版本',
          'You are up to date',
          '最新バージョンです',
        ),
        UpdateCheckStatus.disabled => _t(
          '自動更新未配置',
          'Updates are not configured',
          '自動更新は未設定です',
        ),
        UpdateCheckStatus.throttled => _t(
          '剛剛檢查過，請稍後再試',
          'Checked recently. Try again later.',
          '直前に確認済みです。後でもう一度お試しください。',
        ),
        UpdateCheckStatus.failed => '',
      };
    });
  }

  Future<void> _clearCache() async {
    final runtime = widget.runtime;
    if (runtime == null || _clearingCache || runtime.busy) return;
    setState(() {
      _clearingCache = true;
      _localMessage = null;
    });
    try {
      await runtime.clearCache();
      if (mounted) {
        setState(() {
          _localMessage = _t(
            '更新快取已清理',
            'Update cache cleared',
            '更新キャッシュを削除しました',
          );
        });
      }
    } on Object {
      if (mounted) {
        setState(() {
          _localMessage = _t(
            '無法清理更新快取',
            'Could not clear the update cache',
            '更新キャッシュを削除できませんでした',
          );
        });
      }
    } finally {
      if (mounted) setState(() => _clearingCache = false);
    }
  }

  Future<void> _openGithub() async {
    final uri = widget.runtime?.plan?.manifest.notes.githubUrl;
    if (uri == null) return;
    final launcher = widget.launchExternal;
    var opened = false;
    try {
      opened =
          await (launcher?.call(uri) ??
              launchUrl(uri, mode: LaunchMode.externalApplication));
    } on Object {
      opened = false;
    }
    if (!mounted || opened) return;
    setState(() {
      _localMessage = _t(
        '無法開啟瀏覽器，請稍後重試',
        'Could not open the browser. Try again later.',
        'ブラウザーを開けませんでした。後でもう一度お試しください。',
      );
    });
  }

  Widget _buildBody(BuildContext context) {
    final runtime = widget.runtime;
    if (runtime == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PreferencesGroup(
            title: _t('關於應用程式', 'About', 'アプリ情報'),
            children: [
              PreferencesRow(
                leading: const Icon(Icons.auto_awesome_outlined),
                title: appDisplayName,
                subtitle: _t('版本 2.0.0', 'Version 2.0.0', 'バージョン 2.0.0'),
              ),
              PreferencesRow(
                leading: const Icon(Icons.system_update_alt_rounded),
                title: _t('自動更新狀態', 'Auto Update', '自動アップデート'),
                subtitle: _t(
                  '此平台或建置未啟用內建自動更新器',
                  'Built-in updater is not active on this build.',
                  'このビルドでは自動アップデーターは無効です。',
                ),
              ),
            ],
          ),
        ],
      );
    }

    final theme = Theme.of(context);
    final manifest = runtime.plan?.manifest;
    final installed = runtime.installed;
    final currentChannel =
        installed?.channel ??
        (runtime.buildConfig.enabled ? runtime.buildConfig.channel : '—');
    final currentSnapshot =
        installed?.resourceSnapshotId ??
        _t('內建資源', 'Bundled resources', '内蔵リソース');
    final plan = runtime.plan;
    final resourceOnly = plan?.resource != null && plan?.apk == null;
    final canInstall = plan?.apk != null && !runtime.busy;
    final preferences = _preferences;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PreferencesGroup(
          title: _t('版本資訊', 'Version', 'バージョン情報'),
          children: [
            PreferencesRow(
              leading: const Icon(Icons.auto_awesome_outlined),
              title: appDisplayName,
              subtitle:
                  '${_t('目前版本', 'Current', '現在')} ${runtime.currentVersion} · ${_t('頻道', 'Channel', 'チャンネル')} $currentChannel',
            ),
            PreferencesRow(
              leading: const Icon(Icons.layers_outlined),
              title: _t('內部建置與資源快照', 'Build & Resource Snapshot', '内部ビルド・リソース'),
              subtitle:
                  'Build ${installed?.nativeBuild.toString() ?? '—'} · $currentSnapshot',
            ),
            PreferencesRow(
              leading: const Icon(Icons.new_releases_outlined),
              title: _t('最新版本', 'Latest Version', '最新バージョン'),
              subtitle:
                  '${manifest?.displayVersion ?? '—'} · ${updateOriginLabel(runtime.origin, _lang)}',
            ),
            if (plan != null)
              PreferencesRow(
                leading: const Icon(Icons.download_outlined),
                title: _t('預計下載大小', 'Estimated Download', 'ダウンロードサイズ'),
                subtitle:
                    '${formatUpdateBytes(plan.apk?.downloadSize ?? 0)}'
                    '${plan.resource == null ? '' : _t(' + 按需資源', ' + missing resources', ' + 不足リソース')}',
              ),
            if ((runtime.notes ?? '').trim().isNotEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  runtime.notes!.trim(),
                  style: theme.textTheme.bodySmall,
                ),
              ),
          ],
        ),
        const SizedBox(height: 18),
        PreferencesGroup(
          title: _t('檢查設定', 'Check Preferences', '確認設定'),
          children: [
            PreferencesSwitchRow(
              key: const ValueKey('update-auto-check'),
              leading: const Icon(Icons.schedule_rounded),
              title: _t('自動檢查更新', 'Check Automatically', '自動的に確認'),
              subtitle: _t(
                '啟動與恢復前景時依頻率自動檢查',
                'Check on startup and when returning to foreground.',
                '起動時とアプリ復帰時に確認します。',
              ),
              value: preferences?.autoCheck ?? true,
              onChanged: _loadingPreferences || _savingPreferences
                  ? (_) {}
                  : _setAutoCheck,
            ),
            PreferencesRow(
              leading: const Icon(Icons.cloud_download_outlined),
              title: _t('更新來源', 'Update Source', '更新元'),
              subtitle: _t(
                '自動模式優先使用 Gitee，失敗時切換備用來源',
                'Automatic prefers Gitee and falls back when unavailable.',
                '自動では Gitee を優先し、失敗時に別の取得元へ切り替えます。',
              ),
              trailing: DropdownButton<UpdateSourcePreference>(
                key: const ValueKey('update-source-preference'),
                underline: const SizedBox.shrink(),
                value:
                    preferences?.sourcePreference ??
                    UpdateSourcePreference.automatic,
                onChanged: _loadingPreferences || _savingPreferences
                    ? null
                    : _setSource,
                items: [
                  DropdownMenuItem(
                    value: UpdateSourcePreference.automatic,
                    child: Text(_t('自動', 'Auto', '自動')),
                  ),
                  const DropdownMenuItem(
                    value: UpdateSourcePreference.gitee,
                    child: Text('Gitee'),
                  ),
                  const DropdownMenuItem(
                    value: UpdateSourcePreference.github,
                    child: Text('GitHub'),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        PreferencesGroup(
          title: _t('更新操作與狀態', 'Actions & Status', '操作とステータス'),
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        key: const ValueKey('update-center-start'),
                        onPressed:
                            !runtime.busy &&
                                (plan?.hasUpdate ?? false) &&
                                runtime.phase !=
                                    UpdateRuntimePhase.resourcesReady
                            ? () => runtime.startUpdate()
                            : null,
                        icon: const Icon(
                          Icons.system_update_alt_rounded,
                          size: 18,
                        ),
                        label: Text(_t('立即更新', 'Update now', '今すぐ更新')),
                      ),
                      FilledButton.tonalIcon(
                        key: const ValueKey('update-check-now'),
                        onPressed: runtime.busy ? null : _checkNow,
                        icon: const Icon(Icons.refresh_rounded, size: 18),
                        label: Text(_t('檢查更新', 'Check now', '更新を確認')),
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey('update-center-full-package'),
                        onPressed: canInstall
                            ? () => runtime.startUpdate(fullPackage: true)
                            : null,
                        icon: const Icon(
                          Icons.download_for_offline_outlined,
                          size: 18,
                        ),
                        label: Text(_t('完整更新', 'Full update', '完全版で更新')),
                      ),
                      TextButton.icon(
                        key: const ValueKey('update-center-github'),
                        onPressed: plan?.manifest.notes.githubUrl == null
                            ? null
                            : _openGithub,
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                        label: const Text('GitHub'),
                      ),
                      TextButton.icon(
                        key: const ValueKey('update-clear-cache'),
                        onPressed: runtime.busy || _clearingCache
                            ? null
                            : _clearCache,
                        icon: const Icon(
                          Icons.cleaning_services_outlined,
                          size: 18,
                        ),
                        label: Text(_t('清理下載快取', 'Clear cache', 'キャッシュ削除')),
                      ),
                    ],
                  ),
                  if (runtime.phase == UpdateRuntimePhase.downloading) ...[
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        key: const ValueKey('update-center-cancel'),
                        onPressed: runtime.cancelDownload,
                        icon: const Icon(Icons.close_rounded, size: 18),
                        label: Text(
                          _t('取消下載', 'Cancel download', 'ダウンロードを中止'),
                        ),
                      ),
                    ),
                  ],
                  if (runtime.phase ==
                      UpdateRuntimePhase.permissionRequired) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          key: const ValueKey('update-center-permission'),
                          onPressed: runtime.busy
                              ? null
                              : runtime.openInstallPermissionSettings,
                          icon: const Icon(Icons.settings_outlined, size: 18),
                          label: Text(
                            _t('允許安裝', 'Allow installation', 'インストールを許可'),
                          ),
                        ),
                        FilledButton.icon(
                          key: const ValueKey('update-center-continue'),
                          onPressed: runtime.busy
                              ? null
                              : runtime.continueInstall,
                          icon: const Icon(
                            Icons.install_mobile_rounded,
                            size: 18,
                          ),
                          label: Text(
                            _t('繼續安裝', 'Continue install', 'インストールを続行'),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (runtime.phase == UpdateRuntimePhase.installerOpened) ...[
                    const SizedBox(height: 10),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton.icon(
                        key: const ValueKey('update-center-reopen-installer'),
                        onPressed: runtime.busy
                            ? null
                            : runtime.continueInstall,
                        icon: const Icon(
                          Icons.install_mobile_rounded,
                          size: 18,
                        ),
                        label: Text(
                          _t('繼續安裝', 'Continue install', 'インストールを続行'),
                        ),
                      ),
                    ),
                  ],
                  if (resourceOnly) ...[
                    const SizedBox(height: 12),
                    Text(
                      _t(
                        '資源更新無需安裝 APK，校驗後於下次啟動生效。',
                        'Resource updates apply on next launch without APK installation.',
                        'リソース更新は APK なしで次回起動時に適用されます。',
                      ),
                      key: const ValueKey('update-resource-ready-notice'),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                  const SizedBox(height: 14),
                  UpdateRuntimeStatus(runtime: runtime, language: _lang),
                  if (runtime.readyApkPath != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _t(
                        '已保留通過校驗的安裝包，可繼續安裝。',
                        'The verified installer is kept and can be installed later.',
                        '検証済みの APK は保持されています。',
                      ),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                  if (_localMessage != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _localMessage!,
                      key: const ValueKey('update-center-message'),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.primary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                  if (preferences?.lastSuccessfulCheckAt case final last?) ...[
                    const SizedBox(height: 8),
                    Text(
                      '${_t('上次成功檢查', 'Last check', '前回の確認')}: '
                      '${MaterialLocalizations.of(context).formatCompactDate(last.toLocal())} '
                      '${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(last.toLocal()))}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final runtime = widget.runtime;
    final content = runtime == null
        ? _buildBody(context)
        : AnimatedBuilder(
            animation: runtime,
            builder: (context, _) => _buildBody(context),
          );

    return AtelierSettingsSubpage(
      pageKey: const Key('update_center_subpage'),
      title: _t('關於與版本中心', 'About & Updates', 'バージョン情報・更新'),
      subtitle: appDisplayName,
      leftHanded: widget.leftHanded,
      shellModeOverride: widget.shellModeOverride,
      body: content,
    );
  }
}
