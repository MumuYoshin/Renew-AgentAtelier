import 'package:flutter/material.dart';

import '../../../src/app_controller.dart';
import '../../../src/app_localization.dart';
import '../../companion/models/persona_presets.dart';
import '../widgets/preferences_widgets.dart';

/// AI & LLM Service settings group with 2-layer progressive disclosure:
/// - Primary layer: Provider selection (OpenAI-compatible / Gemini) & quick
///   endpoint presets.
/// - Expandable layer: Custom Base URL, model name, and translation language.
class AiServiceSettingsGroup extends StatefulWidget {
  const AiServiceSettingsGroup({
    super.key,
    required this.controller,
    this.onOpenFullLegacySettings,
  });

  final AppController controller;
  final VoidCallback? onOpenFullLegacySettings;

  @override
  State<AiServiceSettingsGroup> createState() => _AiServiceSettingsGroupState();
}

class _AiServiceSettingsGroupState extends State<AiServiceSettingsGroup> {
  late final TextEditingController _baseUrlController;
  late final TextEditingController _modelController;

  @override
  void initState() {
    super.initState();
    _baseUrlController = TextEditingController(
      text: widget.controller.activeLlmBaseUrl,
    );
    _modelController = TextEditingController(
      text: widget.controller.activeLlmModel,
    );
  }

  @override
  void didUpdateWidget(AiServiceSettingsGroup oldWidget) {
    super.didUpdateWidget(oldWidget);
    final url = widget.controller.activeLlmBaseUrl;
    final model = widget.controller.activeLlmModel;
    if (_baseUrlController.text != url) _baseUrlController.text = url;
    if (_modelController.text != model) _modelController.text = model;
  }

  @override
  void dispose() {
    _baseUrlController.dispose();
    _modelController.dispose();
    super.dispose();
  }

  void _applyPreset(LlmEndpointPreset preset) {
    _baseUrlController.text = preset.baseUrl;
    _modelController.text = preset.defaultModel;
    if (preset.isGemini) {
      widget.controller.configureGemini(
        enabled: true,
        baseUrl: preset.baseUrl,
        model: preset.defaultModel,
      );
    } else {
      widget.controller.configureAi(
        enabled: true,
        baseUrl: preset.baseUrl,
        model: preset.defaultModel,
      );
    }
  }

  void _saveCustomEndpoint() {
    if (widget.controller.llmProvider == LlmProvider.gemini) {
      widget.controller.configureGemini(
        enabled: true,
        baseUrl: _baseUrlController.text,
        model: _modelController.text,
      );
    } else {
      widget.controller.configureAi(
        enabled: true,
        baseUrl: _baseUrlController.text,
        model: _modelController.text,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final lang = controller.interfaceLanguage;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PreferencesGroup(
          title: lang.text('AI 對話引擎', 'AI Conversation Engine', 'AI 会話エンジン'),
          description: lang.text(
            '支援 OpenAI 相容端點與 Google Gemini，內建常見服務一鍵預設。',
            'Supports OpenAI-compatible endpoints and Google Gemini.',
            'OpenAI 互換 API と Google Gemini に対応しています。',
          ),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    lang.text('服務類型', 'Provider', 'プロバイダ'),
                    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 10),
                  SegmentedButton<LlmProvider>(
                    segments: const [
                      ButtonSegment(
                        value: LlmProvider.openAiCompatible,
                        label: Text('OpenAI API'),
                      ),
                      ButtonSegment(
                        value: LlmProvider.gemini,
                        label: Text('Gemini'),
                      ),
                    ],
                    selected: {controller.llmProvider},
                    onSelectionChanged: (values) {
                      controller.setLlmProvider(values.first);
                    },
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    lang.text('常用端點預設', 'Quick Endpoint Presets', 'クイックプリセット'),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final preset in kLlmEndpointPresets)
                        ActionChip(
                          label: Text(preset.label),
                          onPressed: () => _applyPreset(preset),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            PreferencesExpandableRow(
              key: const Key('settings_ai_advanced_expander'),
              leading: const Icon(Icons.settings_ethernet_rounded),
              title: lang.text('端點與進階參數', 'Endpoint & Advanced', 'エンドポイント詳細'),
              subtitle: controller.activeLlmModel.isEmpty
                  ? lang.text('尚未指定模型', 'No model selected', 'モデル未設定')
                  : controller.activeLlmModel,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(
                    children: [
                      TextField(
                        controller: _baseUrlController,
                        onEditingComplete: _saveCustomEndpoint,
                        decoration: InputDecoration(
                          labelText: 'Base URL',
                          hintText: 'https://api.openai.com/v1',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _modelController,
                        onEditingComplete: _saveCustomEndpoint,
                        decoration: InputDecoration(
                          labelText: lang.text('模型名稱', 'Model', 'モデル名'),
                          hintText: 'gpt-4o-mini',
                        ),
                      ),
                      const SizedBox(height: 10),
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton.tonal(
                          onPressed: _saveCustomEndpoint,
                          child: Text(lang.text('套用端點', 'Apply', '適用')),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        lang.text('字幕翻譯語言', 'Subtitle Translation', '字幕翻訳'),
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final option in TranslationLanguage.values)
                            ChoiceChip(
                              label: Text(option.label(lang)),
                              selected:
                                  controller.translationLanguage == option,
                              onSelected: (_) => controller.configureLanguages(
                                interface: controller.interfaceLanguage,
                                narrator: controller.narratorLanguage,
                                characterReply:
                                    controller.characterReplyLanguage,
                                translation: option,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (widget.onOpenFullLegacySettings != null)
                  PreferencesRow(
                    leading: const Icon(Icons.key_rounded),
                    title: lang.text(
                      'API 金鑰槽位與備份管理',
                      'API Key Slots & Backup',
                      'API キー管理とバックアップ',
                    ),
                    subtitle: lang.text(
                      '管理多組 API 金鑰與進階推理設定',
                      'Manage key slots and reasoning parameters.',
                      '複数スロットと詳細設定を開きます。',
                    ),
                    onTap: widget.onOpenFullLegacySettings,
                  ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}
