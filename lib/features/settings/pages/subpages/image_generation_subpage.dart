import 'package:flutter/material.dart';

import '../../../../app/platform_layout.dart';
import '../../../../src/app_localization.dart';
import '../../../../src/image_generation_config.dart';
import '../../widgets/atelier_settings_subpage.dart';
import '../../widgets/preferences_widgets.dart';

/// M3E × GNOME HIG sub-page for image generation API & output settings.
class ImageGenerationSubpage extends StatefulWidget {
  const ImageGenerationSubpage({
    super.key,
    required this.initialConfig,
    required this.initialApiKey,
    required this.onSave,
    this.language = AppLanguage.chinese,
    this.leftHanded = false,
    this.shellModeOverride,
  });

  final ImageGenerationConfig initialConfig;
  final String initialApiKey;
  final Future<void> Function(ImageGenerationConfig config, String apiKey)
      onSave;
  final AppLanguage language;
  final bool leftHanded;
  final AtelierShellMode? shellModeOverride;

  @override
  State<ImageGenerationSubpage> createState() => _ImageGenerationSubpageState();
}

class _ImageGenerationSubpageState extends State<ImageGenerationSubpage> {
  late final TextEditingController _baseUrl;
  late final TextEditingController _model;
  late final TextEditingController _apiKey;
  late final TextEditingController _width;
  late final TextEditingController _height;
  late final TextEditingController _aspectRatio;
  late final TextEditingController _endpointPath;
  late final TextEditingController _statusEndpointTemplate;
  late final TextEditingController _pollIntervalSeconds;
  late final TextEditingController _maxPollAttempts;
  late ImageGenerationProtocol _protocol;
  late String _outputFormat;
  late bool _enabled;
  bool _obscureKey = true;
  bool _saving = false;
  String? _error;

  String _t(String zh, String en, String ja) => widget.language.text(zh, en, ja);

  @override
  void initState() {
    super.initState();
    final config = widget.initialConfig;
    _enabled = config.enabled;
    _protocol = config.protocol;
    _outputFormat = _normalizedFormat(config.outputFormat);
    _baseUrl = TextEditingController(text: config.baseUrl);
    _model = TextEditingController(text: config.model);
    _apiKey = TextEditingController(text: widget.initialApiKey);
    _width = TextEditingController(text: '${config.width}');
    _height = TextEditingController(text: '${config.height}');
    _aspectRatio = TextEditingController(text: config.aspectRatio);
    _endpointPath = TextEditingController(text: config.endpointPath);
    _statusEndpointTemplate = TextEditingController(
      text: config.statusEndpointTemplate,
    );
    _pollIntervalSeconds = TextEditingController(
      text: '${config.pollIntervalSeconds}',
    );
    _maxPollAttempts = TextEditingController(text: '${config.maxPollAttempts}');
    _baseUrl.addListener(_refreshProtocolPreview);
    _model.addListener(_refreshProtocolPreview);
    _endpointPath.addListener(_refreshProtocolPreview);
  }

