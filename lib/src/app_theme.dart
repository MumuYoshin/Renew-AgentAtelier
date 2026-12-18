import 'package:flutter/material.dart';

import '../core/theme/atelier_theme.dart';
import 'app_localization.dart';

export '../core/theme/atelier_semantic_colors.dart';
export '../core/theme/atelier_theme.dart';

enum AppAccentTheme { jade, amber, ocean, lavender, rose, champagne, graphite }

enum AppTextColor { theme, black, white }

extension AppAccentThemeData on AppAccentTheme {
  String label(AppLanguage language) => switch (this) {
    AppAccentTheme.jade => language.text('翡翠綠', 'Jade', '翡翠'),
    AppAccentTheme.amber => language.text('琥珀橙', 'Amber', '琥珀'),
    AppAccentTheme.ocean => language.text('星海藍', 'Ocean', '星海'),
    AppAccentTheme.lavender => language.text('薰衣紫', 'Lavender', 'ラベンダー'),
    AppAccentTheme.rose => language.text('薔薇粉', 'Rose', 'ローズ'),
    AppAccentTheme.champagne => language.text('香檳金', 'Champagne', 'シャンパン'),
    AppAccentTheme.graphite => language.text('石墨灰', 'Graphite', 'グラファイト'),
  };

  Color get color => switch (this) {
    AppAccentTheme.jade => const Color(0xFF287363),
    AppAccentTheme.amber => const Color(0xFFAF4C20),
    AppAccentTheme.ocean => const Color(0xFF316AA1),
    AppAccentTheme.lavender => const Color(0xFF79549E),
    AppAccentTheme.rose => const Color(0xFFAD4A70),
    AppAccentTheme.champagne => const Color(0xFF84651E),
    AppAccentTheme.graphite => const Color(0xFF59636D),
  };
}

final _themes = <(AppAccentTheme, Brightness, bool), ThemeData>{};

class DialogueAppearance extends ThemeExtension<DialogueAppearance> {
  const DialogueAppearance({
    this.translationOnly = false,
    this.textColor,
    this.fontScale = 1,
  });
  final double fontScale;
  final bool translationOnly;
  final Color? textColor;
  @override
  DialogueAppearance copyWith({bool? translationOnly, Color? textColor}) =>
      DialogueAppearance(
        translationOnly: translationOnly ?? this.translationOnly,
        textColor: textColor ?? this.textColor,
        fontScale: fontScale,
      );
  @override
  DialogueAppearance lerp(covariant DialogueAppearance? other, double t) =>
      other == null
      ? this
      : DialogueAppearance(
          translationOnly: other.translationOnly,
          textColor: Color.lerp(textColor, other.textColor, t),
          fontScale: fontScale + (other.fontScale - fontScale) * t,
        );
}

ThemeData withDialogueAppearance(
  ThemeData theme,
  AppAccentTheme? text,
  bool translationOnly, [
  double fontScale = 1.0,
  AppTextColor textChoice = AppTextColor.theme,
]) {
  final color = textChoice == AppTextColor.black
      ? Colors.black
      : textChoice == AppTextColor.white
      ? Colors.white
      : text == null
      ? null
      : theme.brightness == Brightness.dark
      ? Color.lerp(text.color, Colors.white, 0.65)!
      : text.color;
  return theme.copyWith(
    // Dialogue text preferences must not recolor settings and dialogs.
    extensions: [
      ...theme.extensions.values,
      DialogueAppearance(
        translationOnly: translationOnly,
        textColor: color,
        fontScale: fontScale,
      ),
    ],
  );
}

ThemeData atelierTheme(
  AppAccentTheme accent,
  Brightness brightness, {
  bool amoledBlack = false,
}) => _themes.putIfAbsent(
  (accent, brightness, amoledBlack),
  () => buildAtelierM3ETheme(
    accent: accent,
    brightness: brightness,
    amoledBlack: amoledBlack,
  ),
);
