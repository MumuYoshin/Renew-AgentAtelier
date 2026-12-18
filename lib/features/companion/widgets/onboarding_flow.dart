import 'package:flutter/material.dart';

import '../../../core/theme/atelier_semantic_colors.dart';
import '../../../src/app_localization.dart';
import '../models/persona_presets.dart';

/// Result returned when the user completes or skips the 3-step onboarding flow.
@immutable
class OnboardingResult {
  const OnboardingResult({
    required this.endpointPreset,
    required this.apiKey,
    required this.baseUrl,
    required this.modelName,
    required this.personaPresetId,
    required this.personaNote,
    this.importedCharacterLabel,
  });

  final LlmEndpointPreset endpointPreset;
  final String apiKey;
  final String baseUrl;
  final String modelName;
  final String personaPresetId;
  final String personaNote;
  final String? importedCharacterLabel;
}

/// Three-step first-launch onboarding following GNOME HIG progressive
/// disclosure:
/// 1. Import Character (single portrait / expression folder / Live2D / Spine)
/// 2. Connect AI (OpenAI-compatible or Gemini with curated endpoint presets)
/// 3. Pick Persona (one-line note + curated personality presets)
class CompanionOnboardingFlow extends StatefulWidget {
  const CompanionOnboardingFlow({
    super.key,
    required this.language,
    required this.onComplete,
    this.onPickSingleImage,
    this.onPickExpressionFolder,
    this.onPickModelArchive,
    this.initialApiKey = '',
    this.initialPersonaPresetId = 'gentle_listener',
    this.initialPersonaNote = '',
  });

  final AppLanguage language;
  final ValueChanged<OnboardingResult> onComplete;
  final Future<String?> Function()? onPickSingleImage;
  final Future<String?> Function()? onPickExpressionFolder;
  final Future<String?> Function()? onPickModelArchive;
  final String initialApiKey;
  final String initialPersonaPresetId;
  final String initialPersonaNote;

  @override
  State<CompanionOnboardingFlow> createState() =>
      _CompanionOnboardingFlowState();
}

class _CompanionOnboardingFlowState extends State<CompanionOnboardingFlow> {
  int _step = 0;
  String? _importedLabel;
  bool _importing = false;

  late LlmEndpointPreset _endpoint = kLlmEndpointPresets.first;
  late final TextEditingController _apiKeyController;
  late final TextEditingController _baseUrlController;
  late final TextEditingController _modelController;
  late final TextEditingController _personaNoteController;
  bool _obscureApiKey = true;
  bool _showEndpointAdvanced = false;
  late String _selectedPersonaId;

  @override
  void initState() {
    super.initState();
    _apiKeyController = TextEditingController(text: widget.initialApiKey);
    _baseUrlController = TextEditingController(text: _endpoint.baseUrl);
    _modelController = TextEditingController(text: _endpoint.defaultModel);
    _personaNoteController = TextEditingController(
      text: widget.initialPersonaNote,
    );
    _selectedPersonaId = widget.initialPersonaPresetId;
  }

  @override
  void dispose() {
    _apiKeyController.dispose();
    _baseUrlController.dispose();
    _modelController.dispose();
    _personaNoteController.dispose();
    super.dispose();
  }