  @override
  void dispose() {
    _baseUrl.removeListener(_refreshProtocolPreview);
    _model.removeListener(_refreshProtocolPreview);
    _endpointPath.removeListener(_refreshProtocolPreview);
    for (final c in [
      _baseUrl,
      _model,
      _apiKey,
      _width,
      _height,
      _aspectRatio,
      _endpointPath,
      _statusEndpointTemplate,
      _pollIntervalSeconds,
      _maxPollAttempts,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  void _refreshProtocolPreview() {
    if (mounted && _protocol == ImageGenerationProtocol.auto) {
      setState(() {});
    }
  }

  String _normalizedFormat(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized == 'jpeg') return 'jpg';
    return const {'png', 'jpg', 'webp', 'gif', 'avif'}.contains(normalized)
        ? normalized
        : 'png';
  }

  ImageGenerationConfig _draftConfig() => ImageGenerationConfig(
    enabled: _enabled,
    baseUrl: _baseUrl.text.trim(),
    model: _model.text.trim(),
    protocol: _protocol,
    width: int.tryParse(_width.text.trim()) ?? 0,
    height: int.tryParse(_height.text.trim()) ?? 0,
    aspectRatio: _aspectRatio.text.trim(),
    outputFormat: _outputFormat,
    endpointPath: _endpointPath.text.trim(),
    statusEndpointTemplate: _statusEndpointTemplate.text.trim(),
    pollIntervalSeconds: int.tryParse(_pollIntervalSeconds.text.trim()) ?? 0,
    maxPollAttempts: int.tryParse(_maxPollAttempts.text.trim()) ?? 0,
  );

  String _validationMessage(String token) => switch (token) {
    'invalid_base_url' => _t(
      '請輸入完整的介面位址。',
      'Enter a complete endpoint URL.',
      '完全なエンドポイント URL を入力してください。',
    ),
    'https_required' => _t(
      '公網介面必須使用 HTTPS；HTTP 僅允許 localhost。',
      'Public endpoints must use HTTPS; HTTP is allowed only for localhost.',
      '公開エンドポイントは HTTPS 必須です。HTTP は localhost のみ使用できます。',
    ),
    'url_contains_credentials' => _t(
      '請移除位址中的使用者名稱、密碼或 Key/Token 參數，並將金鑰填寫在 API Key 欄位中。',
      'Remove credentials and key/token parameters from the URL; use the API Key field.',
      'URL の認証情報と key/token を削除し、API Key 欄に入力してください。',
    ),
    'invalid_dimensions' => _t(
      '寬度與高度必須是 64 至 8192 之間的整數。',
      'Width and height must be integers from 64 to 8192.',
      '幅と高さは 64〜8192 の整数にしてください。',
    ),
    'invalid_aspect_ratio' => _t(
      '畫面比例格式應類似 1:1、16:9 或 9:16。',
      'Use an aspect ratio such as 1:1, 16:9, or 9:16.',
      '比率は 1:1、16:9、9:16 のように入力してください。',
    ),
    'unsupported_output_format' => _t(
      '請選擇受支援的圖片格式。',
      'Choose a supported image format.',
      '対応している画像形式を選んでください。',
    ),
    'invalid_polling' => _t(
      '輪詢間隔應為 1 至 60 秒，最大次數應為 1 至 600。',
      'Polling must use an interval of 1–60 seconds and 1–600 attempts.',
      'ポーリング間隔は 1〜60 秒、最大回数は 1〜600 にしてください。',
    ),
    _ => _t('設定無效。', 'The configuration is invalid.', '設定が正しくありません。'),
  };

  Future<void> _save() async {
    final config = _draftConfig();
    final validationError = config.validationError;
    if (validationError != null) {
      setState(() => _error = _validationMessage(validationError));
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave(config, _apiKey.text.trim());
      if (!mounted) return;
      final popped = await Navigator.of(context).maybePop();
      if (mounted && !popped) setState(() => _saving = false);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = _t(
          '儲存失敗：$error',
          'Could not save: $error',
          '保存できませんでした：$error',
        );
      });
    }
  }

  ImageGenerationProtocol get _previewProtocol =>
      _draftConfig().resolvedProtocol;

  String _protocolLabel(ImageGenerationProtocol protocol) => switch (protocol) {
    ImageGenerationProtocol.auto => _t('自動識別', 'Auto detect', '自動判別'),
    ImageGenerationProtocol.openAiImages => 'OpenAI Images API',
    ImageGenerationProtocol.openAiResponses => 'OpenAI Responses API',
    ImageGenerationProtocol.gemini => 'Google Gemini',
    ImageGenerationProtocol.syncJson => _t(
      '通用同步 JSON',
      'Generic synchronous JSON',
      '汎用同期 JSON',
    ),
    ImageGenerationProtocol.asyncTask => _t(
      '通用非同步任務',
      'Generic asynchronous task',
      '汎用非同期タスク',
    ),
    ImageGenerationProtocol.comfyUi => 'ComfyUI',
  };

  String _submissionEndpoint({String? openAiTarget}) {
    final baseText = _baseUrl.text.trim();
    final base = Uri.tryParse(baseText);
    if (base == null) return baseText;
    final configured = _endpointPath.text.trim();
    if (configured.isNotEmpty) {
      final endpoint = Uri.tryParse(configured);
      if (endpoint == null || endpoint.hasScheme) return configured;
      return base
          .replace(
            path: '${base.path.replaceAll(RegExp(r'/+$'), '')}/',
            query: '',
            fragment: '',
          )
          .resolveUri(endpoint)
          .toString();
    }
    if (openAiTarget == null) return baseText;
    final path = base.path.replaceAll(RegExp(r'/+$'), '');
    final known = RegExp(
      r'/(?:images/generations|responses|chat/completions)$',
    );
    if (path.endsWith('/$openAiTarget')) {
      return base.replace(path: path).toString();
    }
    if (known.hasMatch(path)) {
      return base
          .replace(path: path.replaceFirst(known, '/$openAiTarget'))
          .toString();
    }
    return base
        .replace(
          path: path.isEmpty ? '/v1/$openAiTarget' : '$path/$openAiTarget',
        )
        .toString();
  }

