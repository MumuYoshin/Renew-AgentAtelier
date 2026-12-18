import 'dart:typed_data';

import '../../../src/ai_services.dart';
import '../../../src/app_controller.dart';
import '../../../src/character_runtime_profile.dart';

/// Immutable configuration snapshot for a single LLM chat or completion call.
class LlmRequestConfig {
  const LlmRequestConfig({
    required this.provider,
    required this.baseUrl,
    required this.apiKey,
    required this.model,
    this.reasoningEffort,
    this.thinkingEnabled,
    this.outputMultiplier,
    this.agentEnabled = false,
  });

  final LlmProvider provider;
  final String baseUrl;
  final String apiKey;
  final String model;
  final String? reasoningEffort;
  final bool? thinkingEnabled;
  final double? outputMultiplier;
  final bool agentEnabled;

  bool get isConfigured => apiKey.trim().isNotEmpty && model.trim().isNotEmpty;
}

/// Immutable configuration snapshot for a single TTS synthesis call.
class TtsSynthesisConfig {
  const TtsSynthesisConfig({
    required this.provider,
    required this.apiKey,
    required this.voiceId,
    this.baseUrl = '',
    this.model = '',
    this.voiceMode = TtsVoiceMode.normal,
    this.format = 'mp3',
    this.speed = 1.0,
    this.temperature = 0.7,
    this.topP = 0.7,
  });

  final TtsProvider provider;
  final String apiKey;
  final String voiceId;
  final String baseUrl;
  final String model;
  final TtsVoiceMode voiceMode;
  final String format;
  final double speed;
  final double temperature;
  final double topP;

  bool get isConfigured => apiKey.trim().isNotEmpty;
}

/// Streamlined LLM gateway wrapping OpenAI-compatible and Gemini providers.
class CompanionLlmService {
  CompanionLlmService({OpenAiCompatibleClient? client})
    : _client = client ?? OpenAiCompatibleClient();

  final OpenAiCompatibleClient _client;

  Stream<String> streamDialogue({
    required LlmRequestConfig config,
    required String systemPrompt,
    required List<ChatMessage> messages,
    String characterId = CharacterRuntimeIds.ryza,
  }) => _client.streamChat(
    baseUrl: config.baseUrl,
    apiKey: config.apiKey,
    model: config.model,
    systemPrompt: systemPrompt,
    messages: messages,
    reasoningEffort: config.reasoningEffort,
    thinkingEnabled: config.thinkingEnabled,
    outputMultiplier: config.outputMultiplier,
    agentEnabled: config.agentEnabled,
    allowCharacterWorldTools: false,
    characterId: characterId,
    provider: config.provider,
  );

  Future<String> completeText({
    required LlmRequestConfig config,
    required String systemPrompt,
    required String userPrompt,
    int? maxTokens,
  }) => _client.complete(
    baseUrl: config.baseUrl,
    apiKey: config.apiKey,
    model: config.model,
    messages: [
      if (systemPrompt.trim().isNotEmpty)
        {'role': 'system', 'content': systemPrompt},
      {'role': 'user', 'content': userPrompt},
    ],
    maxCompletionTokens: maxTokens,
    provider: config.provider,
  );
}

/// Streamlined TTS gateway routing cleanly between Fish Audio REST and
/// generic OpenAI-compatible TTS endpoints.
class CompanionTtsService {
  CompanionTtsService({
    FishAudioClient? fishClient,
    GenericTtsClient? genericClient,
  }) : _fishClient = fishClient ?? FishAudioClient(),
       _genericClient = genericClient ?? GenericTtsClient();

  final FishAudioClient _fishClient;
  final GenericTtsClient _genericClient;

  Future<Uint8List> synthesizeBytes({
    required TtsSynthesisConfig config,
    required String text,
  }) {
    return switch (config.provider) {
      TtsProvider.fishAudio => _fishClient.synthesizeBytes(
        apiKey: config.apiKey,
        referenceId: config.voiceId,
        text: text,
        model: config.model.isEmpty ? 's2-pro' : config.model,
        format: config.format,
        speed: config.speed,
        temperature: config.temperature,
      ),
      TtsProvider.generic => _genericClient.synthesizeBytes(
        baseUrl: config.baseUrl,
        apiKey: config.apiKey,
        model: config.model,
        voice: config.voiceId,
        text: text,
        format: config.format,
        speed: config.speed,
      ),
    };
  }

  Future<String> synthesizeToFile({
    required TtsSynthesisConfig config,
    required String text,
  }) {
    return switch (config.provider) {
      TtsProvider.fishAudio => _fishClient.synthesize(
        apiKey: config.apiKey,
        referenceId: config.voiceId,
        text: text,
        model: config.model.isEmpty ? 's2-pro' : config.model,
        format: config.format,
        speed: config.speed,
        temperature: config.temperature,
      ),
      TtsProvider.generic => _genericClient.synthesize(
        baseUrl: config.baseUrl,
        apiKey: config.apiKey,
        model: config.model,
        voice: config.voiceId,
        text: text,
        format: config.format,
        speed: config.speed,
      ),
    };
  }
}