  Future<void> _runImport(Future<String?> Function()? action) async {
    if (action == null || _importing) return;
    setState(() => _importing = true);
    try {
      final label = await action();
      if (mounted && label != null && label.isNotEmpty) {
        setState(() => _importedLabel = label);
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  void _selectEndpoint(LlmEndpointPreset preset) {
    setState(() {
      _endpoint = preset;
      _baseUrlController.text = preset.baseUrl;
      _modelController.text = preset.defaultModel;
    });
  }

  void _finish() {
    widget.onComplete(
      OnboardingResult(
        endpointPreset: _endpoint,
        apiKey: _apiKeyController.text.trim(),
        baseUrl: _baseUrlController.text.trim(),
        modelName: _modelController.text.trim(),
        personaPresetId: _selectedPersonaId,
        personaNote: _personaNoteController.text.trim(),
        importedCharacterLabel: _importedLabel,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantics = AtelierSemanticColors.of(context);
    final lang = widget.language;
    final isWide = MediaQuery.sizeOf(context).width >= 760;

    final stepTitles = [
      lang.text('匯入角色', 'Import Character', 'キャラクター読込'),
      lang.text('連接 AI 服務', 'Connect AI', 'AI 接続'),
      lang.text('選擇性格預設', 'Choose Persona', '性格プリセット'),
    ];

    final body = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Step progress pills
        Row(
          children: [
            for (int i = 0; i < 3; i++) ...[
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 220),
                  height: 4,
                  decoration: BoxDecoration(
                    color: i <= _step
                        ? theme.colorScheme.primary
                        : theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              if (i < 2) const SizedBox(width: 8),
            ],
          ],
        ),
        const SizedBox(height: 18),
        Text(
          '${_step + 1} / 3 · ${stepTitles[_step]}',
          key: const Key('onboarding_step_header'),
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.primary,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.only(top: 6, bottom: 16),
            child: switch (_step) {
              0 => _buildStep1Import(theme, semantics, lang),
              1 => _buildStep2ApiKey(theme, semantics, lang),
              _ => _buildStep3Persona(theme, semantics, lang),
            },
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            if (_step > 0)
              TextButton(
                key: const Key('onboarding_back_btn'),
                onPressed: () => setState(() => _step--),
                child: Text(lang.text('上一步', 'Back', '戻る')),
              )
            else
              TextButton(
                key: const Key('onboarding_skip_btn'),
                onPressed: _finish,
                child: Text(lang.text('稍後設定', 'Skip for now', 'あとで設定')),
              ),
            const Spacer(),
            if (_step < 2)
              FilledButton(
                key: const Key('onboarding_next_btn'),
                onPressed: () => setState(() => _step++),
                child: Text(lang.text('下一步', 'Continue', '次へ')),
              )
            else
              FilledButton.icon(
                key: const Key('onboarding_finish_btn'),
                onPressed: _finish,
                icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                label: Text(lang.text('開始陪伴', 'Start Chatting', '会話を始める')),
              ),
          ],
        ),
      ],
    );

    return Scaffold(
      backgroundColor: semantics.tonalSurface,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: isWide ? 560 : double.infinity,
              maxHeight: isWide ? 640 : double.infinity,
            ),
            child: Padding(
              padding: EdgeInsets.all(isWide ? 28 : 20),
              child: isWide
                  ? Material(
                      color: semantics.tonalCard,
                      borderRadius: BorderRadius.circular(28),
                      child: Padding(
                        padding: const EdgeInsets.all(28),
                        child: body,
                      ),
                    )
                  : body,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStep1Import(
    ThemeData theme,
    AtelierSemanticColors semantics,
    AppLanguage lang,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          lang.text(
            '挑一張立繪即可開聊',
            'Pick a portrait to start right away',
            '立ち絵1枚ですぐに会話できます',
          ),
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          lang.text(
            '支援單張圖片立繪、多表情差分資料夾，或 Live2D / Spine 資源包。',
            'Supports a single portrait image, expression folders, or Live2D / Spine archives.',
            '単体画像、表情差分フォルダ、または Live2D / Spine パッケージに対応します。',
          ),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 20),
        if (_importedLabel != null)
          Container(
            margin: const EdgeInsets.only(bottom: 14),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: theme.colorScheme.primaryContainer.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.check_circle_rounded,
                  color: theme.colorScheme.primary,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    lang.text(
                      '已載入：$_importedLabel',
                      'Imported: $_importedLabel',
                      '読み込み済み：$_importedLabel',
                    ),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        _ImportOptionTile(
          key: const Key('onboarding_import_single_image'),
          icon: Icons.image_outlined,
          title: lang.text('單張圖片立繪', 'Single Portrait Image', '立ち絵画像（1枚）'),
          subtitle: lang.text(
            '零門檻，自動啟用呼吸微動態與觸碰回饋',
            'Zero setup with idle breathing and touch physics.',
            '自動で呼吸モーションとタッチ反応が付きます。',
          ),
          surface: semantics.tonalElevated,
          onTap: _importing ? null : () => _runImport(widget.onPickSingleImage),
        ),
        const SizedBox(height: 10),
        _ImportOptionTile(
          key: const Key('onboarding_import_folder'),
          icon: Icons.collections_outlined,
          title: lang.text(
            '多表情差分資料夾',
            'Multi-Expression Folder',
            '表情差分フォルダ',
          ),
          subtitle: lang.text(
            '對話時依情緒自動無縫切換差分表情',
            'Cross-fade expressions automatically by mood.',
            '会話の感情に合わせて表情を自動で切り替えます。',
          ),
          surface: semantics.tonalElevated,
          onTap: _importing
              ? null
              : () => _runImport(widget.onPickExpressionFolder),
        ),
        const SizedBox(height: 10),
        _ImportOptionTile(
          key: const Key('onboarding_import_archive'),
          icon: Icons.archive_outlined,
          title: lang.text(
            'Live2D / Spine 資源包 (ZIP)',
            'Live2D / Spine Archive (ZIP)',
            'Live2D / Spine パッケージ (ZIP)',
          ),
          subtitle: lang.text(
            '完整保留原生動作與語意映射能力',
            'Full native motion and semantic action mapping.',
            'ネイティブモーションと意味マッピングに対応します。',
          ),
          surface: semantics.tonalElevated,
          onTap: _importing
              ? null
              : () => _runImport(widget.onPickModelArchive),
        ),
      ],
    );
  }

  Widget _buildStep2ApiKey(
    ThemeData theme,
    AtelierSemanticColors semantics,
    AppLanguage lang,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          lang.text(
            '填入 API Key',
            'Connect your AI provider',
            'API キーを入力',
          ),
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          lang.text(
            '選擇常用服務預設，填入 API Key 即可開始對話；進階端點可隨時微調。',
            'Pick a preset endpoint and enter your key. Advanced fields stay tucked away.',
            'プリセットを選んでキーを入力するだけです。詳細設定は後から変更できます。',
          ),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final preset in kLlmEndpointPresets)
              ChoiceChip(
                key: Key('onboarding_endpoint_${preset.id}'),
                label: Text(preset.label),
                selected: _endpoint.id == preset.id,
                onSelected: (_) => _selectEndpoint(preset),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          decoration: BoxDecoration(
            color: semantics.tonalElevated,
            borderRadius: BorderRadius.circular(18),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: TextField(
            key: const Key('onboarding_api_key_field'),
            controller: _apiKeyController,
            obscureText: _obscureApiKey,
            decoration: InputDecoration(
              labelText: 'API Key',
              hintText: _endpoint.isGemini ? 'AIza…' : 'sk-…',
              border: InputBorder.none,
              suffixIcon: IconButton(
                onPressed: () =>
                    setState(() => _obscureApiKey = !_obscureApiKey),
                icon: Icon(
                  _obscureApiKey
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 18,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () =>
              setState(() => _showEndpointAdvanced = !_showEndpointAdvanced),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            child: Row(
              children: [
                Text(
                  lang.text(
                    '進階端點與模型名稱',
                    'Advanced endpoint & model',
                    'エンドポイントとモデル詳細',
                  ),
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                const Spacer(),
                Icon(
                  _showEndpointAdvanced
                      ? Icons.expand_less_rounded
                      : Icons.expand_more_rounded,
                  size: 20,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
        if (_showEndpointAdvanced) ...[
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: semantics.tonalElevated,
              borderRadius: BorderRadius.circular(18),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: TextField(
              controller: _baseUrlController,
              decoration: InputDecoration(
                labelText: 'Base URL',
                border: InputBorder.none,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Container(
            decoration: BoxDecoration(
              color: semantics.tonalElevated,
              borderRadius: BorderRadius.circular(18),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
            child: TextField(
              controller: _modelController,
              decoration: InputDecoration(
                labelText: lang.text('模型名稱', 'Model', 'モデル名'),
                border: InputBorder.none,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildStep3Persona(
    ThemeData theme,
    AtelierSemanticColors semantics,
    AppLanguage lang,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          lang.text(
            '選擇陪伴性格',
            'Choose a companion style',
            'キャラクターの雰囲気を選ぶ',
          ),
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 8),
        Text(
          lang.text(
            '先選一個喜歡的預設，或補上一句話人設；細緻人格雷達圖之後在設定裡隨時可調。',
            'Pick a curated preset and optional one-line note. Fine-grained traits stay in Settings.',
            'プリセットと一言メモで準備完了。細かい性格設定は設定画面でいつでも調整できます。',
          ),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 16),
        for (final preset in kCompanionPersonaPresets) ...[
          _PersonaPresetCard(
            key: Key('onboarding_persona_${preset.id}'),
            preset: preset,
            language: lang,
            selected: _selectedPersonaId == preset.id,
            surface: semantics.tonalElevated,
            onTap: () => setState(() => _selectedPersonaId = preset.id),
          ),
          const SizedBox(height: 8),
        ],
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: semantics.tonalElevated,
            borderRadius: BorderRadius.circular(18),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          child: TextField(
            key: const Key('onboarding_persona_note_field'),
            controller: _personaNoteController,
            maxLines: 2,
            minLines: 1,
            decoration: InputDecoration(
              labelText: lang.text(
                '一句話人設（選填）',
                'One-line persona note (optional)',
                '一言キャラクター設定（任意）',
              ),
              hintText: lang.text(
                '例如：喜歡深夜泡茶聊天的鍊金術師',
                'e.g. A cozy night-owl tea enthusiast',
                '例：深夜にお茶を淹れてくれる話し相手',
              ),
              border: InputBorder.none,
            ),
          ),
        ),
      ],
    );
  }
}

class _ImportOptionTile extends StatelessWidget {
  const _ImportOptionTile({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.surface,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color surface;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: surface,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: theme.colorScheme.primaryContainer,
                child: Icon(
                  icon,
                  color: theme.colorScheme.onPrimaryContainer,
                  size: 20,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PersonaPresetCard extends StatelessWidget {
  const _PersonaPresetCard({
    super.key,
    required this.preset,
    required this.language,
    required this.selected,
    required this.surface,
    required this.onTap,
  });

  final CompanionPersonaPreset preset;
  final AppLanguage language;
  final bool selected;
  final Color surface;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: selected
          ? theme.colorScheme.primaryContainer.withValues(alpha: 0.72)
          : surface,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Icon(
                preset.icon,
                size: 20,
                color: selected
                    ? theme.colorScheme.onPrimaryContainer
                    : theme.colorScheme.primary,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      preset.title(language),
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      preset.summary(language),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (selected)
                Icon(
                  Icons.check_circle_rounded,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