  String _endpointSummary() {
    final base = _baseUrl.text.trim().replaceFirst(RegExp(r'/+$'), '');
    final protocol = _previewProtocol;
    final configuredEndpoint = _endpointPath.text.trim();
    if (_protocol == ImageGenerationProtocol.auto &&
        protocol == ImageGenerationProtocol.auto) {
      final endpoint = _submissionEndpoint();
      return _t(
        '實際提交位址：$endpoint。未知服務不會自動補全路徑；若填寫的是 API 基礎位址，請改填完整生圖端點，或手動選擇 OpenAI Images API。',
        'Actual submit URL: $endpoint. Unknown services keep this exact path. Enter the full generation endpoint or select OpenAI Images API if needed.',
        '実際の送信先：$endpoint。未知のサービスではパスを補完しません。必要に応じて完全な URL を入力するかプロトコルを選択してください。',
      );
    }
    if (configuredEndpoint.isNotEmpty) {
      final endpoint = _submissionEndpoint();
      return _t(
        '實際提交位址：$endpoint。非同步任務優先使用回應中的狀態位址，再使用下方狀態模板。',
        'Actual submit URL: $endpoint. Asynchronous tasks prefer a status URL from the response, then the status template below.',
        '実際の送信先：$endpoint。非同期タスクは応答内の状態 URL を優先し、次に状態テンプレートを使用します。',
      );
    }
    return switch (protocol) {
      ImageGenerationProtocol.openAiImages => _submissionEndpoint(
        openAiTarget: 'images/generations',
      ),
      ImageGenerationProtocol.openAiResponses => _submissionEndpoint(
        openAiTarget: 'responses',
      ),
      ImageGenerationProtocol.gemini => _t(
        '使用 Gemini generateContent 端點；完整端點也可直接填寫於上方。',
        'Uses the Gemini generateContent endpoint; a complete endpoint may also be entered above.',
        'Gemini generateContent エンドポイントを使用します。完全な URL も上欄に入力できます。',
      ),
      ImageGenerationProtocol.comfyUi => '$base/prompt → /history → /view',
      ImageGenerationProtocol.asyncTask => _t(
        '提交至上方位址，再依回傳的任務 ID 有限輪詢。結果未明時不會自動重複提交。',
        'Submits to the URL above, then polls a returned task ID for a limited time.',
        '上記 URL に送信し、返されたタスク ID を有限回ポーリングします。',
      ),
      ImageGenerationProtocol.syncJson => _t(
        '提交至上方位址，並從同一次 JSON 回應讀取 URL 或 Base64 圖片。',
        'Submits to the URL above and reads a URL or Base64 image from the same JSON response.',
        '上記 URL に送信し、同じ JSON 応答から URL または Base64 画像を読み取ります。',
      ),
      ImageGenerationProtocol.auto => '',
    };
  }

