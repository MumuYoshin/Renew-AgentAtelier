import 'package:flutter/material.dart';

import '../../../src/app_localization.dart';

/// Four natural daily periods driving stage lighting transitions and proactive
/// companion greetings.
enum CompanionTimePeriod {
  morning,
  afternoon,
  evening,
  lateNight;

  /// Resolves the daily period from a local [DateTime].
  /// - 05:00–11:59 -> [morning]
  /// - 12:00–16:59 -> [afternoon]
  /// - 17:00–21:59 -> [evening]
  /// - 22:00–04:59 -> [lateNight]
  static CompanionTimePeriod fromDateTime(DateTime time) {
    final h = time.hour;
    if (h >= 5 && h < 12) return CompanionTimePeriod.morning;
    if (h >= 12 && h < 17) return CompanionTimePeriod.afternoon;
    if (h >= 17 && h < 22) return CompanionTimePeriod.evening;
    return CompanionTimePeriod.lateNight;
  }

  String label(AppLanguage lang) => switch (this) {
    CompanionTimePeriod.morning => lang.text('清晨', 'Morning', '朝'),
    CompanionTimePeriod.afternoon => lang.text('午後', 'Afternoon', '昼下がり'),
    CompanionTimePeriod.evening => lang.text('傍晚', 'Evening', '夕方'),
    CompanionTimePeriod.lateNight => lang.text('深夜', 'Late Night', '深夜'),
  };

  IconData get icon => switch (this) {
    CompanionTimePeriod.morning => Icons.wb_twilight_rounded,
    CompanionTimePeriod.afternoon => Icons.wb_sunny_outlined,
    CompanionTimePeriod.evening => Icons.nights_stay_outlined,
    CompanionTimePeriod.lateNight => Icons.bedtime_outlined,
  };
}

/// Categorizes how long the user has been away to personalize proactive
/// greetings without feeling intrusive.
enum AbsenceTier {
  none,
  shortBreak,
  returning,
  longAbsence;

  static AbsenceTier fromElapsed(Duration? elapsed) {
    if (elapsed == null || elapsed.isNegative) return AbsenceTier.none;
    if (elapsed < const Duration(hours: 4)) return AbsenceTier.none;
    if (elapsed < const Duration(hours: 12)) return AbsenceTier.shortBreak;
    if (elapsed < const Duration(hours: 48)) return AbsenceTier.returning;
    return AbsenceTier.longAbsence;
  }
}

/// Subtle time-of-day stage atmosphere tinting that yields focus to the
/// character while giving the stage a living sense of passing time.
@immutable
class StageAtmospherePreset {
  const StageAtmospherePreset({
    required this.period,
    required this.topTint,
    required this.bottomTint,
    required this.blendOpacity,
  });

  final CompanionTimePeriod period;
  final Color topTint;
  final Color bottomTint;
  final double blendOpacity;

  LinearGradient get gradient => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      topTint.withValues(alpha: blendOpacity),
      Colors.transparent,
      bottomTint.withValues(alpha: blendOpacity * 0.72),
    ],
    stops: const [0.0, 0.48, 1.0],
  );

  static StageAtmospherePreset forPeriod(CompanionTimePeriod period) =>
      switch (period) {
        CompanionTimePeriod.morning => const StageAtmospherePreset(
          period: CompanionTimePeriod.morning,
          topTint: Color(0xFFFFD8A8),
          bottomTint: Color(0xFFFFF1DB),
          blendOpacity: 0.14,
        ),
        CompanionTimePeriod.afternoon => const StageAtmospherePreset(
          period: CompanionTimePeriod.afternoon,
          topTint: Color(0xFFC5E4FF),
          bottomTint: Color(0xFFFFF8EC),
          blendOpacity: 0.08,
        ),
        CompanionTimePeriod.evening => const StageAtmospherePreset(
          period: CompanionTimePeriod.evening,
          topTint: Color(0xFFFF9E7A),
          bottomTint: Color(0xFF4A3B69),
          blendOpacity: 0.18,
        ),
        CompanionTimePeriod.lateNight => const StageAtmospherePreset(
          period: CompanionTimePeriod.lateNight,
          topTint: Color(0xFF1A2540),
          bottomTint: Color(0xFF0A0F1D),
          blendOpacity: 0.28,
        ),
      };
}

/// Proactive opening greeting produced by [ProactiveCompanionEngine].
@immutable
class ProactiveGreeting {
  const ProactiveGreeting({
    required this.id,
    required this.period,
    required this.absenceTier,
    required this.headline,
    required this.message,
    required this.llmPrompt,
    required this.createdAt,
    required this.suggestedEmotion,
    this.memoryHook,
  });

  final String id;
  final CompanionTimePeriod period;
  final AbsenceTier absenceTier;
  final String headline;
  final String message;
  final String llmPrompt;
  final DateTime createdAt;
  final String suggestedEmotion;
  final String? memoryHook;
}

/// A lightweight character life update that can optionally trigger a "隨手拍"
/// (candid snapshot) image generation request.
@immutable
class CompanionLifeMoment {
  const CompanionLifeMoment({
    required this.id,
    required this.period,
    required this.title,
    required this.caption,
    required this.createdAt,
    this.memoryContext,
    this.candidImagePrompt,
    this.generatedImagePath,
  });

  final String id;
  final CompanionTimePeriod period;
  final String title;
  final String caption;
  final DateTime createdAt;
  final String? memoryContext;
  final String? candidImagePrompt;
  final String? generatedImagePath;

  bool get hasCandidPrompt =>
      candidImagePrompt != null && candidImagePrompt!.trim().isNotEmpty;

  bool get hasGeneratedImage =>
      generatedImagePath != null && generatedImagePath!.trim().isNotEmpty;

  CompanionLifeMoment copyWith({String? generatedImagePath}) =>
      CompanionLifeMoment(
        id: id,
        period: period,
        title: title,
        caption: caption,
        createdAt: createdAt,
        memoryContext: memoryContext,
        candidImagePrompt: candidImagePrompt,
        generatedImagePath: generatedImagePath ?? this.generatedImagePath,
      );
}
