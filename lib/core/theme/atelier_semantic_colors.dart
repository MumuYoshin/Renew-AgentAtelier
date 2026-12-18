import 'package:flutter/material.dart';

/// Same-hue dynamically derived semantic colors for Renew Atelier's
/// Material 3 Expressive (M3E) low-chroma, high-contrast theme system.
///
/// Every accent glow, confirmation fill, and activity aura is derived from
/// the active [ColorScheme.primary] / [ColorScheme.primaryContainer] rather
/// than hardcoded hues, keeping the UI restrained so the companion character
/// remains the visual focus.
@immutable
class AtelierSemanticColors extends ThemeExtension<AtelierSemanticColors> {
  const AtelierSemanticColors({
    required this.isAmoled,
    required this.stageGlow,
    required this.deepConfirm,
    required this.asmrAura,
    required this.focusAura,
    required this.progressRing,
    required this.tonalSurface,
    required this.tonalCard,
    required this.tonalElevated,
    required this.topScrimColor,
    required this.dialogueScrimColor,
    required this.stageDimOverlay,
    required this.subtleDivider,
  });

  factory AtelierSemanticColors.fromScheme(
    ColorScheme scheme, {
    bool amoledBlack = false,
  }) {
    final dark = scheme.brightness == Brightness.dark;
    final primary = scheme.primary;
    final primaryContainer = scheme.primaryContainer;

    // Formula from design constitution:
    // - stageGlow: mix(Primary, White, 35%)
    // - deepConfirm: mix(PrimaryContainer, Black, 18%)
    final stageGlow = Color.lerp(primary, Colors.white, 0.35)!;
    final deepConfirm = Color.lerp(primaryContainer, Colors.black, 0.18)!;

    // Soothing low-luminance aura for bedtime ASMR mode.
    final asmrAura = Color.lerp(
      primary,
      dark ? const Color(0xFF0A0D12) : const Color(0xFF1A222E),
      dark ? 0.45 : 0.32,
    )!;

    // Calm, steady tone for Pomodoro focus companion mode.
    final focusAura = Color.lerp(
      primary,
      scheme.surface,
      dark ? 0.28 : 0.22,
    )!;

    // Low-chroma tonal containers (no hard borders).
    final tonalSurface = amoledBlack && dark
        ? const Color(0xFF000000)
        : scheme.surface;
    final tonalCard = amoledBlack && dark
        ? const Color(0xFF0E1012)
        : Color.lerp(
            scheme.surfaceContainerLow,
            primary,
            dark ? 0.03 : 0.02,
          )!;
    final tonalElevated = amoledBlack && dark
        ? const Color(0xFF16191D)
        : Color.lerp(
            scheme.surfaceContainerHigh,
            primary,
            dark ? 0.05 : 0.03,
          )!;

    return AtelierSemanticColors(
      isAmoled: amoledBlack && dark,
      stageGlow: stageGlow,
      deepConfirm: deepConfirm,
      asmrAura: asmrAura,
      focusAura: focusAura,
      progressRing: stageGlow,
      tonalSurface: tonalSurface,
      tonalCard: tonalCard,
      tonalElevated: tonalElevated,
      topScrimColor: tonalSurface.withValues(alpha: 0.75),
      dialogueScrimColor: dark
          ? Colors.black.withValues(alpha: 0.88)
          : const Color(0xFF14171A).withValues(alpha: 0.78),
      stageDimOverlay: Colors.black.withValues(alpha: dark ? 0.58 : 0.42),
      subtleDivider: scheme.onSurface.withValues(alpha: dark ? 0.08 : 0.07),
    );
  }

  /// Whether pure-black AMOLED mode is active.
  final bool isAmoled;

  /// Highlight glow / drag outline derived via `mix(Primary, White, 35%)`.
  final Color stageGlow;

  /// Deep confirmation fill derived via `mix(PrimaryContainer, Black, 18%)`.
  final Color deepConfirm;

  /// Low-luminance soothing ambient aura for ASMR mode.
  final Color asmrAura;

  /// Calm steady ambient aura for Pomodoro / focus mode.
  final Color focusAura;

  /// Progress ring stroke around the Hub FAB during background tasks.
  final Color progressRing;

  /// Base scaffold surface (pure black in AMOLED mode).
  final Color tonalSurface;

