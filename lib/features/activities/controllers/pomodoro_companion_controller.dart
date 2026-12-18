import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../src/app_localization.dart';

enum PomodoroPhase {
  idle,
  focus,
  shortBreak,
  longBreak;

  bool get isBreak =>
      this == PomodoroPhase.shortBreak || this == PomodoroPhase.longBreak;

  String label(AppLanguage lang) => switch (this) {
    PomodoroPhase.idle => lang.text('待機中', 'Ready', '待機中'),
    PomodoroPhase.focus => lang.text('專注中', 'Focusing', '集中中'),
    PomodoroPhase.shortBreak => lang.text('短休息', 'Short Break', '小休憩'),
    PomodoroPhase.longBreak => lang.text('長休息', 'Long Break', '長休憩'),
  };
}

@immutable
class PomodoroConfig {
  const PomodoroConfig({
    this.focusDuration = const Duration(minutes: 25),
    this.shortBreakDuration = const Duration(minutes: 5),
    this.longBreakDuration = const Duration(minutes: 15),
    this.cyclesBeforeLongBreak = 4,
  });

  static const quick = PomodoroConfig(
    focusDuration: Duration(minutes: 15),
    shortBreakDuration: Duration(minutes: 3),
    longBreakDuration: Duration(minutes: 10),
  );

  static const classic = PomodoroConfig(
    focusDuration: Duration(minutes: 25),
    shortBreakDuration: Duration(minutes: 5),
    longBreakDuration: Duration(minutes: 15),
  );

  static const deepWork = PomodoroConfig(
    focusDuration: Duration(minutes: 50),
    shortBreakDuration: Duration(minutes: 10),
    longBreakDuration: Duration(minutes: 20),
  );

  final Duration focusDuration;
  final Duration shortBreakDuration;
  final Duration longBreakDuration;
  final int cyclesBeforeLongBreak;

  PomodoroConfig copyWith({
    Duration? focusDuration,
    Duration? shortBreakDuration,
    Duration? longBreakDuration,
    int? cyclesBeforeLongBreak,
  }) => PomodoroConfig(
    focusDuration: focusDuration ?? this.focusDuration,
    shortBreakDuration: shortBreakDuration ?? this.shortBreakDuration,
    longBreakDuration: longBreakDuration ?? this.longBreakDuration,
    cyclesBeforeLongBreak:
        cyclesBeforeLongBreak ?? this.cyclesBeforeLongBreak,
  );
}

@immutable
class PomodoroCheckInEvent {
  const PomodoroCheckInEvent({
    required this.nextPhase,
    required this.completedFocusCycles,
    required this.suggestedEmotion,
    required this.timestamp,
  });

  final PomodoroPhase nextPhase;
  final int completedFocusCycles;
  final String suggestedEmotion;
  final DateTime timestamp;

  String localizedMessage(AppLanguage lang) {
    return switch (nextPhase) {
      PomodoroPhase.shortBreak => lang.text(
        '專注滿一輪啦！辛苦了，先喝口水、看看遠方休息一下吧。',
        'Focus session complete! Grab some water and rest your eyes for a few minutes.',
        '集中お疲れさま！少し水を飲んで、目を休めようね。',
      ),
      PomodoroPhase.longBreak => lang.text(
        '已經完成 $completedFocusCycles 輪專注了，真的好厲害！這次好好長休息放鬆一下吧。',
        'You completed $completedFocusCycles focus cycles! Take a well-earned long break.',
        '$completedFocusCycles セット集中できたね、すごい！ゆっくり長めに休憩しよう。',
      ),
      PomodoroPhase.focus => lang.text(
        '休息時間到囉，我會安靜在旁邊陪你，準備好就繼續下一輪吧。',
        'Break is over—I will stay quietly by your side for the next focus round.',
        '休憩おしまい。そばで静かに見守ってるから、次のセットを始めようね。',
      ),
      PomodoroPhase.idle => lang.text(
        '今天的專注陪伴先告一段落，辛苦你了。',
        'Pomodoro session wrapped up. Great effort today!',
        '今日の集中タイムはここまで。お疲れさま！',
      ),
    };
  }
}

