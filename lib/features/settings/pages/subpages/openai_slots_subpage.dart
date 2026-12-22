import 'package:flutter/material.dart';

import '../../../../app/platform_layout.dart';
import '../../../../src/ai_services.dart';
import '../../../../src/app_controller.dart';
import '../../../../src/app_localization.dart';
import '../../../../src/openai_configuration_slots.dart';
import '../../widgets/atelier_settings_subpage.dart';
import '../../widgets/preferences_widgets.dart';

/// M3E × GNOME HIG sub-page for managing up to 3 OpenAI-compatible API slots.
class OpenAiSlotsSubpage extends StatefulWidget {
  const OpenAiSlotsSubpage({
    super.key,
    required this.controller,
    this.shellModeOverride,
  });

  final AppController controller;
  final AtelierShellMode? shellModeOverride;

  @override
  State<OpenAiSlotsSubpage> createState() => _OpenAiSlotsSubpageState();
}

class _OpenAiSlotsSubpageState extends State<OpenAiSlotsSubpage> {
  late final OpenAiConfigurationSlots _slots;
  late final List<TextEditingController> _urls;
  late final List<TextEditingController> _models;
  final _keys = List.generate(
    OpenAiConfigurationSlots.count,
    (_) => TextEditingController(),
  );
  final _clearKeys = List.filled(OpenAiConfigurationSlots.count, false);
  final _edited = List.filled(OpenAiConfigurationSlots.count, false);
  late bool _enabled;
  bool _obscureKey = true;
  bool _saving = false;
  String? _error;

  AppLanguage get _lang => widget.controller.interfaceLanguage;

  @override
  void initState() {
    super.initState();
    _slots = widget.controller.openAiConfigurations;
    _urls = List.generate(
      OpenAiConfigurationSlots.count,
      (i) => TextEditingController(
        text: _slots.entries[i]?['baseUrl'] ?? 'https://api.openai.com/v1',
      ),
    );
    _models = List.generate(
      OpenAiConfigurationSlots.count,
      (i) => TextEditingController(text: _slots.entries[i]?['model'] ?? ''),
    );
    _enabled =
        widget.controller.aiEnabled &&
        widget.controller.llmProvider == LlmProvider.openAiCompatible;
  }

