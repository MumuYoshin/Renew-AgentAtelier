import 'dart:async';
import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';

import '../../../src/ai_services.dart';
import '../../../src/app_audio_player.dart';
import '../../../src/app_controller.dart';
import '../../../src/app_localization.dart';
import '../../../src/chat_segments.dart';
import '../../../src/image_generation_service.dart';
import '../../../src/image_generation_store.dart';
import '../../../src/runtime_log.dart';

/// Coordinates core conversation execution, attachments, TTS playback, and
/// image generation for the adaptive M3E x GNOME HIG shells without coupling
/// business logic into UI widgets.
class AtelierChatCoordinator extends ChangeNotifier {
  AtelierChatCoordinator({
    required this.controller,
    OpenAiCompatibleClient? aiClient,
    SecretStore? secretStore,
    FishAudioClient? fishAudioClient,
    GenericTtsClient? genericTtsClient,
    ImageGenerationService? imageGenerationService,
    AppAudioPlayer? audioPlayer,
  }) : _aiClient = aiClient ?? OpenAiCompatibleClient(),
       _secretStore = secretStore ?? const SecretStore(),
       _fishAudioClient = fishAudioClient ?? FishAudioClient(),
       _genericTtsClient = genericTtsClient ?? GenericTtsClient(),
       _imageGenerationService =
           imageGenerationService ?? ImageGenerationService(),
       _audioPlayer = audioPlayer ?? AppAudioPlayer();

  static const int maxTotalAttachmentBytes = 10 * 1024 * 1024;

  final AppController controller;
  final OpenAiCompatibleClient _aiClient;
  final SecretStore _secretStore;
  final FishAudioClient _fishAudioClient;
  final GenericTtsClient _genericTtsClient;
  final ImageGenerationService _imageGenerationService;
  final AppAudioPlayer _audioPlayer;

  final List<ChatAttachment> _pendingAttachments = [];
  StreamIterator<String>? _replyIterator;
  int _replyGeneration = 0;
  int _speechGeneration = 0;

  bool _isReplying = false;
  bool _isStreaming = false;
  bool _isSpeaking = false;
  bool _isGeneratingCandid = false;
  String? _lastAudioPath;
  String? _lastError;
  bool _disposed = false;

  bool get isReplying => _isReplying;
  bool get isStreaming => _isStreaming;
  bool get isSpeaking => _isSpeaking;
  bool get isGeneratingCandid => _isGeneratingCandid;
  bool get canReplayAudio =>
      _lastAudioPath != null && File(_lastAudioPath!).existsSync();
  String? get lastError => _lastError;
  List<ChatAttachment> get pendingAttachments =>
      List.unmodifiable(_pendingAttachments);

  void clearError() {
    if (_lastError == null) return;
    _lastError = null;
    notifyListeners();
  }

  /// Resolves the latest displayable assistant subtitle and optional translation
  /// for the stage overlay.
  ({String dialogue, String? translation}) latestAssistantSubtitle() {
    for (int i = controller.messages.length - 1; i >= 0; i--) {
      final message = controller.messages[i];
      if (message.isUser) continue;
      final groups = groupAssistantSegmentsForDisplay(
        message.displayText,
        defaultPrimaryCharacterId: controller.activeCharacterId,
      );
      if (groups.isEmpty) {
        return (
          dialogue: message.displayText.trim(),
          translation: message.translatedText,
        );
      }
      final dialogueParts = <String>[];
      final translationParts = <String>[];
      for (final group in groups) {
        for (final seg in group) {
          if (seg.speaker == ChatSpeaker.translation) {
            final text = seg.text.trim();
            if (text.isNotEmpty) translationParts.add(text);
          } else {
            final text = seg.text.trim();
            if (text.isNotEmpty) dialogueParts.add(text);
          }
        }
      }
      return (
        dialogue: dialogueParts.isEmpty
            ? message.displayText.trim()
            : dialogueParts.join('\n'),
        translation: translationParts.isEmpty
            ? message.translatedText
            : translationParts.join('\n'),
      );
    }
    return (dialogue: '', translation: null);
  }

