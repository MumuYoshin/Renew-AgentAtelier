import 'dart:ui';

import '../../../src/character_expression.dart';
import '../../../src/character_performance.dart';

/// Unified rendering backend for the companion stage.
///
/// All three active formats (`imageSprite`, `live2d`, `spine`) are first-class
/// citizens sharing the same expression, touch, and speech contract.
enum StageRenderFormat {
  none,
  imageSprite,
  live2d,
  spine,
  vrm,
}

/// Semantic touch regions shared across image sprites, Live2D, and Spine.
enum StageTouchZone {
  head,
  face,
  body,
  hand,
  other,
}

/// Infers a semantic touch zone from a normalized `(0..1, 0..1)` coordinate
/// inside the character's visual bounds.
StageTouchZone inferStageTouchZone(Offset normalized) {
  final x = normalized.dx.clamp(0.0, 1.0);
  final y = normalized.dy.clamp(0.0, 1.0);
  if (y <= 0.25) return StageTouchZone.head;
  if (y <= 0.43 && x >= 0.28 && x <= 0.72) return StageTouchZone.face;
  if (y > 0.43 && y <= 0.78 && (x < 0.26 || x > 0.74)) {
    return StageTouchZone.hand;
  }
  if (y <= 0.86) return StageTouchZone.body;
  return StageTouchZone.other;
}

/// A touch interaction on the character stage.
class StageTouchEvent {
  const StageTouchEvent({
    required this.zone,
    required this.normalizedPosition,
    required this.timestamp,
    this.isLongPress = false,
  });

  final StageTouchZone zone;
  final Offset normalizedPosition;
  final DateTime timestamp;
  final bool isLongPress;

  bool get isHeadPat => zone == StageTouchZone.head;
}

/// Lightweight floating reaction bubble triggered by stage interactions.
class StageReactionBubble {
  const StageReactionBubble({
    required this.nonce,
    required this.symbol,
    required this.zone,
    this.message,
    this.duration = const Duration(milliseconds: 1600),
  });

  final int nonce;
  final String symbol;
  final StageTouchZone zone;
  final String? message;
  final Duration duration;
}

/// Summary of the active stage renderer's capabilities for prompt building
/// and diagnostics.
class StageCapabilitySummary {
  const StageCapabilitySummary({
    required this.format,
    required this.appearanceId,
    required this.supportedExpressions,
    required this.supportedActions,
    this.isReady = false,
  });

  final StageRenderFormat format;
  final String? appearanceId;
  final Set<CharacterExpression> supportedExpressions;
  final Set<CharacterAction> supportedActions;
  final bool isReady;

  bool get hasMultiExpression => supportedExpressions.length > 1;
}

/// Supported image file extensions for portrait / expression sprite packs.
const supportedSpriteImageExtensions = <String>{
  '.png',
  '.webp',
  '.jpg',
  '.jpeg',
};

/// Returns true when [path] ends with a supported sprite image extension.
bool isSupportedSpriteImagePath(String path) {
  final lower = path.toLowerCase();
  for (final ext in supportedSpriteImageExtensions) {
    if (lower.endsWith(ext)) return true;
  }
  return false;
}