  /// Standard card / preference group surface without hard outlines.
  final Color tonalCard;

  /// Elevated floating surface (input capsule, overlay panel, sidebar).
  final Color tonalElevated;

  /// Top edge scrim start color (75% surface fading to transparent).
  final Color topScrimColor;

  /// High-contrast non-linear bottom scrim color for stage dialogue legibility.
  final Color dialogueScrimColor;

  /// Backdrop dimming overlay when full dialogue history takes focus.
  final Color stageDimOverlay;

  /// Hairline separator used sparingly inside preference groups.
  final Color subtleDivider;

  /// Non-linear dialogue legibility gradient:
  /// 0%–40% stays completely clear to protect the character's face/torso,
  /// then ramps smoothly from 55%–100% for crisp subtitle contrast.
  LinearGradient get dialogueScrimGradient => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    stops: const [0.0, 0.40, 0.58, 1.0],
    colors: [
      Colors.transparent,
      Colors.transparent,
      dialogueScrimColor.withValues(alpha: dialogueScrimColor.a * 0.55),
      dialogueScrimColor,
    ],
  );

  /// Ultra-thin top edge scrim protecting system status bar icons without a
  /// solid AppBar.
  LinearGradient get topScrimGradient => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [topScrimColor, topScrimColor.withValues(alpha: 0)],
  );

  static AtelierSemanticColors of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<AtelierSemanticColors>() ??
        AtelierSemanticColors.fromScheme(theme.colorScheme);
  }

  @override
  AtelierSemanticColors copyWith({
    bool? isAmoled,
    Color? stageGlow,
    Color? deepConfirm,
    Color? asmrAura,
    Color? focusAura,
    Color? progressRing,
    Color? tonalSurface,
    Color? tonalCard,
    Color? tonalElevated,
    Color? topScrimColor,
    Color? dialogueScrimColor,
    Color? stageDimOverlay,
    Color? subtleDivider,
  }) {
    return AtelierSemanticColors(
      isAmoled: isAmoled ?? this.isAmoled,
      stageGlow: stageGlow ?? this.stageGlow,
      deepConfirm: deepConfirm ?? this.deepConfirm,
      asmrAura: asmrAura ?? this.asmrAura,
      focusAura: focusAura ?? this.focusAura,
      progressRing: progressRing ?? this.progressRing,
      tonalSurface: tonalSurface ?? this.tonalSurface,
      tonalCard: tonalCard ?? this.tonalCard,
      tonalElevated: tonalElevated ?? this.tonalElevated,
      topScrimColor: topScrimColor ?? this.topScrimColor,
      dialogueScrimColor: dialogueScrimColor ?? this.dialogueScrimColor,
      stageDimOverlay: stageDimOverlay ?? this.stageDimOverlay,
      subtleDivider: subtleDivider ?? this.subtleDivider,
    );
  }

  @override
  AtelierSemanticColors lerp(
    covariant AtelierSemanticColors? other,
    double t,
  ) {
    if (other == null) return this;
    return AtelierSemanticColors(
      isAmoled: t < 0.5 ? isAmoled : other.isAmoled,
      stageGlow: Color.lerp(stageGlow, other.stageGlow, t)!,
      deepConfirm: Color.lerp(deepConfirm, other.deepConfirm, t)!,
      asmrAura: Color.lerp(asmrAura, other.asmrAura, t)!,
      focusAura: Color.lerp(focusAura, other.focusAura, t)!,
      progressRing: Color.lerp(progressRing, other.progressRing, t)!,
      tonalSurface: Color.lerp(tonalSurface, other.tonalSurface, t)!,
      tonalCard: Color.lerp(tonalCard, other.tonalCard, t)!,
      tonalElevated: Color.lerp(tonalElevated, other.tonalElevated, t)!,
      topScrimColor: Color.lerp(topScrimColor, other.topScrimColor, t)!,
      dialogueScrimColor: Color.lerp(
        dialogueScrimColor,
        other.dialogueScrimColor,
        t,
      )!,
      stageDimOverlay: Color.lerp(stageDimOverlay, other.stageDimOverlay, t)!,
      subtleDivider: Color.lerp(subtleDivider, other.subtleDivider, t)!,
    );
  }
}