  Future<void> pickAttachments() async {
    final picked = await FilePicker.pickFiles(allowMultiple: true);
    if (picked.isEmpty) return;

    var currentBytes = _pendingAttachments.fold<int>(
      0,
      (sum, item) => sum + item.size,
    );

    for (final file in picked) {
      final rawBytes = await file.readAsBytes();
      final bytes = rawBytes.isNotEmpty
          ? rawBytes
          : (file.path != null && File(file.path!).existsSync()
                ? await File(file.path!).readAsBytes()
                : null);
      if (bytes == null || bytes.isEmpty) continue;
      if (currentBytes + bytes.length > maxTotalAttachmentBytes) {
        _lastError = controller.interfaceLanguage.text(
          '附件總大小超過 10 MB 上限',
          'Total attachments exceed the 10 MB limit.',
          '添付ファイルの合計が 10 MB 上限を超えています',
        );
        notifyListeners();
        break;
      }
      currentBytes += bytes.length;
      final mime = _guessMimeType(file.name);
      _pendingAttachments.add(
        ChatAttachment(
          name: file.name,
          mimeType: mime,
          size: bytes.length,
          bytes: bytes,
          thumbnailBytes: mime.startsWith('image/') ? bytes : null,
        ),
      );
    }
    notifyListeners();
  }

  void removePendingAttachment(int index) {
    if (index < 0 || index >= _pendingAttachments.length) return;
    _pendingAttachments.removeAt(index);
    notifyListeners();
  }

  Future<void> sendMessage(
    String rawText, {
    String? automaticPrompt,
  }) async {
    if (_isReplying) return;
    final trimmed = rawText.trim();
    final isAutomatic = automaticPrompt != null;
    if (!isAutomatic && trimmed.isEmpty && _pendingAttachments.isEmpty) return;

    final effectiveText = isAutomatic
        ? automaticPrompt
        : trimmed.isNotEmpty
        ? trimmed
        : controller.interfaceLanguage.text(
            '請分析我傳送的附件。',
            'Please analyze the attached file(s).',
            '添付ファイルを確認してください。',
          );

    final attachments = List<ChatAttachment>.from(_pendingAttachments);
    _pendingAttachments.clear();
    _lastError = null;

    controller.removeFailedReplies();
    await stopSpeech();

    if (!isAutomatic) {
      controller.addUserMessage(effectiveText, attachments: attachments);
    }

    final generation = ++_replyGeneration;
    _isReplying = true;
    _isStreaming = false;
    notifyListeners();

    try {
      if (!controller.aiEnabled) {
        await Future<void>.delayed(const Duration(milliseconds: 280));
        if (_disposed || generation != _replyGeneration) return;
        final reply = controller.demoReply(effectiveText);
        controller.addAssistantMessage(reply);
        unawaited(_speakReplyIfEnabled(reply));
        return;
      }

      final provider = controller.llmProvider;
      final apiKey = await _secretStore.readLlmKey(
        provider,
        openAiSlot: controller.activeOpenAiSlot,
      );
      if (apiKey.trim().isEmpty) {
        final msg = controller.interfaceLanguage.text(
          '尚未設定 API Key，請先前往系統設定 → AI 服務完成設定。',
          'API key is not configured. Open Settings -> AI Service to set it up.',
          'API キーが未設定です。設定 → AI サービスから設定してください。',
        );
        controller.addAssistantMessage(msg);
        return;
      }

      controller.beginAssistantStream();
      _isStreaming = true;
      notifyListeners();

      final signalTurn = controller.beginLlmDialogueTurn();
      final stream = _aiClient.streamChat(
        provider: provider,
        baseUrl: controller.activeLlmBaseUrl,
        apiKey: apiKey,
        model: controller.activeLlmModel,
        systemPrompt: controller.buildCharacterPrompt(
          independentPerformance: true,
          currentInput: effectiveText,
        ),
        messages: controller.contextMessagesForModel(
          pending: isAutomatic
              ? ChatMessage(text: effectiveText, isUser: true)
              : null,
        ),
        reasoningEffort: controller.activeReasoningEffort,
        thinkingEnabled: controller.activeThinkingEnabled,
        agentEnabled: controller.agentEnabled,
        characterId: controller.activeCharacterId,
      );

      final iterator = StreamIterator<String>(stream);
      _replyIterator = iterator;
      final buffer = StringBuffer();
      while (await iterator.moveNext()) {
        if (_disposed || generation != _replyGeneration) {
          await iterator.cancel();
          return;
        }
        final delta = iterator.current;
        buffer.write(delta);
        controller.appendAssistantDelta(delta);
      }

      if (_disposed || generation != _replyGeneration) return;
      controller.finishAssistantStream(recordMemory: !isAutomatic);
      controller.completeLlmDialogueTurn(signalTurn);

      final reply = buffer.toString().trim();
      if (reply.isNotEmpty) {
        unawaited(_speakReplyIfEnabled(reply));
      }
    } on Object catch (error, stackTrace) {
      RuntimeLog.instance.error('ChatCoordinator', error, stackTrace);
      if (!_disposed && generation == _replyGeneration) {
        _lastError = '$error';
        if (_isStreaming) {
          controller.failAssistantStream('$error');
        }
      }
    } finally {
      _replyIterator = null;
      if (!_disposed && generation == _replyGeneration) {
        _isReplying = false;
        _isStreaming = false;
        notifyListeners();
      }
    }
  }

