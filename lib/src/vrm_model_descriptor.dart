import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'character_expression.dart';

/// VRM playback currently uses the offline Android WebView + Three.js bridge.
/// Windows WebView2 support is planned for Phase 5.
bool get vrmPlayerAvailable =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// Saved camera framing offsets relative to the VRM's auto-framed default view.
class VrmCameraPreset {
  const VrmCameraPreset({
    this.yaw = 0.0,
    this.pitch = 0.0,
    this.distanceScale = 1.0,
    this.panX = 0.0,
    this.panY = 0.0,
  });

  static const defaults = VrmCameraPreset();

  /// Horizontal orbit angle in radians around the character.
  final double yaw;

  /// Vertical orbit angle in radians relative to eye level.
  final double pitch;

  /// Multiplier applied to the auto-framed camera distance (`0.35..2.8`).
  final double distanceScale;

  /// Horizontal camera pan offset in meters.
  final double panX;

  /// Vertical camera pan offset in meters.
  final double panY;

  VrmCameraPreset clamped() => VrmCameraPreset(
    yaw: yaw.clamp(-3.14159265, 3.14159265),
    pitch: pitch.clamp(-1.05, 1.05),
    distanceScale: distanceScale.clamp(0.35, 2.8),
    panX: panX.clamp(-1.5, 1.5),
    panY: panY.clamp(-1.5, 1.5),
  );

  Map<String, Object?> toJson() => {
    'yaw': yaw,
    'pitch': pitch,
    'distanceScale': distanceScale,
    'panX': panX,
    'panY': panY,
  };

  factory VrmCameraPreset.fromJson(Object? value) {
    if (value is! Map) return defaults;
    double readNum(String key, double fallback) {
      final raw = value[key];
      return raw is num && raw.isFinite ? raw.toDouble() : fallback;
    }

    return VrmCameraPreset(
      yaw: readNum('yaw', 0.0),
      pitch: readNum('pitch', 0.0),
      distanceScale: readNum('distanceScale', 1.0),
      panX: readNum('panX', 0.0),
      panY: readNum('panY', 0.0),
    ).clamped();
  }

  @override
  bool operator ==(Object other) =>
      other is VrmCameraPreset &&
      (other.yaw - yaw).abs() < 1e-4 &&
      (other.pitch - pitch).abs() < 1e-4 &&
      (other.distanceScale - distanceScale).abs() < 1e-4 &&
      (other.panX - panX).abs() < 1e-4 &&
      (other.panY - panY).abs() < 1e-4;

  @override
  int get hashCode => Object.hash(
    (yaw * 1000).round(),
    (pitch * 1000).round(),
    (distanceScale * 1000).round(),
    (panX * 1000).round(),
    (panY * 1000).round(),
  );
}

class VrmActionCapability {
  const VrmActionCapability({
    required this.semantic,
    required this.vrmaPath,
    required this.description,
  });

  final String semantic;
  final String vrmaPath;
  final String description;

  Map<String, Object?> toJson() => {
    'vrmaPath': vrmaPath,
    'description': description,
  };
}

/// Validated runtime capability descriptor for an imported VRM model.
class VrmModelDescriptor {
  const VrmModelDescriptor({
    required this.modelId,
    required this.label,
    required this.runtimeVersion,
    this.idleVrmaPath,
    this.actions = const {},
    this.expressions = const {},
    this.lipSync = const {},
    this.blinkExpression,
    this.camera = VrmCameraPreset.defaults,
  });

  final String modelId;
  final String label;
  final String runtimeVersion;
  final String? idleVrmaPath;
  final Map<String, VrmActionCapability> actions;
  final Map<CharacterExpression, String> expressions;
  final Map<String, String> lipSync;
  final String? blinkExpression;
  final VrmCameraPreset camera;

  Set<CharacterExpression> get supportedExpressions => {
    CharacterExpression.neutral,
    ...expressions.keys,
  };

  VrmModelDescriptor copyWith({VrmCameraPreset? camera}) => VrmModelDescriptor(
    modelId: modelId,
    label: label,
    runtimeVersion: runtimeVersion,
    idleVrmaPath: idleVrmaPath,
    actions: actions,
    expressions: expressions,
    lipSync: lipSync,
    blinkExpression: blinkExpression,
    camera: camera ?? this.camera,
  );

  Map<String, Object?> toJson() => {
    'schemaVersion': 1,
    'modelId': modelId,
    'label': label,
    'runtimeVersion': runtimeVersion,
    if (idleVrmaPath != null) 'idle': {'vrmaPath': idleVrmaPath},
    'actions': {
      for (final entry in actions.entries) entry.key: entry.value.toJson(),
    },
    'expressions': {
      for (final entry in expressions.entries) entry.key.name: entry.value,
    },
    'lipSync': lipSync,
    if (blinkExpression != null) 'blink': blinkExpression,
    'camera': camera.toJson(),
  };

  static VrmModelDescriptor? tryParse(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      return VrmModelDescriptor.fromJson(decoded);
    } on Object {
      return null;
    }
  }

  factory VrmModelDescriptor.fromJson(Map<Object?, Object?> json) {
    final modelId = (json['modelId'] as String?)?.trim() ?? 'vrm_model';
    final label = (json['label'] as String?)?.trim() ?? modelId;
    final runtimeVersion =
        (json['runtimeVersion'] as String?)?.trim() ?? 'VRM 1.0';

    String? idlePath;
    final rawIdle = json['idle'];
    if (rawIdle is Map && rawIdle['vrmaPath'] is String) {
      final path = (rawIdle['vrmaPath'] as String).trim();
      if (path.isNotEmpty) idlePath = path;
    }

    final actions = <String, VrmActionCapability>{};
    if (json['actions'] case final Map rawActions) {
      for (final entry in rawActions.entries) {
        if (entry.key is! String || entry.value is! Map) continue;
        final row = entry.value as Map;
        final path = (row['vrmaPath'] as String?)?.trim() ?? '';
        if (path.isEmpty) continue;
        final semantic = entry.key as String;
        final description = (row['description'] as String?)?.trim();
        actions[semantic] = VrmActionCapability(
          semantic: semantic,
          vrmaPath: path,
          description: (description == null || description.isEmpty)
              ? semantic
              : description,
        );
      }
    }

    final expressions = <CharacterExpression, String>{};
    if (json['expressions'] case final Map rawExpressions) {
      for (final entry in rawExpressions.entries) {
        if (entry.key is! String || entry.value is! String) continue;
        final target = (entry.value as String).trim();
        if (target.isEmpty) continue;
        for (final expr in CharacterExpression.values) {
          if (expr.name == entry.key) {
            expressions[expr] = target;
            break;
          }
        }
      }
    }

    final lipSync = <String, String>{};
    if (json['lipSync'] case final Map rawLip) {
      for (final entry in rawLip.entries) {
        if (entry.key is String && entry.value is String) {
          final target = (entry.value as String).trim();
          if (target.isNotEmpty) lipSync[entry.key as String] = target;
        }
      }
    }

    final blink = (json['blink'] as String?)?.trim();

    return VrmModelDescriptor(
      modelId: modelId,
      label: label,
      runtimeVersion: runtimeVersion,
      idleVrmaPath: idlePath,
      actions: Map.unmodifiable(actions),
      expressions: Map.unmodifiable(expressions),
      lipSync: Map.unmodifiable(lipSync),
      blinkExpression: (blink == null || blink.isEmpty) ? null : blink,
      camera: VrmCameraPreset.fromJson(json['camera']),
    );
  }
}
