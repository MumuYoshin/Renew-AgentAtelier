import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:renew_atelier/src/audio_envelope.dart';
import 'package:renew_atelier/src/speech_preparation.dart';
import 'package:renew_atelier/src/tts_audio_quality.dart';
import 'package:renew_atelier/src/tts_duration_guard.dart';

const _overlong = TtsAudioTooLongException(
  actual: Duration(seconds: 71),
  maximum: Duration(seconds: 25),
);
const _silent = TtsAudioQualityException('audio_silent', 'Silence');

AudioAmplitudeEnvelope _envelope({
  List<double> values = const [.2, .3],
  List<double> rawRms = const [],
}) => AudioAmplitudeEnvelope(
  frameDuration: const Duration(milliseconds: 20),
  values: values,
  rawRms: rawRms,
);

Matcher _qualityCode(String code) => throwsA(
  isA<TtsAudioQualityException>().having((error) => error.code, 'code', code),
);

void main() {
  group('prefetched speech results', () {
    test(
      'observes a later clip error before its playback turn is awaited',
      () async {
        final unhandled = <Object>[];
        final failure = StateError('later clip failed');
        final originalStack = StackTrace.fromString('prefetch-origin:17');
        late Completer<String> source;
        late Future<SpeechPreparation<String>> pending;

        runZonedGuarded(() {
          source = Completer<String>();
          pending = SpeechPreparation.capture(() => source.future);
          source.completeError(failure, originalStack);
        }, (error, _) => unhandled.add(error));

        // Simulate the current clip still playing: no one awaits pending yet.
        // An unobserved source error would reach its zone during these turns.
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
        expect(unhandled, isEmpty);

        final prepared = await pending;
        expect(prepared.error, same(failure));
        expect(() => prepared.unwrap(), throwsA(same(failure)));
        expect(unhandled, isEmpty);
      },
    );

    test(
      'unwrap preserves the original asynchronous error and stack',
      () async {
        final failure = ArgumentError('original failure');
        final originalStack = StackTrace.fromString(
          'actual-synthesis-origin:42',
        );
        final prepared = await SpeechPreparation.capture<String>(
          () => Future<String>.error(failure, originalStack),
        );

        Object? observed;
        StackTrace? observedStack;
        try {
          prepared.unwrap();
        } catch (error, stack) {
          observed = error;
          observedStack = stack;
        }
        expect(observed, same(failure));
        expect(observedStack.toString(), originalStack.toString());
        expect(observedStack.toString(), isNot(contains('unwrap')));
      },
    );

    test(
      'synchronous preparation throws are captured without replacement',
      () async {
        final failure = FormatException('invalid returned audio');
        final originalStack = StackTrace.fromString('decode-origin:9');
        final prepared = await SpeechPreparation.capture<String>(() {
          Error.throwWithStackTrace(failure, originalStack);
        });
        expect(prepared.error, same(failure));
        try {
          prepared.unwrap();
          fail('The failed preparation must throw when consumed');
        } on FormatException catch (error, stack) {
          expect(error, same(failure));
          expect(stack.toString(), originalStack.toString());
        }
      },
    );

    test(
      'successful and nullable preparation values unwrap normally',
      () async {
        final prepared = await SpeechPreparation.capture(
          () async => 'clip-path',
        );
        expect(prepared.error, isNull);
        expect(prepared.unwrap(), 'clip-path');
        final nullable = await SpeechPreparation.capture<String?>(
          () async => null,
        );
        expect(nullable.error, isNull);
        expect(nullable.unwrap(), isNull);
      },
    );
  });

  group('discarded prefetches', () {
    test('releases an unused successful prefetched clip', () async {
      final disposed = <String>[];
      final prepared = await SpeechPreparation.capture(
        () async => 'prefetched.wav',
      );
      await prepared.discard((path) async {
        await Future<void>.delayed(Duration.zero);
        disposed.add(path);
      });
      expect(disposed, ['prefetched.wav']);
    });

    test('failed prefetch does not throw or call its disposer', () async {
      final prepared = await SpeechPreparation.capture<String>(
        () => Future<String>.error(_overlong),
      );
      var disposed = false;
      await prepared.discard((_) {
        disposed = true;
      });
      expect(disposed, isFalse);
      expect(prepared.error, same(_overlong));
    });
  });

  group('returned audio rejection classification', () {
    test('recognizes known local duration, decode and silence failures', () {
      expect(isRejectedSpeechAudio(_overlong), isTrue);
      expect(isRejectedSpeechAudio(_silent), isTrue);
      expect(
        isRejectedSpeechAudio(
          const TtsAudioQualityException('audio_decode_failed', 'Invalid PCM'),
        ),
        isTrue,
      );
    });

    test(
      'transport and timeout errors stop the generation flow',
      () {
        final errors = <Object>[
          const SocketException('network interrupted'),
          TimeoutException('transport timeout'),
        ];
        for (final error in errors) {
          expect(isRejectedSpeechAudio(error), isFalse, reason: '$error');
        }
      },
    );

    test(
      'unknown codes and text that merely mentions validation do not skip',
      () {
        final errors = <Object>[
          const TtsAudioQualityException(
            'unrecognized_quality_error',
            'Unknown',
          ),
          Exception('audio_too_long'),
          StateError('audio_silent'),
        ];
        for (final error in errors) {
          expect(isRejectedSpeechAudio(error), isFalse, reason: '$error');
        }
      },
    );
  });

  group('bounded rejected-clip recovery', () {
    test(
      'a successful middle clip resets the consecutive rejection budget',
      () {
        final budget = SpeechRejectionBudget();
        expect(budget.shouldSkip(_overlong), isTrue);
        budget.accepted();
        expect(budget.shouldSkip(_silent), isTrue);
        budget.accepted();
        expect(
          budget.shouldSkip(
            const TtsAudioQualityException('audio_decode_failed', 'Decode'),
          ),
          isTrue,
        );
      },
    );

    test('two consecutive invalid returned clips stop instead of looping', () {
      final budget = SpeechRejectionBudget();
      expect(budget.shouldSkip(_overlong), isTrue);
      expect(budget.shouldSkip(_silent), isFalse);
      expect(
        budget.shouldSkip(
          const TtsAudioQualityException('audio_decode_failed', 'Decode'),
        ),
        isFalse,
      );
    });

    test('unknown or timeout errors are never skipped', () {
      final errors = <Object>[
        TimeoutException('request outcome unknown'),
      ];
      for (final error in errors) {
        expect(SpeechRejectionBudget().shouldSkip(error), isFalse);
      }
    });
  });

  group('conservative signal quality', () {
    test('digital silence is rejected without calling it a quiet whisper', () {
      expect(
        () => validateSpeechSignal(_envelope(rawRms: const [0, 0, 0])),
        _qualityCode('audio_silent'),
      );
      expect(
        () => validateSpeechSignal(_envelope(rawRms: const [.000001, .000004])),
        _qualityCode('audio_silent'),
      );
    });

    test(
      'real low-volume whispers and sparse quiet speech remain playable',
      () {
        expect(
          () => validateSpeechSignal(_envelope(rawRms: const [.00003, .00005])),
          returnsNormally,
        );
        expect(
          () =>
              validateSpeechSignal(_envelope(rawRms: const [0, 0, .00003, 0])),
          returnsNormally,
        );
      },
    );

    test('unknown raw RMS does not invent evidence of silent audio', () {
      expect(
        () => validateSpeechSignal(
          _envelope(values: const [0, 0], rawRms: const []),
        ),
        returnsNormally,
      );
    });

    test('missing and empty decoded envelopes are rejected', () {
      expect(
        () => validateSpeechSignal(null),
        _qualityCode('audio_decode_failed'),
      );
      expect(
        () => validateSpeechSignal(_envelope(values: const [])),
        _qualityCode('audio_decode_failed'),
      );
    });

    test('nonfinite or negative raw samples are invalid, not silent', () {
      for (final value in [
        double.nan,
        double.infinity,
        double.negativeInfinity,
        -.1,
      ]) {
        expect(
          () => validateSpeechSignal(_envelope(rawRms: [value, .2])),
          _qualityCode('audio_decode_failed'),
        );
      }
    });

    test(
      'nonfinite envelope samples are invalid even if raw RMS is unknown',
      () {
        for (final value in [
          double.nan,
          double.infinity,
          double.negativeInfinity,
        ]) {
          expect(
            () => validateSpeechSignal(
              _envelope(values: [value], rawRms: const []),
            ),
            _qualityCode('audio_decode_failed'),
          );
        }
      },
    );
  });
}