  Future<void> continueConversation() => sendMessage(
    '',
    automaticPrompt: controller.interfaceLanguage.text(
      '請繼續剛才的對話與互動。',
      'Please continue the conversation naturally.',
      'さきほどの会話を自然に続けてください。',
    ),
  );

  Future<void> cancelReply() async {
    if (!_isReplying) return;
    _replyGeneration += 1;
    final iterator = _replyIterator;
    _replyIterator = null;
    if (iterator != null) {
      unawaited(iterator.cancel());
    }
    if (_isStreaming) {
      controller.finishAssistantStream();
    }
    _isReplying = false;
    _isStreaming = false;
    await stopSpeech();
    notifyListeners();
  }

  Future<String?> undoLastTurn() async {
    await cancelReply();
    if (controller.removeFailedReplies()) {
      notifyListeners();
      return null;
    }
    final undone = controller.undoLastUserTurn();
    if (undone != null && undone.attachments.isNotEmpty) {
      _pendingAttachments
        ..clear()
        ..addAll(undone.attachments);
    }
    notifyListeners();
    return undone?.text;
  }

  Future<void> _speakReplyIfEnabled(String rawReply) async {
    if (!controller.voiceEnabled || !controller.fishTtsEnabled) return;
    final cleanText = _stripNonSpokenMarkup(rawReply);
    if (cleanText.isEmpty) return;

    final speechGen = ++_speechGeneration;
    try {
      final ttsKey = await _secretStore.readTtsKey(controller.ttsProvider);
      if (ttsKey.trim().isEmpty) return;

      String audioPath;
      if (controller.ttsProvider == TtsProvider.fishAudio) {
        final referenceId = controller.asmrModeEnabled &&
                controller.fishAudioAsmrReferenceId.isNotEmpty
            ? controller.fishAudioAsmrReferenceId
            : controller.resolvedFishAudioReferenceId;
        if (referenceId.isEmpty) return;
        audioPath = await _fishAudioClient.synthesize(
          apiKey: ttsKey,
          referenceId: referenceId,
          text: cleanText,
          model: controller.fishAudioModel,
          format: controller.fishAudioFormat,
          latency: controller.fishAudioLatency,
          speed: controller.fishAudioSpeed,
          baseUrl: controller.fishAudioBaseUrl,
        );
      } else {
        final voice = controller.asmrModeEnabled &&
                controller.genericTtsAsmrVoice.isNotEmpty
            ? controller.genericTtsAsmrVoice
            : controller.genericTtsVoice;
        audioPath = await _genericTtsClient.synthesize(
          baseUrl: controller.genericTtsBaseUrl,
          apiKey: ttsKey,
          text: cleanText,
          model: controller.genericTtsModel,
          voice: voice,
        );
      }

      if (_disposed || speechGen != _speechGeneration) return;
      _lastAudioPath = audioPath;
      await _playAudioFile(audioPath, speechGen);
    } on Object catch (error, stackTrace) {
      RuntimeLog.instance.warning('TTS', '語音合成或播放失敗：$error');
      RuntimeLog.instance.error('TTS', error, stackTrace);
    }
  }

  Future<void> replayLastSpeech() async {
    final path = _lastAudioPath;
    if (path == null || !File(path).existsSync()) return;
    final speechGen = ++_speechGeneration;
    await _playAudioFile(path, speechGen);
  }