/// Companion Pomodoro focus timer.
///
/// Designed to run silently without modal interruptions: exposes [progress]
/// for the Hub FAB progress ring and emits gentle [PomodoroCheckInEvent]
/// notifications when transitioning between focus and break phases.
class PomodoroCompanionController extends ChangeNotifier {
  PomodoroCompanionController({
    PomodoroConfig config = PomodoroConfig.classic,
    this.onCheckIn,
    this.enableAutoTick = true,
    DateTime Function()? clock,
  }) : _config = config,
       _remaining = config.focusDuration,
       _clock = clock ?? DateTime.now;

  final void Function(PomodoroCheckInEvent event)? onCheckIn;
  final bool enableAutoTick;
  final DateTime Function() _clock;

  PomodoroConfig _config;
  PomodoroPhase _phase = PomodoroPhase.idle;
  Duration _remaining;
  bool _paused = false;
  int _completedFocusCycles = 0;
  PomodoroCheckInEvent? _lastCheckIn;
  Timer? _timer;

  PomodoroConfig get config => _config;
  PomodoroPhase get phase => _phase;
  Duration get remaining => _remaining;
  bool get isPaused => _paused;
  bool get isActive => _phase != PomodoroPhase.idle;
  bool get isRunning => isActive && !_paused;
  int get completedFocusCycles => _completedFocusCycles;
  PomodoroCheckInEvent? get lastCheckIn => _lastCheckIn;

  Duration get totalForCurrentPhase => switch (_phase) {
    PomodoroPhase.idle || PomodoroPhase.focus => _config.focusDuration,
    PomodoroPhase.shortBreak => _config.shortBreakDuration,
    PomodoroPhase.longBreak => _config.longBreakDuration,
  };

  /// Progress from `0.0` (just started) to `1.0` (phase completed).
  double get progress {
    final totalMs = totalForCurrentPhase.inMilliseconds;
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

  void applyConfig(PomodoroConfig next) {
    _config = next;
    if (!isActive) {
      _remaining = next.focusDuration;
    }
    notifyListeners();
  }

  void startFocus() {
    _phase = PomodoroPhase.focus;
    _remaining = _config.focusDuration;
    _paused = false;
    _startTicker();
    notifyListeners();
  }

  void pause() {
    if (!isRunning) return;
    _paused = true;
    _timer?.cancel();
    _timer = null;
    notifyListeners();
  }

  void resume() {
    if (!isActive || !_paused) return;
    _paused = false;
    _startTicker();
    notifyListeners();
  }

  void togglePause() {
    if (!isActive) {
      startFocus();
    } else if (_paused) {
      resume();
    } else {
      pause();
    }
  }

  void skipPhase() {
    if (!isActive) return;
    _transitionToNextPhase();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _phase = PomodoroPhase.idle;
    _paused = false;
    _remaining = _config.focusDuration;
    notifyListeners();
  }

  /// Advances the active timer by [elapsed]. Useful for deterministic tests
  /// and foreground catch-up ticks.
  void advance(Duration elapsed) {
    if (!isRunning || elapsed <= Duration.zero) return;
    final nextRemaining = _remaining - elapsed;
    if (nextRemaining > Duration.zero) {
      _remaining = nextRemaining;
      notifyListeners();
      return;
    }
    _transitionToNextPhase();
  }

  void _transitionToNextPhase() {
    if (_phase == PomodoroPhase.focus) {
      _completedFocusCycles += 1;
      final isLong =
          _config.cyclesBeforeLongBreak > 0 &&
          _completedFocusCycles % _config.cyclesBeforeLongBreak == 0;
      _phase = isLong ? PomodoroPhase.longBreak : PomodoroPhase.shortBreak;
      _remaining = isLong
          ? _config.longBreakDuration
          : _config.shortBreakDuration;
      _emitCheckIn(_phase, suggestedEmotion: isLong ? 'happy' : 'warm');
    } else {
      _phase = PomodoroPhase.focus;
      _remaining = _config.focusDuration;
      _emitCheckIn(_phase, suggestedEmotion: 'calm');
    }
    notifyListeners();
  }

  void _emitCheckIn(
    PomodoroPhase nextPhase, {
    required String suggestedEmotion,
  }) {
    final event = PomodoroCheckInEvent(
      nextPhase: nextPhase,
      completedFocusCycles: _completedFocusCycles,
      suggestedEmotion: suggestedEmotion,
      timestamp: _clock(),
    );
    _lastCheckIn = event;
    onCheckIn?.call(event);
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