  Widget _field({
    required Key key,
    required TextEditingController controller,
    required String label,
    String? hint,
    String? helper,
    String? suffixText,
    Widget? suffixIcon,
    TextInputType? keyboardType,
    bool obscureText = false,
    bool enableSuggestions = true,
    bool autocorrect = true,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: TextField(
      key: key,
      controller: controller,
      enabled: !_saving,
      keyboardType: keyboardType,
      obscureText: obscureText,
      enableSuggestions: enableSuggestions,
      autocorrect: autocorrect,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: helper,
        helperMaxLines: 3,
        suffixText: suffixText,
        suffixIcon: suffixIcon,
        border: const OutlineInputBorder(),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return AtelierSettingsSubpage(
      pageKey: const Key('image_generation_subpage'),
      title: _t('AI 圖片生成設定', 'Image Generation', 'AI 画像生成設定'),
      subtitle: _t(
        '管理生圖端點、協定、尺寸與輸出格式',
        'Configure endpoint, protocol, dimensions, and output format',
        'エンドポイント・プロトコル・出力サイズを設定',
      ),
      canPop: !_saving,
      leftHanded: widget.leftHanded,
      shellModeOverride: widget.shellModeOverride,
      footerActions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).maybePop(),
          child: Text(_t('取消', 'Cancel', 'キャンセル')),
        ),
        FilledButton.icon(
          key: const ValueKey('image-generation-settings-save'),
          onPressed: _saving ? null : _save,
          icon: _saving
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.save_outlined, size: 18),
          label: Text(
            _saving
                ? _t('儲存中…', 'Saving…', '保存中…')
                : _t('儲存', 'Save', '保存'),
          ),
        ),
      ],
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PreferencesGroup(
            title: _t('啟用狀態', 'Status', 'ステータス'),
            children: [
              PreferencesSwitchRow(
                key: const ValueKey('image-generation-enabled'),
                leading: const Icon(Icons.image_outlined),
                title: _t('啟用主對話生圖', 'Enable Chat Image Generation', 'チャット画像生成を有効にする'),
                subtitle: _t(
                  '僅在識別到明確生圖請求時才會呼叫此介面',
                  'Called only when an explicit image request is detected.',
                  '明確な画像生成依頼を検出した場合のみ呼び出します。',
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
            title: _t('連線與協定', 'Connection & Protocol', '接続とプロトコル'),
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _field(
                      key: const ValueKey('image-generation-base-url'),
                      controller: _baseUrl,
                      label: _t('介面位址', 'Endpoint URL', 'エンドポイント URL'),
                      hint: 'https://api.openai.com/v1',
                      keyboardType: TextInputType.url,
                    ),
                    _field(
                      key: const ValueKey('image-generation-api-key'),
                      controller: _apiKey,
                      label: 'API Key',
                      obscureText: _obscureKey,
                      enableSuggestions: false,
                      autocorrect: false,
                      suffixIcon: IconButton(
                        key: const ValueKey('image-generation-key-visibility'),
                        tooltip: _obscureKey
                            ? _t('顯示 Key', 'Show key', 'キーを表示')
                            : _t('隱藏 Key', 'Hide key', 'キーを隠す'),
                        onPressed: _saving
                            ? null
                            : () => setState(() => _obscureKey = !_obscureKey),
                        icon: Icon(
                          _obscureKey
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                      ),
                      helper: _t(
                        '獨立儲存在系統安全儲存區中。清空後儲存將刪除已儲存的生圖 Key。',
                        'Stored independently in secure storage. Save an empty value to delete the key.',
                        'システムの安全なストレージに個別保存します。空欄で保存するとキーを削除します。',
                      ),
                    ),
                    _field(
                      key: const ValueKey('image-generation-model'),
                      controller: _model,
                      label: _t('模型', 'Model', 'モデル'),
                      hint: 'gpt-image-1',
                    ),
                    DropdownButtonFormField<ImageGenerationProtocol>(
                      key: const ValueKey('image-generation-protocol'),
                      initialValue: _protocol,
                      isExpanded: true,
                      decoration: InputDecoration(
                        labelText: _t('協定格式', 'Protocol', 'プロトコル'),
                        border: const OutlineInputBorder(),
                      ),
                      items: [
                        for (final protocol in ImageGenerationProtocol.values)
                          DropdownMenuItem(
                            value: protocol,
                            child: Text(_protocolLabel(protocol)),
                          ),
                      ],
                      onChanged: _saving
                          ? null
                          : (value) {
                              if (value != null) {
                                setState(() => _protocol = value);
                              }
                            },
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colors.primaryContainer.withValues(alpha: 0.35),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.route_outlined,
                            size: 18,
                            color: colors.primary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _protocol == ImageGenerationProtocol.auto
                                      ? _t(
                                          '目前識別：${_protocolLabel(_previewProtocol)}',
                                          'Detected: ${_protocolLabel(_previewProtocol)}',
                                          '現在の判別：${_protocolLabel(_previewProtocol)}',
                                        )
                                      : _protocolLabel(_protocol),
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  _endpointSummary(),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              PreferencesExpandableRow(
                key: const ValueKey('image-generation-endpoint-advanced'),
                leading: const Icon(Icons.tune_rounded),
                title: _t('端點與輪詢（進階）', 'Endpoints & Polling', 'エンドポイントとポーリング'),
                subtitle: _t(
                  '留空時依所選協定使用安全預設值',
                  'Leave blank to use safe protocol defaults',
                  '空欄の場合は安全な既定値を使用します',
                ),
                initiallyExpanded:
                    _endpointPath.text.trim().isNotEmpty ||
                    _statusEndpointTemplate.text.trim().isNotEmpty,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _field(
                          key: const ValueKey('image-generation-endpoint-path'),
                          controller: _endpointPath,
                          label: _t('提交端點路徑', 'Submit endpoint path', '送信エンドポイントパス'),
                          hint: '/v1/images/generations',
                          helper: _t(
                            '可填相對路徑或完整 HTTPS 位址，留空由協定自動補全。',
                            'Relative path or complete HTTPS URL. Leave blank for defaults.',
                            '相対パスまたは完全な HTTPS URL。空欄なら既定値を使用します。',
                          ),
                        ),
                        _field(
                          key: const ValueKey(
                            'image-generation-status-endpoint',
                          ),
                          controller: _statusEndpointTemplate,
                          label: _t(
                            '任務狀態端點模板',
                            'Task status endpoint template',
                            'タスク状態 URL テンプレート',
                          ),
                          hint: '/v1/tasks/{task_id}',
                          helper: _t(
                            '非同步介面可用 {task_id} 佔位符；回應自帶 status_url 或 Location 時優先使用。',
                            'Use {task_id} for async tasks. Returned status_url or Location takes priority.',
                            '非同期タスク ID は {task_id} を使用。応答の status_url / Location を優先します。',
                          ),
                        ),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: _field(
                                key: const ValueKey(
                                  'image-generation-poll-interval',
                                ),
                                controller: _pollIntervalSeconds,
                                label: _t('輪詢間隔', 'Poll interval', '確認間隔'),
                                keyboardType: TextInputType.number,
                                suffixText: _t('秒', 'sec', '秒'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _field(
                                key: const ValueKey(
                                  'image-generation-poll-attempts',
                                ),
                                controller: _maxPollAttempts,
                                label: _t('最大次數', 'Max attempts', '最大回数'),
                                keyboardType: TextInputType.number,
                              ),
                            ),
                          ],
                        ),
                        Text(
                          _t(
                            '只輪詢已經提交的任務；逾時或結果未知時不會換協定重新提交，避免重複計費。',
                            'Only polls submitted tasks; timeouts never resubmit via another protocol.',
                            '送信済みタスクのみ確認し、タイムアウト時に別プロトコルで再送信しません。',
                          ),
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 18),
          PreferencesGroup(
            title: _t('輸出規格', 'Output', '出力設定'),
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _field(
                            key: const ValueKey('image-generation-width'),
                            controller: _width,
                            label: _t('寬度', 'Width', '幅'),
                            keyboardType: TextInputType.number,
                            suffixText: 'px',
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: _field(
                            key: const ValueKey('image-generation-height'),
                            controller: _height,
                            label: _t('高度', 'Height', '高さ'),
                            keyboardType: TextInputType.number,
                            suffixText: 'px',
                          ),
                        ),
                      ],
                    ),
                    _field(
                      key: const ValueKey('image-generation-aspect-ratio'),
                      controller: _aspectRatio,
                      label: _t('畫面比例', 'Aspect ratio', 'アスペクト比'),
                      hint: '1:1',
                      helper: _t(
                        '部分服務優先使用比例，部分服務優先使用像素尺寸。',
                        'Some services prefer an aspect ratio; others prefer pixel dimensions.',
                        'サービスにより比率またはピクセル寸法が優先されます。',
                      ),
                    ),
                    DropdownButtonFormField<String>(
                      key: const ValueKey('image-generation-output-format'),
                      initialValue: _outputFormat,
                      decoration: InputDecoration(
                        labelText: _t('圖片格式', 'Image format', '画像形式'),
                        border: const OutlineInputBorder(),
                      ),
                      items: const [
                        DropdownMenuItem(value: 'png', child: Text('PNG')),
                        DropdownMenuItem(value: 'jpg', child: Text('JPEG')),
                        DropdownMenuItem(value: 'webp', child: Text('WebP')),
                        DropdownMenuItem(value: 'gif', child: Text('GIF')),
                        DropdownMenuItem(value: 'avif', child: Text('AVIF')),
                      ],
                      onChanged: _saving
                          ? null
                          : (value) {
                              if (value != null) {
                                setState(() => _outputFormat = value);
                              }
                            },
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
                color: colors.errorContainer,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.error_outline_rounded,
                    color: colors.onErrorContainer,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _error!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onErrorContainer,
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