  @override
  void dispose() {
    for (final c in [..._urls, ..._models, ..._keys]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final draft = _slots.copy();
    for (var i = 0; i < OpenAiConfigurationSlots.count; i++) {
      if (i != draft.active && draft.entries[i] == null && !_edited[i]) {
        continue;
      }
      final url = _urls[i].text.trim();
      final model = _models[i].text.trim();
      final parsed = Uri.tryParse(url);
      if (parsed == null ||
          !['https', 'http'].contains(parsed.scheme) ||
          parsed.host.isEmpty ||
          model.isEmpty) {
        setState(() {
          _slots.active = i;
          _error = _lang.text(
            '請填寫有效的 HTTP(S) 位址與模型名稱。',
            'Enter a valid HTTP(S) URL and model name.',
            '有効な HTTP(S) URL とモデル名を入力してください。',
          );
        });
        return;
      }
      draft.entries[i] = {'baseUrl': url, 'model': model};
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await const SecretStore().writeOpenAiSlotKeys({
        for (var i = 0; i < OpenAiConfigurationSlots.count; i++)
          if (_keys[i].text.trim().isNotEmpty || _clearKeys[i])
            i: _keys[i].text.trim(),
      });
      widget.controller.saveOpenAiConfigurations(draft, enabled: _enabled);
      if (mounted) {
        setState(() => _saving = false);
        Navigator.of(context).pop();
      }
    } on Object {
      // Do not log text fields or storage errors that could contain a key.
      if (mounted) {
        setState(() {
          _saving = false;
          _error = _lang.text(
            '設定儲存失敗，請重試。',
            'Could not save the configuration. Please retry.',
            '設定を保存できませんでした。もう一度お試しください。',
          );
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lang = _lang;
    final index = _slots.active;

    return AtelierSettingsSubpage(
      pageKey: const Key('openai_slots_subpage'),
      title: lang.text(
        'OpenAI 相容金鑰槽位',
        'OpenAI-Compatible Key Slots',
        'OpenAI 互換キースロット',
      ),
      subtitle: lang.text(
        '管理最多 3 組端點與金鑰，切換保留草稿',
        'Manage up to 3 endpoint & key slots; switching keeps drafts',
        '最大 3 つの接続先とキーを管理（切替時は下書きを保持）',
      ),
      canPop: !_saving,
      leftHanded: widget.controller.leftHandedThumbMode,
      shellModeOverride: widget.shellModeOverride,
      footerActions: [
        TextButton(
          key: const Key('openai_slots_clear_key_btn'),
          onPressed: _saving
              ? null
              : () => setState(() {
                  _keys[index].clear();
                  _clearKeys[index] = true;
                }),
          child: Text(lang.text('清除此槽位 Key', 'Clear slot key', 'このキーを削除')),
        ),
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).maybePop(),
          child: Text(lang.text('取消', 'Cancel', 'キャンセル')),
        ),
        FilledButton.icon(
          key: const Key('openai_slots_save_btn'),
          onPressed: _saving ? null : _save,
          icon: _saving
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.check_rounded, size: 18),
          label: Text(
            _saving
                ? lang.text('儲存中…', 'Saving…', '保存中…')
                : lang.text('儲存並套用', 'Save & Apply', '保存して適用'),
          ),
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PreferencesGroup(
            title: lang.text('槽位與啟用狀態', 'Slot & Activation', 'スロットと有効化'),
            description: lang.text(
              '最多保存 3 組配置。切換槽位會保留目前編輯草稿，按下儲存後啟用所選槽位。',
              'Store up to 3 slots. Switching preserves drafts; saving activates the selected slot.',
              '最大 3 つの設定を保存できます。保存時に選択中のスロットを有効にします。',
            ),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<int>(
                    segments: [
                      for (var i = 0; i < OpenAiConfigurationSlots.count; i++)
                        ButtonSegment<int>(
                          value: i,
                          label: Text(
                            lang.text('槽位 ${i + 1}', 'Slot ${i + 1}', '設定 ${i + 1}'),
                            key: ValueKey('openai-slot-$i'),
                          ),
                        ),
                    ],
                    selected: {index},
                    onSelectionChanged: _saving
                        ? null
                        : (selection) => setState(() {
                            _slots.active = selection.first;
                            _error = null;
                          }),
                  ),
                ),
              ),
              PreferencesSwitchRow(
                leading: const Icon(Icons.auto_awesome_outlined),
                title: lang.text('啟用真實 AI 對話', 'Enable AI Chat', 'AI 会話を有効にする'),
                subtitle: lang.text(
                  '儲存後以 OpenAI 相容介面進行對話',
                  'Use OpenAI-compatible API after saving',
                  '保存後に OpenAI 互換 API を使用します',
                ),
                value: _enabled,
                onChanged: _saving
                    ? (_) {}
                    : (value) => setState(() => _enabled = value),
              ),
            ],
          ),
          const SizedBox(height: 18),
          PreferencesGroup(
            title: lang.text(
              '槽位 ${index + 1} 連線參數',
              'Slot ${index + 1} Connection',
              '設定 ${index + 1} の接続情報',
            ),
            description: lang.text(
              '使用 /chat/completions 與 SSE 串流。各槽位金鑰獨立儲存在系統安全儲存區，不隨備份匯出。',
              'Uses /chat/completions with SSE streaming. Keys stay in secure storage and are excluded from backups.',
              '/chat/completions と SSE ストリーミングを使用します。各キーは安全に個別保存され、バックアップには含まれません。',
            ),
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      key: ValueKey('openai-url-$index'),
                      controller: _urls[index],
                      enabled: !_saving,
                      keyboardType: TextInputType.url,
                      onChanged: (_) => _edited[index] = true,
                      decoration: const InputDecoration(
                        labelText: 'Base URL',
                        hintText: 'https://api.openai.com/v1',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      key: ValueKey('openai-model-$index'),
                      controller: _models[index],
                      enabled: !_saving,
                      onChanged: (_) => _edited[index] = true,
                      decoration: InputDecoration(
                        labelText: lang.text('模型名稱', 'Model name', 'モデル名'),
                        hintText: 'gpt-4o-mini',
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      key: ValueKey('openai-key-$index'),
                      controller: _keys[index],
                      enabled: !_saving,
                      obscureText: _obscureKey,
                      enableSuggestions: false,
                      autocorrect: false,
                      onChanged: (value) {
                        if (value.trim().isNotEmpty && _clearKeys[index]) {
                          setState(() => _clearKeys[index] = false);
                        }
                      },
                      decoration: InputDecoration(
                        labelText: 'API Key',
                        hintText: lang.text(
                          '留空保留此槽位的 Key',
                          'Leave blank to keep this slot’s key',
                          '空欄でこの設定のキーを保持',
                        ),
                        helperText: _clearKeys[index]
                            ? lang.text(
                                '儲存時將清除此槽位的 Key',
                                'This slot’s key will be cleared on Save',
                                '保存時にこの設定のキーを削除します',
                              )
                            : null,
                        helperMaxLines: 2,
                        border: const OutlineInputBorder(),
                        suffixIcon: IconButton(
                          tooltip: _obscureKey
                              ? lang.text('顯示 Key', 'Show key', 'キーを表示')
                              : lang.text('隱藏 Key', 'Hide key', 'キーを隠す'),
                          onPressed: _saving
                              ? null
                              : () => setState(
                                  () => _obscureKey = !_obscureKey,
                                ),
                          icon: Icon(
                            _obscureKey
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_error != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: theme.colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.error_outline_rounded,
                    color: theme.colorScheme.onErrorContainer,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _error!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onErrorContainer,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
