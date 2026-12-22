import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/platform_layout.dart';
import '../../../../core/theme/atelier_semantic_colors.dart';
import '../../../../src/app_controller.dart';
import '../../../../src/app_localization.dart';
import '../../../../src/personality/personality_chart.dart';
import '../../../../src/personality/personality_interpreter.dart';
import '../../../../src/personality/personality_presets.dart';
import '../../../../src/personality/personality_profile.dart';
import '../../../../src/platform_slider.dart';
import '../../widgets/atelier_settings_subpage.dart';
import '../../widgets/preferences_widgets.dart';

/// M3E × GNOME HIG sub-page for multi-dimensional personality radar, presets,
/// motives/rules editing, local scenario testing, and JSON import/export.
class PersonalityEditorSubpage extends StatefulWidget {
  const PersonalityEditorSubpage({
    super.key,
    required this.controller,
    required this.initialConfiguration,
    required this.onSave,
    this.shellModeOverride,
  });

  final AppController controller;
  final PersonalityConfiguration initialConfiguration;
  final Future<void> Function(PersonalityConfiguration) onSave;
  final AtelierShellMode? shellModeOverride;

  @override
  State<PersonalityEditorSubpage> createState() =>
      _PersonalityEditorSubpageState();
}

class _PersonalityEditorSubpageState extends State<PersonalityEditorSubpage> {
  late Map<String, dynamic> _draft;
  late String _savedFingerprint;
  final _scenario = TextEditingController(text: '今天的調合非常順利，你真的很厲害！');
  String _previewEmotion = 'neutral';
  double _previewCloseness = 40;
  String _preset = 'energetic_adventurer';
  String? _error;
  String _status = '已儲存';
  bool _busy = false;
  bool _allowPop = false;
  int _editorVersion = 0;
  Widget? _preview;
  PersonalityChartGroup _chartGroup = PersonalityChartGroup.basic;
  String _selectedParameter = 'independence';

  static const _expressionLabels = {
    'dialogue': '影響對話表達',
    'face': '影響表情偏好',
    'action': '影響動作偏好',
    'voice': '影響語音演出偏好',
  };

  AppLanguage get _lang => widget.controller.interfaceLanguage;

  @override
  void initState() {
    super.initState();
    _draft = _clone(widget.initialConfiguration.toJson());
    _savedFingerprint = jsonEncode(_draft);
  }

  @override
  void dispose() {
    _scenario.dispose();
    super.dispose();
  }

  Map<String, dynamic> _clone(Object value) =>
      Map<String, dynamic>.from(jsonDecode(jsonEncode(value)) as Map);

  List<dynamic> get _profiles => _draft['profiles'] as List<dynamic>;
  Map<String, dynamic> get _profile => _profiles
      .cast<Map<String, dynamic>>()
      .firstWhere((entry) => entry['profileId'] == _draft['activeProfileId']);
  String get _characterId => widget.initialConfiguration.characterId;
  bool get _dirty => jsonEncode(_draft) != _savedFingerprint;
  String get _profileKey => '${_profile['profileId']}:$_editorVersion';

  PersonalityConfiguration _validated() => PersonalityConfiguration.fromJson(
    _draft,
    expectedCharacterId: _characterId,
  );

  void _change(VoidCallback edit) {
    setState(() {
      edit();
      _status = _lang.text('有未儲存的修改', 'Unsaved changes', '未保存の変更あり');
      _error = null;
      _preview = null;
    });
  }

