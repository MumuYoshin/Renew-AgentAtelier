import 'package:flutter/material.dart';

import '../../../src/ai_services.dart';
import '../../../src/app_controller.dart';
import '../../../src/app_localization.dart';
import '../../../src/image_generation_settings_page.dart';
import '../../../src/openai_settings_dialog.dart';
import '../../../src/settings_detail_page.dart';
import '../../companion/models/persona_presets.dart';
import '../widgets/preferences_widgets.dart';

/// AI & LLM Service settings group with 2-layer progressive disclosure:
/// - Primary layer: Provider selection (OpenAI-compatible / Gemini) & quick
///   endpoint presets.
/// - Expandable layer: Custom Base URL, model name, API key, translation
///   language, reasoning controls, web agent, multi-slot keys & image gen.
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
  late final TextEditingController _apiKeyController;
  bool _obscureApiKey = true;
  String? _savedNotice;

  @override
  void initState() {
    super.initState();
    _baseUrlController = TextEditingController(
      text: widget.controller.activeLlmBaseUrl,
    );
    _modelController = TextEditingController(
      text: widget.controller.activeLlmModel,
    );
    _apiKeyController = TextEditingController();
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
    _apiKeyController.dispose();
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

  Future<void> _saveCustomEndpoint() async {
    final lang = widget.controller.interfaceLanguage;
    final isGemini = widget.controller.llmProvider == LlmProvider.gemini;
    if (isGemini) {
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
    final keyText = _apiKeyController.text.trim();
    if (keyText.isNotEmpty) {
      if (isGemini) {
        await const SecretStore().writeGeminiKey(keyText);
      } else {
        await const SecretStore().writeOpenAiSlotKeys({
          widget.controller.activeOpenAiSlot: keyText,
        });
      }
      _apiKeyController.clear();
    }
    if (mounted) {
      setState(() {
        _savedNotice = keyText.isNotEmpty
            ? lang.text('已套用端點並安全儲存 API 金鑰', 'Endpoint and API key saved.', 'エンドポイントと API キーを保存しました。')
            : lang.text('已套用端點與模型設定', 'Endpoint settings applied.', 'エンドポイント設定を適用しました。');
      });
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
              title: lang.text('端點、金鑰與進階參數', 'Endpoint, Key & Advanced', 'エンドポイント・APIキー詳細'),
              subtitle: controller.activeLlmModel.isEmpty
                  ? lang.text('尚未指定模型', 'No model selected', 'モデル未設定')
                  : controller.activeLlmModel,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _baseUrlController,
                        onEditingComplete: _saveCustomEndpoint,
                        decoration: const InputDecoration(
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
                          hintText: 'gpt-5-mini',
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        key: const Key('settings_ai_api_key_field'),
                        controller: _apiKeyController,
                        obscureText: _obscureApiKey,
                        onEditingComplete: _saveCustomEndpoint,
                        decoration: InputDecoration(
                          labelText: 'API Key',
                          hintText: lang.text(
                            '留空則保留目前金鑰（僅存於本機安全儲存）',
                            'Leave blank to keep existing key',
                            '空欄の場合は現在のキーを維持します',
                          ),
                          suffixIcon: IconButton(
                            onPressed: () => setState(
                              () => _obscureApiKey = !_obscureApiKey,
                            ),
                            icon: Icon(
                              _obscureApiKey
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              size: 18,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          if (_savedNotice != null)
                            Expanded(
                              child: Text(
                                _savedNotice!,
                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ),
                            )
                          else
                            const Spacer(),
                          FilledButton.tonal(
                            onPressed: _saveCustomEndpoint,
                            child: Text(lang.text('套用設定', 'Apply', '適用')),
                          ),
                        ],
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
                if (controller.modelThinking.hasControl) ...[
                  PreferencesSwitchRow(
                    leading: const Icon(Icons.psychology_outlined),
                    title: lang.text('模型思考', 'Model Reasoning', 'モデルの推論'),
                    subtitle: controller.modelThinking.description(lang),
                    value: controller.modelThinkingEnabled,
                    onChanged: controller.aiEnabled &&
                            controller.modelThinking.canToggle
                        ? controller.setModelThinkingEnabled
                        : (_) {},
                  ),
                  if (controller.activeReasoningEffort != null)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: DropdownButtonFormField<ReasoningEffort>(
                        key: ValueKey(
                          '${controller.activeLlmModel}:${controller.activeReasoningEffort}',
                        ),
                        initialValue: ReasoningEffort.values.firstWhere(
                          (value) =>
                              value.name == controller.activeReasoningEffort,
                        ),
                        decoration: InputDecoration(
                          labelText: lang.text(
                            '思考程度',
                            'Reasoning Effort',
                            '推論の強度',
                          ),
                        ),
                        items: ReasoningEffort.values
                            .where(
                              (effort) => controller.modelThinking.efforts
                                  .contains(effort.name),
                            )
                            .map(
                              (effort) => DropdownMenuItem(
                                value: effort,
                                child: Text(switch (effort) {
                                  ReasoningEffort.minimal =>
                                    lang.text('最低', 'Minimal', '最小'),
                                  ReasoningEffort.low =>
                                    lang.text('低', 'Low', '低'),
                                  ReasoningEffort.medium =>
                                    lang.text('中', 'Medium', '中'),
                                  ReasoningEffort.high =>
                                    lang.text('高', 'High', '高'),
                                }),
                              ),
                            )
                            .toList(),
                        onChanged: (value) {
                          if (value != null) {
                            controller.setModelReasoningEffort(value);
                          }
                        },
                      ),
                    ),
                ],
                PreferencesSwitchRow(
                  leading: const Icon(Icons.travel_explore_rounded),
                  title: lang.text('聯網與工具 Agent', 'Web & Tools Agent', 'ウェブエージェント'),
                  subtitle: lang.text(
                    '允許查詢人物、記憶與聯網搜尋（單次最多十次呼叫）',
                    'Character lookup, memory, and web search tools.',
                    '人物検索・記憶・ウェブ検索ツールを有効にします。',
                  ),
                  value: controller.agentEnabled,
                  onChanged: controller.aiEnabled
                      ? controller.setAgentEnabled
                      : (_) {},
                ),
                PreferencesRow(
                  key: const Key('settings_ai_slots_row'),
                  leading: const Icon(Icons.key_rounded),
                  title: lang.text(
                    '多組 OpenAI 相容金鑰槽位',
                    'OpenAI-Compatible Key Slots',
                    'OpenAI 互換キースロット管理',
                  ),
                  subtitle: lang.text(
                    '管理最多 3 組端點與 API 金鑰槽位並快速切換',
                    'Manage up to 3 endpoint & API key slots.',
                    '最大 3 つの接続先・API キースロットを管理します。',
                  ),
                  onTap: () => pushSettingsPage<void>(
                    context: context,
                    controller: controller,
                    builder: (_) =>
                        OpenAiSettingsDialog(controller: controller),
                  ),
                ),
                PreferencesRow(
                  key: const Key('settings_ai_image_gen_row'),
                  leading: const Icon(Icons.image_outlined),
                  title: lang.text(
                    'AI 圖片生成設定',
                    'Image Generation Settings',
                    'AI 画像生成設定',
                  ),
                  subtitle: controller.imageGeneration.enabled
                      ? controller.imageGeneration.model
                      : lang.text('尚未啟用', 'Disabled', '無効'),
                  onTap: () async {
                    final apiKey =
                        await const SecretStore().readImageGenerationKey();
                    if (!context.mounted) return;
                    await pushSettingsPage<void>(
                      context: context,
                      controller: controller,
                      builder: (_) => ImageGenerationSettingsPage(
                        initialConfig: controller.imageGeneration,
                        initialApiKey: apiKey,
                        language: lang,
                        liquidGlass: controller.liquidGlassChatUi,
                        onSave: (config, key) async {
                          controller.configureImageGeneration(config);
                          await const SecretStore()
                              .writeImageGenerationKey(key);
                        },
                      ),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }
}
