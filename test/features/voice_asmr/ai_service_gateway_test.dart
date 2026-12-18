import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:renew_atelier/features/chat/chat.dart';
import 'package:renew_atelier/features/voice_asmr/voice_asmr.dart';
import 'package:renew_atelier/src/ai_services.dart';

void main() {
  test('LlmRequestConfig and TtsSynthesisConfig report configuration state', () {
    const unconfiguredLlm = LlmRequestConfig(
      provider: LlmProvider.openAiCompatible,
      baseUrl: 'https://api.openai.com/v1',
      apiKey: '  ',
      model: 'gpt-4o-mini',
    );
    expect(unconfiguredLlm.isConfigured, isFalse);

    const configuredLlm = LlmRequestConfig(
      provider: LlmProvider.gemini,
      baseUrl: '',
      apiKey: 'secret',
      model: 'gemini-2.5-flash',
    );
    expect(configuredLlm.isConfigured, isTrue);

    const tts = TtsSynthesisConfig(
      provider: TtsProvider.fishAudio,
      apiKey: 'fish-key',
      voiceId: 'ref-123',
    );
    expect(tts.isConfigured, isTrue);
  });

  test('CompanionTtsService routes generic TTS requests cleanly', () async {
    Uri? requestedUri;
    final mockHttp = MockClient((request) async {
      requestedUri = request.url;
      return http.Response.bytes(Uint8List.fromList([1, 2, 3, 4]), 200);
    });

    final service = CompanionTtsService(
      genericClient: GenericTtsClient(client: mockHttp),
    );
    final bytes = await service.synthesizeBytes(
      config: const TtsSynthesisConfig(
        provider: TtsProvider.generic,
        baseUrl: 'https://tts.example.com/v1',
        apiKey: 'test-key',
        model: 'tts-1',
        voiceId: 'alloy',
      ),
      text: '你好呀',
    );

    expect(bytes, Uint8List.fromList([1, 2, 3, 4]));
    expect(requestedUri?.toString(), 'https://tts.example.com/v1/audio/speech');
  });
}
