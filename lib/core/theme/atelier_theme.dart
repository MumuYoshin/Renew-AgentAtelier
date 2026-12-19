import 'package:flutter/material.dart';

import '../../src/app_theme.dart';

/// Builds a Material 3 Expressive (M3E) low-chroma, high-contrast [ThemeData]
/// for Renew Atelier.
///
/// Supports Light, Dark, and pure-black AMOLED modes while keeping container
/// chrome restrained (borderless tonal surfaces) so character artwork and
/// lighting remain the focal point.
ThemeData buildAtelierM3ETheme({
  required AppAccentTheme accent,
  required Brightness brightness,
  bool amoledBlack = false,
  Color? dynamicSeedColor,
}) {
  final dark = brightness == Brightness.dark;
  final useAmoled = dark && amoledBlack;
  final seed = dynamicSeedColor ?? accent.color;

  final isGraphite =
      dynamicSeedColor == null && accent == AppAccentTheme.graphite;

  final primary = isGraphite
      ? (dark ? const Color(0xFFC8CCD2) : const Color(0xFF4A4E54))
      : (dark ? Color.lerp(seed, Colors.white, 0.48)! : seed);

  final baseSurface = useAmoled
      ? const Color(0xFF000000)
      : isGraphite
      ? (dark ? const Color(0xFF151618) : const Color(0xFFF5F5F6))
      : Color.lerp(
          dark ? const Color(0xFF141718) : const Color(0xFFF7F6F2),
          seed,
          dark ? 0.035 : 0.022,
        )!;

  final baseScheme = ColorScheme.fromSeed(
    seedColor: seed,
    brightness: brightness,
    surface: baseSurface,
    dynamicSchemeVariant: isGraphite
        ? DynamicSchemeVariant.monochrome
        : DynamicSchemeVariant.tonalSpot,
  );

  final scheme = baseScheme.copyWith(
    primary: primary,
    onPrimary: dark ? const Color(0xFF101314) : Colors.white,
    primaryContainer: isGraphite
        ? (dark ? const Color(0xFF3A3D42) : const Color(0xFFE0E2E6))
        : baseScheme.primaryContainer,
    onPrimaryContainer: isGraphite
        ? (dark ? const Color(0xFFECEEF2) : const Color(0xFF1C1E21))
        : baseScheme.onPrimaryContainer,
    surface: baseSurface,
    surfaceContainerLowest: useAmoled
        ? const Color(0xFF000000)
        : baseScheme.surfaceContainerLowest,
    surfaceContainerLow: useAmoled
        ? const Color(0xFF0C0E10)
        : baseScheme.surfaceContainerLow,
    surfaceContainer: useAmoled
        ? const Color(0xFF111417)
        : baseScheme.surfaceContainer,
    surfaceContainerHigh: useAmoled
        ? const Color(0xFF171B1F)
        : baseScheme.surfaceContainerHigh,
    surfaceContainerHighest: useAmoled
        ? const Color(0xFF1E2328)
        : baseScheme.surfaceContainerHighest,
  );

  final semantics = AtelierSemanticColors.fromScheme(
    scheme,
    amoledBlack: useAmoled,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: semantics.tonalSurface,
    extensions: [semantics],
    appBarTheme: AppBarTheme(
      toolbarHeight: 64,
      backgroundColor: semantics.tonalSurface,
      foregroundColor: scheme.onSurface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    cardTheme: CardThemeData(
      color: semantics.tonalCard,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: dark
          ? (useAmoled ? const Color(0xF2121518) : const Color(0xEB1E2226))
          : const Color(0xEBFAF9F6),
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.black.withValues(alpha: dark ? .45 : .16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: InputBorder.none,
      isDense: true,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(StadiumBorder()),
        side: WidgetStateProperty.resolveWith(
          (states) => BorderSide(
            color: states.contains(WidgetState.disabled)
                ? scheme.onSurface.withValues(alpha: .12)
                : scheme.outlineVariant,
            width: 0.75,
          ),
        ),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: semantics.tonalCard,
      selectedColor: scheme.primaryContainer,
      side: BorderSide.none,
      shape: const StadiumBorder(),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        side: WidgetStateProperty.resolveWith(
          (states) => BorderSide(
            color: states.contains(WidgetState.disabled)
                ? scheme.onSurface.withValues(alpha: .12)
                : scheme.outlineVariant,
            width: 0.75,
          ),
        ),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? null
            : states.contains(WidgetState.selected)
            ? scheme.onPrimary
            : scheme.outline,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.disabled)
            ? null
            : states.contains(WidgetState.selected)
            ? primary
            : scheme.surfaceContainerHighest,
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    dividerTheme: DividerThemeData(
      color: semantics.subtleDivider,
      thickness: 1,
      space: 1,
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: semantics.progressRing,
    ),
  );
}