/// Infers a [CharacterExpression] from an image filename (without requiring
/// any manifest file). Supports common English, Traditional/Simplified Chinese,
/// and Japanese emotion keywords.
///
/// Returns `null` if the filename does not match any known emotion keyword
/// (callers may then treat it as the default/neutral base image).
CharacterExpression? inferExpressionFromFilename(String filename) {
  final normalized = filename
      .trim()
      .toLowerCase()
      .replaceAll(RegExp(r'\.[a-z0-9]+$'), '')
      .replaceAll(RegExp(r'[\s\-]+'), '_');
  if (normalized.isEmpty) return null;

  bool hasAny(List<String> keywords) {
    for (final keyword in keywords) {
      if (normalized == keyword ||
          normalized.contains('_$keyword') ||
          normalized.contains('${keyword}_') ||
          normalized.endsWith(keyword) ||
          normalized.startsWith(keyword)) {
        return true;
      }
      // For CJK keywords, substring matching is natural because filenames
      // often omit underscores (e.g. "立繪開心.png").
      if (keyword.runes.any((r) => r > 0x7F) && normalized.contains(keyword)) {
        return true;
      }
    }
    return false;
  }

  // Check more specific emotions before broad ones (e.g. crying before sad,
  // laughing before happy).
  if (hasAny(const [
    'crying',
    'cry',
    'tear',
    'tears',
    'sob',
    '哭',
    '淚',
    '泪',
    '大哭',
    '哭泣',
    '泣き',
  ])) {
    return CharacterExpression.crying;
  }
  if (hasAny(const [
    'laughing',
    'laugh',
    'giggle',
    'haha',
    '大笑',
    '爆笑',
    '笑臉',
    '笑颜',
    '爆笑',
    '笑い',
  ])) {
    return CharacterExpression.laughing;
  }
  if (hasAny(const [
    'happy',
    'smile',
    'joy',
    'glad',
    'cheerful',
    'delight',
    '開心',
    '开心',
    '高興',
    '高兴',
    '微笑',
    '愉快',
    '喜悅',
    '喜悦',
    '嬉しい',
    '笑顔',
  ])) {
    return CharacterExpression.happy;
  }
  if (hasAny(const [
    'angry',
    'mad',
    'upset',
    'furious',
    'annoyed',
    'pout',
    '生氣',
    '生气',
    '憤怒',
    '愤怒',
    '不爽',
    '氣鼓鼓',
    '气鼓鼓',
    '怒り',
  ])) {
    return CharacterExpression.angry;
  }
  if (hasAny(const [
    'sad',
    'sorry',
    'down',
    'gloomy',
    'depressed',
    'lonely',
    '難過',
    '难过',
    '傷心',
    '伤心',
    '悲傷',
    '悲伤',
    '委屈',
    '失落',
    '悲しい',
  ])) {
    return CharacterExpression.sad;
  }
  if (hasAny(const [
    'shy',
    'blush',
    'embarrassed',
    'bashful',
    'flustered',
    '害羞',
    '臉紅',
    '脸红',
    '羞澀',
    '羞涩',
    '不好意思',
    '照れ',
  ])) {
    return CharacterExpression.shy;
  }
  if (hasAny(const [
    'tease',
    'smug',
    'playful',
    'wink',
    'mischievous',
    '調皮',
    '调皮',
    '壞笑',
    '坏笑',
    '得意',
    '眨眼',
    'ドヤ',
  ])) {
    return CharacterExpression.tease;
  }
  if (hasAny(const [
    'cuddle',
    'affection',
    'love',
    'tender',
    'gentle',
    'cozy',
    'sleepy',
    '撒嬌',
    '撒娇',
    '溫柔',
    '温柔',
    '親暱',
    '亲昵',
    '依戀',
    '依恋',
    '甘え',
  ])) {
    return CharacterExpression.cuddle;
  }
  if (hasAny(const [
    'neutral',
    'normal',
    'default',
    'base',
    'idle',
    'stand',
    'standing',
    '默認',
    '默认',
    '預設',
    '预设',
    '普通',
    '平靜',
    '平静',
    '通常',
  ])) {
    return CharacterExpression.neutral;
  }
  return null;
}

/// Persisted metadata and resolved file paths for a user-imported image sprite
/// character (single portrait or multi-expression differential folder/ZIP).
class ImageSpritePack {
  const ImageSpritePack({
    required this.id,
    required this.characterId,
    required this.label,
    required this.directory,
    required this.defaultImagePath,
    this.expressionPaths = const {},
    this.breathingAmplitude = 1.0,
    this.breathingPeriodSeconds = 3.8,
    this.sourceFingerprint,
  });

  final String id;
  final String characterId;
  final String label;
  final String directory;

  /// Absolute path to the fallback/base portrait image.
  final String defaultImagePath;

  /// Absolute paths keyed by [CharacterExpression].
  final Map<CharacterExpression, String> expressionPaths;

  /// Multiplier for idle breathing intensity (`0.0` disables breathing).
  final double breathingAmplitude;

  /// Duration of one full idle breathing cycle in seconds.
  final double breathingPeriodSeconds;

  final String? sourceFingerprint;

  /// Returns the image file path for [expression], falling back to `neutral`
  /// and then [defaultImagePath].
  String resolvePathFor(CharacterExpression expression) {
    return expressionPaths[expression] ??
        expressionPaths[CharacterExpression.neutral] ??
        defaultImagePath;
  }

  /// All expressions backed by a distinct or explicit sprite file.
  Set<CharacterExpression> get availableExpressions => {
    CharacterExpression.neutral,
    ...expressionPaths.keys,
  };

  bool get hasMultipleExpressions => expressionPaths.values.toSet().length > 1;
}