  Future<void> _save() async {
    if (_busy) return;
    try {
      final valid = _validated();
      final now = DateTime.now().toUtc().toIso8601String();
      final configuration = valid.copyWith(
        profiles: [
          for (final profile in valid.profiles)
            profile.copyWith(
              metadata: {
                ...profile.metadata,
                'createdAt': profile.metadata['createdAt'] ?? now,
                'updatedAt': now,
              },
            ),
        ],
      );
      setState(() {
        _busy = true;
        _error = null;
      });
      await widget.onSave(configuration);
      if (!mounted) return;
      setState(() {
        _draft = _clone(configuration.toJson());
        _savedFingerprint = jsonEncode(_draft);
        _editorVersion++;
        _status = _lang.text('已儲存，下次對話生效', 'Saved for next reply', '保存しました');
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _lang.text(
              '人格傾向已儲存，下次對話生效',
              'Personality saved. Applies on next reply.',
              '性格設定を保存しました。次の会話から反映されます。',
            ),
          ),
        ),
      );
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _error = '$error';
          _status = _lang.text('儲存失敗，草稿已保留', 'Save failed; draft kept', '保存失敗（下書き保持）');
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirm(String title, String description) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          scrollable: true,
          title: Text(title),
          content: Text(description),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: Text(_lang.text('取消', 'Cancel', 'キャンセル')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: Text(_lang.text('確認', 'Confirm', '確認')),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _close() async {
    if (_busy) return;
    if (_dirty &&
        !await _confirm(
          _lang.text('放棄未儲存的修改？', 'Discard unsaved changes?', '未保存の変更を破棄しますか？'),
          _lang.text(
            '已儲存的人格將保持原樣，本頁草稿會被捨棄。',
            'Saved personality remains unchanged; current drafts will be lost.',
            '保存済みの性格は維持され、このページの下書きは破棄されます。',
          ),
        )) {
      return;
    }
    if (!mounted) return;
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  void _selectProfile(String id) => _change(() {
    _draft['activeProfileId'] = id;
    _editorVersion++;
  });

  void _showChartGroup(PersonalityChartGroup group) {
    setState(() {
      _chartGroup = group;
      if (PersonalityChartGroup.forParameter(_selectedParameter) != group) {
        _selectedParameter = switch (group) {
          PersonalityChartGroup.axes => 'selfOther',
          PersonalityChartGroup.basic => 'independence',
          PersonalityChartGroup.relationships => 'attachment',
          PersonalityChartGroup.tuning => 'intensity',
        };
      }
    });
  }

  Map<String, dynamic> _chartValues(String key) =>
      _profile[switch (PersonalityChartGroup.forParameter(key)) {
            PersonalityChartGroup.axes => 'baseAxes',
            PersonalityChartGroup.tuning => 'tuning',
            _ => 'traits',
          }]
          as Map<String, dynamic>;

  void _editChart(Map<String, int> changes) {
    if (_busy) return;
    final edits = <String, int>{};
    for (final entry in changes.entries) {
      final values = _chartValues(entry.key);
      if (!values.containsKey(entry.key)) continue;
      final value = entry.value.clamp(
        PersonalityChartGroup.forParameter(entry.key) ==
                PersonalityChartGroup.axes
            ? -100
            : 0,
        100,
      );
      if (values[entry.key] != value) edits[entry.key] = value;
    }
    if (edits.isEmpty) return;
    _change(() {
      for (final entry in edits.entries) {
        _chartValues(entry.key)[entry.key] = entry.value;
      }
      if (edits.length == 1) _selectedParameter = edits.keys.single;
    });
  }

  String _newId() => 'custom_${DateTime.now().microsecondsSinceEpoch}';

  void _newPreset() {
    if (_profiles.length >= 24) {
      setState(() => _error = '最多保存 24 份人格檔案，請先刪除不需要的檔案。');
      return;
    }
    final profile = PersonalityPresets.create(
      _preset,
      _characterId,
      profileId: _newId(),
    );
    _change(() {
      _profiles.add(_clone(profile.toJson()));
      _draft['activeProfileId'] = profile.profileId;
      _editorVersion++;
    });
  }

  void _copyProfile() {
    if (_profiles.length >= 24) {
      setState(() => _error = '最多保存 24 份人格檔案，請先刪除不需要的檔案。');
      return;
    }
    final clone = _clone(_profile);
    clone['profileId'] = _newId();
    final name = '${clone['name']}';
    clone['name'] = '${name.substring(0, name.length.clamp(0, 54))} · 副本';
    clone['presetId'] = null;
    _change(() {
      _profiles.add(clone);
      _draft['activeProfileId'] = clone['profileId'];
      _editorVersion++;
    });
  }

  Future<void> _restore() async {
    if (!await _confirm('還原目前人格的預設值？', '只取代目前檔案的草稿，其他檔案不受影響；儲存後生效。')) {
      return;
    }
    if (!mounted) return;
    final id = _profile['presetId'] as String?;
    final restored = id != null && PersonalityPresets.ids.contains(id)
        ? PersonalityPresets.create(
            id,
            _characterId,
            profileId: _profile['profileId'] as String,
            name: _profile['name'] as String,
          )
        : PersonalityProfile(
            profileId: _profile['profileId'] as String,
            name: _profile['name'] as String,
            characterId: _characterId,
          );
    _change(() {
      _profiles[_profiles.indexOf(_profile)] = _clone(restored.toJson());
      _editorVersion++;
    });
  }

  Future<void> _deleteProfile() async {
    if (_profiles.length <= 1) return;
    if (!await _confirm('刪除目前人格檔案？', '儲存後才會真正刪除，其他人格檔案與存檔不受影響。')) {
      return;
    }
    if (!mounted) return;
    _change(() {
      _profiles.remove(_profile);
      _draft['activeProfileId'] = (_profiles.first as Map)['profileId'];
      _editorVersion++;
    });
  }

  Future<void> _importJson(String source) async {
    try {
      if (source.length > 1024 * 1024) {
        throw const FormatException('人格設定不可超過 1 MB');
      }
      final imported = PersonalityConfiguration.fromJson(
        jsonDecode(source),
        expectedCharacterId: _characterId,
      );
      if (!mounted) return;
      if (!await _confirm('匯入這份人格設定？', '將取代本頁的人格檔案草稿。校驗已通過，儲存後生效。')) {
        return;
      }
      if (!mounted) return;
      _change(() {
        _draft = _clone(imported.toJson());
        _editorVersion++;
      });
    } on Object catch (error) {
      if (mounted) setState(() => _error = '匯入失敗，原草稿已保留：$error');
    }
  }

  Future<void> _pickImport() async {
    try {
      final file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (file == null || !mounted) return;
      if (await file.length() > 1024 * 1024) {
        throw const FormatException('人格設定不可超過 1 MB');
      }
      await _importJson(utf8.decode(await file.readAsBytes()));
    } on Object catch (error) {
      if (mounted) setState(() => _error = '讀取失敗，原草稿已保留：$error');
    }
  }

  Future<void> _pasteImport() async {
    final input = TextEditingController();
    try {
      final value = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          scrollable: true,
          title: const Text('貼上人格 JSON'),
          content: SizedBox(
            width: 520,
            child: TextField(
              key: const ValueKey('personality-json-input'),
              controller: input,
              maxLines: 10,
              decoration: const InputDecoration(
                labelText: '完整設定 JSON',
                border: OutlineInputBorder(),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, input.text),
              child: const Text('校驗並匯入'),
            ),
          ],
        ),
      );
      if (value != null && mounted) await _importJson(value);
    } finally {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      input.dispose();
    }
  }

  Future<void> _export({required bool clipboard}) async {
    try {
      final text = const JsonEncoder.withIndent(
        '  ',
      ).convert(_validated().toJson());
      if (clipboard) {
        await Clipboard.setData(ClipboardData(text: text));
      } else {
        final output = await FilePicker.saveFile(
          fileName: 'personality-$_characterId.json',
          bytes: Uint8List.fromList(utf8.encode(text)),
          mimeType: 'application/json',
        );
        if (output == null) return;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(clipboard ? '人格 JSON 已複製' : '人格 JSON 已匯出')),
        );
      }
    } on Object catch (error) {
      if (mounted) setState(() => _error = '匯出失敗：$error');
    }
  }

  Future<void> _editRule(String kind, {int? index}) async {
    final rules = _profile[kind] as List;
    final initial = index == null
        ? PersonalityRule(id: 'rule_${DateTime.now().microsecondsSinceEpoch}')
        : PersonalityRule.fromJson(rules[index]);
    final result = await pushAtelierSettingsSubpage<PersonalityRule>(
      context: context,
      builder: (_) => _PersonalityRuleSubpage(
        initial: initial,
        leftHanded: widget.controller.leftHandedThumbMode,
        shellModeOverride: widget.shellModeOverride,
      ),
    );
    if (result == null || !mounted) return;
    _change(() {
      if (index == null) {
        rules.add(_clone(result.toJson()));
      } else {
        rules[index] = _clone(result.toJson());
      }
    });
  }

  void _runPreview() {
    try {
      final configuration = _validated();
      final result = PersonalityInterpreter().interpret(
        configuration.activeProfile,
        input: _scenario.text,
        emotion: _previewEmotion,
        closeness: _previewCloseness.round(),
        enabled: true,
      );
      final theme = Theme.of(context);
      setState(() {
        _error = null;
        _preview = Container(
          key: const ValueKey('personality-preview-result'),
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: theme.colorScheme.secondaryContainer.withValues(alpha: 0.38),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '規則試運行結果（本地示意，不呼叫 API）',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Text(result.coreSummary),
              const SizedBox(height: 8),
              Text('使用動機：${result.motives.join('；')}'),
              const SizedBox(height: 8),
              if (result.triggeredRules.isEmpty)
                const Text('沒有觸發額外矛盾規則，使用基礎人格傾向。')
              else
                for (final rule in result.triggeredRules)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${rule.id} · 優先級 ${rule.priority}',
                          style: theme.textTheme.labelLarge,
                        ),
                        Text(
                          '觸發：${result.triggerReasons[rule.id] ?? rule.triggerType}\n'
                          '表面：${rule.surface}\n需求：${rule.hiddenNeed}\n'
                          '反應：${rule.response}\n約束：${rule.constraint}',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
              const Divider(height: 20),
              Text('對話示意', style: theme.textTheme.labelLarge),
              const SizedBox(height: 4),
              Text(result.preview),
              const SizedBox(height: 10),
              Text('演出偏好', style: theme.textTheme.labelLarge),
              const SizedBox(height: 4),
              Text(
                result.preferences.entries
                    .map((entry) => '${entry.key}：${entry.value}')
                    .join('\n'),
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: const Text('查看發送給模型的行為約束'),
                children: [SelectableText(result.prompt)],
              ),
            ],
          ),
        );
      });
    } on Object catch (error) {
      setState(() => _error = '暫時無法試運行：$error');
    }
  }

  Widget _ruleCard(String kind, int index) {
    final semantics = AtelierSemanticColors.of(context);
    final rules = _profile[kind] as List;
    final rule = rules[index] as Map<String, dynamic>;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: semantics.tonalSurface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${rule['id']} · 優先級 ${rule['priority']}',
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              Switch(
                value: rule['enabled'] == true,
                onChanged: _busy
                    ? null
                    : (value) => _change(() => rule['enabled'] = value),
              ),
            ],
          ),
          if ((rule['response'] as String? ?? '').isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              rule['response'] as String,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 6),
          Wrap(
            spacing: 4,
            children: [
              TextButton.icon(
                onPressed: _busy ? null : () => _editRule(kind, index: index),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('編輯'),
              ),
              IconButton(
                tooltip: '上移',
                onPressed: index > 0 && !_busy
                    ? () => _change(() {
                        final old = rules.removeAt(index);
                        rules.insert(index - 1, old);
                      })
                    : null,
                icon: const Icon(Icons.arrow_upward_rounded, size: 18),
              ),
              IconButton(
                tooltip: '下移',
                onPressed: index + 1 < rules.length && !_busy
                    ? () => _change(() {
                        final old = rules.removeAt(index);
                        rules.insert(index + 1, old);
                      })
                    : null,
                icon: const Icon(Icons.arrow_downward_rounded, size: 18),
              ),
              IconButton(
                tooltip: '刪除',
                onPressed: _busy
                    ? null
                    : () => _change(() => rules.removeAt(index)),
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final lang = _lang;
    final presetId = _profile['presetId'] as String?;
    final identity = _profileKey;
    final group = _chartGroup;

    return AtelierSettingsSubpage(
      pageKey: const Key('personality_editor_subpage'),
      title: lang.text('人格傾向與雷達圖', 'Personality Radar & Editor', '性格傾向エディタ'),
      subtitle: _status,
      canPop: !_busy && (!_dirty || _allowPop),
      onBack: _close,
      leftHanded: widget.controller.leftHandedThumbMode,
      shellModeOverride: widget.shellModeOverride,
      maxWidth: 760,
      footerActions: [
        TextButton(
          onPressed: _busy ? null : _close,
          child: Text(lang.text('取消', 'Cancel', 'キャンセル')),
        ),
        FilledButton.icon(
          key: const ValueKey('personality-save'),
          onPressed: _busy ? null : _save,
          icon: _busy
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.save_outlined, size: 18),
          label: Text(
            _busy
                ? lang.text('儲存中…', 'Saving…', '保存中…')
                : lang.text('儲存並使用', 'Save & Use', '保存して使用'),
          ),
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colors.errorContainer,
                borderRadius: BorderRadius.circular(16),
              ),
              child: SelectableText(
                _error!,
                key: const ValueKey('personality-error'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onErrorContainer,
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
          PreferencesGroup(
            title: lang.text('總開關與人格檔案', 'Activation & Profile', '有効化とプロフィール'),
            children: [
              PreferencesSwitchRow(
                key: const ValueKey('personality-enabled'),
                leading: const Icon(Icons.radar_rounded),
                title: lang.text('啟用人格傾向系統', 'Enable Personality System', '性格傾向を有効にする'),
                subtitle: lang.text(
                  '儲存後生效；關閉則沿用原有角色設定',
                  'Takes effect after saving; disable to use default persona.',
                  '保存後に反映されます。オフ時は既定のキャラクター設定を使用します。',
                ),
                value: _draft['enabled'] == true,
                onChanged: _busy
                    ? (_) {}
                    : (value) => _change(() => _draft['enabled'] = value),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DropdownButtonFormField<String>(
                      key: ValueKey('personality-profile-selector-$_editorVersion'),
                      initialValue: _draft['activeProfileId'] as String,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: lang.text('目前人格檔案', 'Active Profile', '現在のプロフィール'),
                        border: const OutlineInputBorder(),
                      ),
                      items: [
                        for (final profile in _profiles)
                          DropdownMenuItem(
                            value: (profile as Map)['profileId'] as String,
                            child: Text(
                              profile['name'] as String,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: _busy
                          ? null
                          : (value) {
                              if (value != null) _selectProfile(value);
                            },
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '${lang.text('來源預設', 'Preset', 'プリセット')}：${PersonalityPresets.names[presetId] ?? lang.text('自訂', 'Custom', 'カスタム')}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          PreferencesGroup(
            title: lang.text('多維度雷達圖', 'Personality Radar Chart', '性格レーダーチャート'),
            description: switch (_selectedParameter) {
              'selfOther' => '負值偏向獨立與個人目標，正值偏向照顧關係與他人。',
              'restraintExpression' => '負值偏向克制與延遲表達，正值偏向外放與主動互動。',
              _ =>
                PersonalityProfile.traitDescriptions[_selectedParameter] ??
                    '拖曳雷達圖節點即可微調表現強度與節奏。',
            },
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: PersonalityChartPanel(
                  key: const ValueKey('personality-live-chart'),
                  editingIdentity: identity,
                  baseAxes: Map<String, int>.from(_profile['baseAxes'] as Map),
                  traits: Map<String, int>.from(_profile['traits'] as Map),
                  tuning: Map<String, int>.from(_profile['tuning'] as Map),
                  group: group,
                  selectedParameter: _selectedParameter,
                  onGroupChanged: _showChartGroup,
                  onSelectParameter: (key) =>
                      setState(() => _selectedParameter = key),
                  onChanged: _busy
                      ? null
                      : (changes) {
                          if (identity == _profileKey && group == _chartGroup) {
                            _editChart(changes);
                          }
                        },
                  maxHeight: 420,
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          PreferencesGroup(
            title: lang.text('進階規則與工具', 'Rules, Testing & Profiles', 'ルール・テスト・管理'),
            children: [
              PreferencesExpandableRow(
                leading: const Icon(Icons.rule_rounded),
                title: lang.text('動機與內在矛盾規則', 'Motives & Behavior Rules', '動機と行動ルール'),
                subtitle: lang.text(
                  '深層動機、矛盾規則、情境規則與表達範圍',
                  'Deep motives, contradiction/situation rules & scope',
                  '深層動機・矛盾ルール・状況ルール・表現範囲',
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextFormField(
                          key: ValueKey('personality-motives-$_profileKey'),
                          initialValue: (_profile['motives'] as List).join('\n'),
                          enabled: !_busy,
                          maxLines: 4,
                          decoration: const InputDecoration(
                            labelText: '深層動機（每行一條）',
                            helperText: '每輪對話最多選取兩條相關動機。',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (text) => _change(
                            () => _profile['motives'] = text
                                .split('\n')
                                .where((line) => line.trim().isNotEmpty)
                                .map((line) => line.trim())
                                .toList(),
                          ),
                        ),
                        const SizedBox(height: 16),
                        for (final kind in ['contradictions', 'situations']) ...[
                          Text(
                            kind == 'contradictions' ? '內在矛盾規則' : '情境行為規則',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          for (var i = 0; i < (_profile[kind] as List).length; i++)
                            _ruleCard(kind, i),
                          Align(
                            alignment: Alignment.centerLeft,
                            child: OutlinedButton.icon(
                              key: ValueKey('personality-add-$kind'),
                              onPressed: _busy ? null : () => _editRule(kind),
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: Text(
                                kind == 'contradictions' ? '新增矛盾規則' : '新增情境規則',
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                        Text(
                          '表達範圍',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        for (final entry in _expressionLabels.entries)
                          SwitchListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(entry.value),
                            value: (_profile['expression'] as Map)[entry.key] == true,
                            onChanged: _busy
                                ? null
                                : (value) => _change(
                                    () => (_profile['expression'] as Map)[entry.key] =
                                        value,
                                  ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              PreferencesExpandableRow(
                leading: const Icon(Icons.science_outlined),
                title: lang.text('情境試運行', 'Local Scenario Test', 'シナリオテスト'),
                subtitle: lang.text(
                  '本地預覽草稿行為，不消耗 API 額度',
                  'Preview draft rules locally without API calls',
                  'API を使わずに下書きルールをローカル検証',
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          key: const ValueKey('personality-scenario'),
                          controller: _scenario,
                          enabled: !_busy,
                          maxLines: 3,
                          decoration: const InputDecoration(
                            labelText: '發生了什麼情境？',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          initialValue: _previewEmotion,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: '模擬目前情緒',
                            border: OutlineInputBorder(),
                          ),
                          items: [
                            for (final emotion in const [
                              'neutral',
                              'happy',
                              'curious',
                              'shy',
                              'sad',
                              'angry',
                              'worried',
                              'excited',
                            ])
                              DropdownMenuItem(value: emotion, child: Text(emotion)),
                          ],
                          onChanged: _busy
                              ? null
                              : (value) => setState(
                                  () => _previewEmotion = value ?? 'neutral',
                                ),
                        ),
                        const SizedBox(height: 12),
                        Text('模擬親近感：${_previewCloseness.round()}'),
                        PlatformSlider(
                          value: _previewCloseness,
                          min: 0,
                          max: 100,
                          divisions: 100,
                          onChanged: _busy
                              ? null
                              : (value) =>
                                  setState(() => _previewCloseness = value),
                        ),
                        const SizedBox(height: 8),
                        FilledButton.tonalIcon(
                          key: const ValueKey('personality-run-preview'),
                          onPressed: _busy ? null : _runPreview,
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: const Text('試運行目前草稿'),
                        ),
                        ?_preview,
                      ],
                    ),
                  ),
                ],
              ),
              PreferencesExpandableRow(
                leading: const Icon(Icons.folder_copy_outlined),
                title: lang.text('檔案管理與 JSON 匯入匯出', 'Profiles & JSON Import/Export', 'プロフィール管理と JSON'),
                subtitle: lang.text(
                  '重新命名、複製、套用內建預設或備份 JSON',
                  'Rename, clone, create from presets, or import/export JSON',
                  '名前変更・複製・プリセット作成・JSON 入出力',
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextFormField(
                          key: ValueKey('personality-$_profileKey-name'),
                          initialValue: _profile['name']?.toString() ?? '',
                          enabled: !_busy,
                          maxLength: 60,
                          decoration: const InputDecoration(
                            labelText: '目前檔案名稱',
                            counterText: '',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (value) =>
                              _change(() => _profile['name'] = value),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          key: ValueKey('personality-description-$_profileKey'),
                          initialValue:
                              (_profile['metadata'] as Map)['description']
                                  as String? ??
                              '',
                          enabled: !_busy,
                          maxLines: 2,
                          maxLength: 500,
                          decoration: const InputDecoration(
                            labelText: '檔案說明',
                            counterText: '',
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (value) => _change(
                            () => (_profile['metadata'] as Map)['description'] =
                                value,
                          ),
                        ),
                        const SizedBox(height: 12),
                        DropdownButtonFormField<String>(
                          key: const ValueKey('personality-preset-selector'),
                          initialValue: _preset,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: '內建預設模板',
                            border: OutlineInputBorder(),
                          ),
                          items: [
                            for (final id in PersonalityPresets.ids)
                              DropdownMenuItem(
                                value: id,
                                child: Text(PersonalityPresets.names[id]!),
                              ),
                          ],
                          onChanged: _busy
                              ? null
                              : (value) =>
                                  setState(() => _preset = value ?? _preset),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              key: const ValueKey('personality-new-preset'),
                              onPressed: _busy ? null : _newPreset,
                              icon: const Icon(Icons.add_rounded, size: 18),
                              label: const Text('以預設新建'),
                            ),
                            OutlinedButton.icon(
                              key: const ValueKey('personality-copy-profile'),
                              onPressed: _busy ? null : _copyProfile,
                              icon: const Icon(Icons.copy_outlined, size: 18),
                              label: const Text('複製目前人格'),
                            ),
                            TextButton(
                              onPressed: _busy ? null : _restore,
                              child: const Text('還原預設值'),
                            ),
                            TextButton(
                              onPressed: _busy || _profiles.length <= 1
                                  ? null
                                  : _deleteProfile,
                              child: const Text('刪除檔案'),
                            ),
                          ],
                        ),
                        const Divider(height: 24),
                        Text(
                          '格式版本：${_draft['schemaVersion']} · 角色：$_characterId',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            OutlinedButton.icon(
                              onPressed: _busy ? null : _pickImport,
                              icon: const Icon(Icons.file_open_outlined, size: 18),
                              label: const Text('匯入 JSON 檔案'),
                            ),
                            OutlinedButton.icon(
                              onPressed: _busy
                                  ? null
                                  : () => _export(clipboard: false),
                              icon: const Icon(Icons.save_alt_rounded, size: 18),
                              label: const Text('匯出 JSON 檔案'),
                            ),
                            TextButton(
                              key: const ValueKey('personality-paste-json'),
                              onPressed: _busy ? null : _pasteImport,
                              child: const Text('貼上 JSON'),
                            ),
                            TextButton(
                              key: const ValueKey('personality-copy-json'),
                              onPressed: _busy
                                  ? null
                                  : () => _export(clipboard: true),
                              child: const Text('複製 JSON'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PersonalityRuleSubpage extends StatefulWidget {
  const _PersonalityRuleSubpage({
    required this.initial,
    required this.leftHanded,
    this.shellModeOverride,
  });

  final PersonalityRule initial;
  final bool leftHanded;
  final AtelierShellMode? shellModeOverride;

  @override
  State<_PersonalityRuleSubpage> createState() =>
      _PersonalityRuleSubpageState();
}

class _PersonalityRuleSubpageState extends State<_PersonalityRuleSubpage> {
  late final Map<String, dynamic> _draft = Map<String, dynamic>.from(
    jsonDecode(jsonEncode(widget.initial.toJson())) as Map,
  );
  String? _error;
  bool _allowPop = false;
  bool _confirming = false;

  bool get _dirty => jsonEncode(_draft) != jsonEncode(widget.initial.toJson());

  Future<void> _close() async {
    if (_confirming) return;
    if (_dirty) {
      _confirming = true;
      final discard = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('放棄未儲存的規則修改？'),
          content: const Text('繼續編輯會保留規則草稿；放棄則返回人格編輯頁。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('繼續編輯'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('放棄修改'),
            ),
          ],
        ),
      );
      _confirming = false;
      if (discard != true || !mounted) return;
    }
    if (!mounted) return;
    setState(() => _allowPop = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.of(context).pop();
    });
  }

  void _save() {
    try {
      final rule = PersonalityRule.fromJson(_draft);
      setState(() => _allowPop = true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.pop(context, rule);
      });
    } on Object catch (error) {
      setState(() => _error = '$error');
    }
  }

  Widget _field(String name, String label, {int lines = 2, bool list = false}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextFormField(
          key: ValueKey('personality-rule-$name'),
          initialValue: list
              ? (_draft[name] as List? ?? []).join('、')
              : _draft[name]?.toString() ?? '',
          maxLines: lines,
          decoration: InputDecoration(
            labelText: label,
            border: const OutlineInputBorder(),
          ),
          onChanged: (value) => setState(
            () => _draft[name] = list
                ? value
                      .split(RegExp(r'[,，、\n]'))
                      .map((v) => v.trim())
                      .where((v) => v.isNotEmpty)
                      .toList()
                : value,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return AtelierSettingsSubpage(
      pageKey: const Key('personality_rule_subpage'),
      title: '編輯人格規則',
      canPop: !_dirty || _allowPop,
      onBack: _close,
      leftHanded: widget.leftHanded,
      shellModeOverride: widget.shellModeOverride,
      footerActions: [
        TextButton(onPressed: _close, child: const Text('取消')),
        FilledButton(onPressed: _save, child: const Text('儲存規則草稿')),
      ],
      body: PreferencesGroup(
        title: '規則條件與反應',
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _field('id', '穩定規則 ID', lines: 1),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('啟用規則'),
                  value: _draft['enabled'] == true,
                  onChanged: (value) =>
                      setState(() => _draft['enabled'] = value),
                ),
                Text('優先級：${_draft['priority']}（同優先級依列表順序）'),
                PlatformSlider(
                  value: (_draft['priority'] as int).toDouble(),
                  min: 0,
                  max: 100,
                  divisions: 100,
                  onChanged: (value) =>
                      setState(() => _draft['priority'] = value.round()),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: _draft['triggerType'] as String,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: '觸發方式',
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final entry in PersonalityRule.triggerLabels.entries)
                      DropdownMenuItem(
                        value: entry.key,
                        child: Text(entry.value),
                      ),
                  ],
                  onChanged: (value) =>
                      setState(() => _draft['triggerType'] = value ?? 'always'),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _draft['emotion'] as String? ?? '',
                  decoration: const InputDecoration(
                    labelText: '僅在此情緒下觸發（選填）',
                    border: OutlineInputBorder(),
                  ),
                  isExpanded: true,
                  items: [
                    const DropdownMenuItem(value: '', child: Text('不限情緒')),
                    for (final emotion in PersonalityRule.emotions)
                      DropdownMenuItem(value: emotion, child: Text(emotion)),
                  ],
                  onChanged: (value) => setState(
                    () => _draft['emotion'] = value == '' ? null : value,
                  ),
                ),
                const SizedBox(height: 12),
                for (final entry in {
                  'minCloseness': '最低親近感 (0-100)',
                  'maxCloseness': '最高親近感 (0-100)',
                }.entries)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: TextFormField(
                      initialValue: _draft[entry.key]?.toString() ?? '',
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: entry.value,
                        helperText: '留空表示不限',
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (value) => setState(
                        () => _draft[entry.key] = value.trim().isEmpty
                            ? null
                            : int.tryParse(value) ?? value,
                      ),
                    ),
                  ),
                _field('keywords', '觸發關鍵詞（頓號、逗號或換行分隔）', list: true),
                _field('situations', '適用情境（可留空）', list: true),
                _field('surface', '表面行為'),
                _field('hiddenNeed', '隱藏需求'),
                _field('response', '行為反應'),
                _field('constraint', '約束條件'),
                if (_error != null)
                  Text(
                    _error!,
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