  Future<void> _playAudioFile(String path, int speechGen) async {
    await _audioPlayer.stop();
    await _audioPlayer.setVolume(controller.voiceVolume.clamp(0.0, 1.0));
    _isSpeaking = true;
    controller.stageController.setSpeaking(true, energy: 0.65);
    notifyListeners();

    final completer = Completer<void>();
    late final StreamSubscription<void> sub;
    sub = _audioPlayer.onPlayerComplete.listen((_) {
      if (!completer.isCompleted) completer.complete();
    });
    try {
      await _audioPlayer.play(DeviceFileSource(path));
      await completer.future.timeout(
        const Duration(minutes: 5),
        onTimeout: () {},
      );
    } finally {
      await sub.cancel();
      if (!_disposed && speechGen == _speechGeneration) {
        _isSpeaking = false;
        controller.stageController.setSpeaking(false);
        notifyListeners();
      }
    }
  }

  Future<void> stopSpeech() async {
    _speechGeneration += 1;
    if (!_isSpeaking) return;
    try {
      await _audioPlayer.stop();
    } on Object {
      // Ignore audio player stop errors when disposed/idle.
    }
    _isSpeaking = false;
    controller.stageController.setSpeaking(false);
    notifyListeners();
  }

  Future<void> generateImage(String prompt, {bool isCandid = false}) async {
    final trimmed = prompt.trim();
    if (trimmed.isEmpty) return;

    final store = controller.imageGenerationStore;
    final task = await store.createTask(
      prompt: trimmed,
      protocol: controller.imageGeneration.protocol.name,
      model: controller.imageGeneration.model,
    );
    await _executeImageTask(task, isCandid: isCandid);
  }

  Future<void> retryImageTask(ImageGenerationTask task) async {
    final store = controller.imageGenerationStore;
    final retried = await store.retry(
      task.id,
      allowUnknownOutcome: task.outcomeUnknown,
    );
    await _executeImageTask(retried);
  }

  Future<void> _executeImageTask(
    ImageGenerationTask task, {
    bool isCandid = false,
  }) async {
    final store = controller.imageGenerationStore;
    if (isCandid) {
      _isGeneratingCandid = true;
      notifyListeners();
    }
    try {
      final apiKey = await _secretStore.readImageGenerationKey();
      await store.markGenerating(
        task.id,
        protocol: controller.imageGeneration.protocol.name,
        model: controller.imageGeneration.model,
      );
      final result = await _imageGenerationService.generate(
        config: controller.imageGeneration,
        apiKey: apiKey,
        prompt: task.prompt,
      );
      await store.complete(
        task.id,
        bytes: result.bytes,
        mimeType: result.mimeType,
        protocol: result.protocol.name,
        model: result.model,
      );
    } on ImageGenerationException catch (error) {
      await store.fail(
        task.id,
        error,
        outcomeUnknown: error.outcomeUnknown,
      );
    } on Object catch (error) {
      await store.fail(task.id, error);
    } finally {
      if (isCandid && !_disposed) {
        _isGeneratingCandid = false;
        notifyListeners();
      }
    }
  }

  String _stripNonSpokenMarkup(String raw) {
    final cleaned = raw
        .replaceAll(RegExp(r'\[[^\]]+\]'), '')
        .replaceAll(RegExp(r'（[^）]*）'), '')
        .replaceAll(RegExp(r'\([^\)]*\)'), '')
        .trim();
    return cleaned;
  }

  String _guessMimeType(String filename) {
    final lower = filename.toLowerCase();
    if (lower.endsWith('.png')) return 'image/png';
    if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return 'image/jpeg';
    if (lower.endsWith('.webp')) return 'image/webp';
    if (lower.endsWith('.gif')) return 'image/gif';
    if (lower.endsWith('.pdf')) return 'application/pdf';
    if (lower.endsWith('.txt') || lower.endsWith('.md')) return 'text/plain';
    return 'application/octet-stream';
  }

  @override
  void dispose() {
    _disposed = true;
    _replyGeneration += 1;
    _speechGeneration += 1;
    unawaited(_replyIterator?.cancel());
    unawaited(_audioPlayer.dispose());
    _imageGenerationService.close();
    super.dispose();
  }
}
