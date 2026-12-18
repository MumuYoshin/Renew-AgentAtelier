import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

enum BedtimeAsmrStatus {
  idle,
  active,
  fadingOut,
  paused,
  completed,
}

/// Bedtime ASMR sleep countdown controller.
///
/// Runs alongside continuous ASMR & spatial audio, exposing a smooth cosine
/// fade-out [volumeMultiplier] during the final [fadeOutDuration] window and
/// automatically stopping ASMR when the countdown reaches zero.
class BedtimeAsmrController extends ChangeNotifier {
  BedtimeAsmrController({
    Duration defaultDuration = const Duration(minutes: 30),
    Duration fadeOutDuration = const Duration(seconds: 60),
    this.onVolumeMultiplierChanged,
    this.onAutoStop,
    this.enableAutoTick = true,
  }) : _totalDuration = defaultDuration,
       _remaining = defaultDuration,
       _fadeOutDuration = fadeOutDuration.isNegative
           ? Duration.zero
           : fadeOutDuration;

  static const List<int> presetMinutes = [15, 30, 45, 60];

  final void Function(double multiplier)? onVolumeMultiplierChanged;
  final VoidCallback? onAutoStop;
  final bool enableAutoTick;

  BedtimeAsmrStatus _status = BedtimeAsmrStatus.idle;
  Duration _totalDuration;
  Duration _remaining;
  Duration _fadeOutDuration;
  double _volumeMultiplier = 1.0;
  Timer? _timer;

  BedtimeAsmrStatus get status => _status;
  Duration get totalDuration => _totalDuration;
  Duration get remaining => _remaining;
  Duration get fadeOutDuration => _fadeOutDuration;
  double get volumeMultiplier => _volumeMultiplier;

  bool get isActive =>
      _status == BedtimeAsmrStatus.active ||
      _status == BedtimeAsmrStatus.fadingOut ||
      _status == BedtimeAsmrStatus.paused;
  bool get isRunning =>
      _status == BedtimeAsmrStatus.active ||
      _status == BedtimeAsmrStatus.fadingOut;
  bool get isFadingOut => _status == BedtimeAsmrStatus.fadingOut;
  bool get isPaused => _status == BedtimeAsmrStatus.paused;

  /// Progress from `0.0` (start) to `1.0` (finished).
  double get progress {
    final totalMs = _totalDuration.inMilliseconds;
    if (totalMs <= 0 || !isActive) return 0.0;
    final elapsedMs = totalMs - _remaining.inMilliseconds;
    return (elapsedMs / totalMs).clamp(0.0, 1.0);
  }

  String get formattedRemaining {
    final totalSeconds = _remaining.inSeconds.clamp(0, 99 * 60 + 59);
    final minutes = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  void selectDuration(Duration duration) {
    if (duration <= Duration.zero) return;
    _totalDuration = duration;
    if (!isActive) {
      _remaining = duration;
    }
    notifyListeners();
  }

  void start({Duration? duration, Duration? fadeOut}) {
    if (duration != null && duration > Duration.zero) {
      _totalDuration = duration;
    }
    if (fadeOut != null && !fadeOut.isNegative) {
      _fadeOutDuration = fadeOut;
    }
    _remaining = _totalDuration;
    _setVolumeMultiplier(1.0);
    _status = _remaining <= _fadeOutDuration && _fadeOutDuration > Duration.zero
        ? BedtimeAsmrStatus.fadingOut
        : BedtimeAsmrStatus.active;
    _startTicker();
    notifyListeners();
  }

  void pause() {
    if (!isRunning) return;
    _timer?.cancel();
    _timer = null;
    _status = BedtimeAsmrStatus.paused;
    notifyListeners();
  }

  void resume() {
    if (_status != BedtimeAsmrStatus.paused) return;
    _status = _remaining <= _fadeOutDuration && _fadeOutDuration > Duration.zero
        ? BedtimeAsmrStatus.fadingOut
        : BedtimeAsmrStatus.active;
    _startTicker();
    notifyListeners();
  }

  /// Adds extra minutes to an active bedtime countdown without interrupting
  /// audio playback.
  void extend(Duration extra) {
    if (extra <= Duration.zero) return;
    if (!isActive) {
      selectDuration(_totalDuration + extra);
      return;
    }
    _totalDuration += extra;
    _remaining += extra;
    if (_remaining > _fadeOutDuration && _status == BedtimeAsmrStatus.fadingOut) {
      _status = BedtimeAsmrStatus.active;
      _setVolumeMultiplier(1.0);
    }
    notifyListeners();
  }

  void stop({bool restoreVolume = true}) {
    _timer?.cancel();
    _timer = null;
    _status = BedtimeAsmrStatus.idle;
    _remaining = _totalDuration;
    if (restoreVolume) {
      _setVolumeMultiplier(1.0);
    }
    notifyListeners();
  }

  /// Advances the countdown by [elapsed] (deterministic for tests & tick loop).
  void advance(Duration elapsed) {
    if (!isRunning || elapsed <= Duration.zero) return;
    final nextRemaining = _remaining - elapsed;
    if (nextRemaining <= Duration.zero) {
      _remaining = Duration.zero;
      _timer?.cancel();
      _timer = null;
      _status = BedtimeAsmrStatus.completed;
      _setVolumeMultiplier(0.0);
      onAutoStop?.call();
      notifyListeners();
      return;
    }

    _remaining = nextRemaining;
    if (_fadeOutDuration > Duration.zero && _remaining <= _fadeOutDuration) {
      _status = BedtimeAsmrStatus.fadingOut;
      final ratio =
          (_remaining.inMilliseconds / _fadeOutDuration.inMilliseconds).clamp(
            0.0,
            1.0,
          );
      // Smooth cosine ease-out curve so sleep fade-out feels gentle.
      final smooth = 0.5 - 0.5 * math.cos(ratio * math.pi);
      _setVolumeMultiplier(smooth);
    } else {
      _status = BedtimeAsmrStatus.active;
      _setVolumeMultiplier(1.0);
    }
    notifyListeners();
  }

  void _setVolumeMultiplier(double value) {
    final clamped = value.clamp(0.0, 1.0);
    if ((_volumeMultiplier - clamped).abs() < 1e-4) return;
    _volumeMultiplier = clamped;
    onVolumeMultiplierChanged?.call(_volumeMultiplier);
  }

  void _startTicker() {
    if (!enableAutoTick) return;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      advance(const Duration(seconds: 1));
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
