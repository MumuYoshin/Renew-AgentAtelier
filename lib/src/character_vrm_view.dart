import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show PlatformViewHitTestBehavior;
import 'package:flutter/services.dart';

import '../features/stage/models/stage_models.dart';
import 'character_expression.dart';
import 'runtime_log.dart';
import 'vrm_model_descriptor.dart';

/// Hosts a locally imported VRM 0.x / 1.0 character via the offline WebGL
/// bridge (`agentatelier/vrm`) with classic 3D camera gestures:
/// - 1-finger drag: Orbit (yaw / pitch)
/// - 2-finger pinch: Zoom in / out
/// - 2-finger drag: Pan
/// - Double-tap: Smoothly reset camera to default framing
/// - Single tap: LookAt + semantic stage touch callback
class CharacterVrmView extends StatefulWidget {
  const CharacterVrmView({
    super.key,
    required this.modelDirectory,
    required this.modelFileName,
    this.manifestFileName = 'vrm_manifest.json',
    this.descriptor,
    this.onDescriptor,
    this.expression = CharacterExpression.neutral,
    this.expressionIntensity = 'normal',
    this.action,
    this.actionNonce = 0,
    this.speaking = false,
    this.speechEnergy = 0,
    this.speechEnergyProvider,
    this.paused = false,
    this.onTouch,
    this.onCameraChanged,
    this.onReady,
    this.onLoadFailed,
  });

  final String modelDirectory;
  final String modelFileName;
  final String manifestFileName;
  final VrmModelDescriptor? descriptor;
  final ValueChanged<VrmModelDescriptor?>? onDescriptor;

  final CharacterExpression expression;
  final String expressionIntensity;
  final String? action;
  final int actionNonce;

  final bool speaking;
  final double speechEnergy;
  final double Function()? speechEnergyProvider;
  final bool paused;

  final ValueChanged<StageTouchEvent>? onTouch;
  final ValueChanged<VrmCameraPreset>? onCameraChanged;
  final VoidCallback? onReady;
  final ValueChanged<Object>? onLoadFailed;

  @override
  State<CharacterVrmView> createState() => _CharacterVrmViewState();
}

class _CharacterVrmViewState extends State<CharacterVrmView> {
  MethodChannel? _channel;
  Timer? _speechTimer;
  Timer? _cameraSaveTimer;
  bool _ready = false;
  bool _failed = false;
  String? _errorText;
  double _sampledEnergy = 0;

  VrmCameraPreset _camera = VrmCameraPreset.defaults;
  VrmCameraPreset _gestureStartCamera = VrmCameraPreset.defaults;
  int _gesturePointerCount = 0;

  @override
  void initState() {
    super.initState();
    _loadDescriptorAndCamera();
  }

  Future<void> _loadDescriptorAndCamera() async {
    VrmModelDescriptor? desc = widget.descriptor;
    if (desc == null) {
      try {
        final file = File(
          '${widget.modelDirectory}/${widget.manifestFileName}',
        );
        if (await file.exists()) {
          desc = VrmModelDescriptor.tryParse(await file.readAsString());
        }
      } on Object {
        desc = null;
      }
    }
    if (!mounted) return;
    if (desc != null) {
      _camera = desc.camera;
      widget.onDescriptor?.call(desc);
      if (_ready) {
        unawaited(_pushCamera(_camera, immediate: true));
      }
    }
  }

  @override
  void didUpdateWidget(covariant CharacterVrmView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.modelDirectory != widget.modelDirectory ||
        oldWidget.modelFileName != widget.modelFileName ||
        oldWidget.manifestFileName != widget.manifestFileName) {
      _ready = false;
      _failed = false;
      _errorText = null;
      _camera = VrmCameraPreset.defaults;
      unawaited(_loadDescriptorAndCamera());
      return;
    }
    _syncSpeechTimer();
    if (_ready) {
      unawaited(_pushPerformance());
    }
  }

  @override
  void dispose() {
    _speechTimer?.cancel();
    _cameraSaveTimer?.cancel();
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }

  void _attach(int viewId) {
    _channel = MethodChannel('agentatelier/vrm/$viewId');
    _channel!.setMethodCallHandler((call) async {
      if (!mounted) return;
      if (call.method == 'ready') {
        _ready = true;
        _failed = false;
        _errorText = null;
        await _pushCamera(_camera, immediate: true);
        await _pushPerformance();
        _syncSpeechTimer();
        RuntimeLog.instance.info('VRM', 'VRM 模型已加载：${widget.modelFileName}');
        if (mounted) widget.onReady?.call();
      } else if (call.method == 'error') {
        final msg = '${call.arguments ?? 'VRM load failed'}';
        _failed = true;
        _ready = false;
        _speechTimer?.cancel();
        RuntimeLog.instance.warning('VRM', 'VRM 加载失败：$msg');
        if (mounted) {
          setState(() => _errorText = msg);
          widget.onLoadFailed?.call(StateError(msg));
        }
      }
    });
  }

  void _syncSpeechTimer() {
    if (_ready && !_failed && widget.speaking && !widget.paused) {
      _speechTimer ??= Timer.periodic(const Duration(milliseconds: 50), (_) {
        if (!mounted || !_ready) return;
        final energy =
            (widget.speechEnergyProvider?.call() ?? widget.speechEnergy).clamp(
              0.0,
              1.0,
            );
        if ((energy - _sampledEnergy).abs() >= 0.02) {
          _sampledEnergy = energy;
          unawaited(_pushPerformance());
        }
      });
    } else {
      _speechTimer?.cancel();
      _speechTimer = null;
      if (_sampledEnergy != 0) {
        _sampledEnergy = 0;
        if (_ready) unawaited(_pushPerformance());
      }
    }
  }

  Future<void> _pushPerformance() async {
    final ch = _channel;
    if (ch == null || !_ready) return;
    final energy = widget.speaking
        ? (widget.speechEnergyProvider?.call() ??
                  (_sampledEnergy > 0 ? _sampledEnergy : widget.speechEnergy))
              .clamp(0.0, 1.0)
        : 0.0;
    try {
      await ch.invokeMethod<void>('performance', {
        'expression': widget.expression.name,
        'intensity': widget.expressionIntensity,
        'action': widget.action,
        'actionNonce': widget.actionNonce,
        'speaking': widget.speaking,
        'speechEnergy': energy,
        'paused': widget.paused,
      });
    } on Object {
      // Ignore transient platform channel errors during disposal.
    }
  }

  Future<void> _pushCamera(
    VrmCameraPreset preset, {
    bool immediate = false,
  }) async {
    final ch = _channel;
    if (ch == null || !_ready) return;
    try {
      await ch.invokeMethod<void>('camera', {
        ...preset.clamped().toJson(),
        'immediate': immediate,
      });
    } on Object {
      // Ignore transient errors.
    }
  }

  void _scheduleCameraSave() {
    _cameraSaveTimer?.cancel();
    final snapshot = _camera.clamped();
    _cameraSaveTimer = Timer(const Duration(milliseconds: 400), () {
      if (mounted) widget.onCameraChanged?.call(snapshot);
    });
  }

  void _onScaleStart(ScaleStartDetails details) {
    _gestureStartCamera = _camera;
    _gesturePointerCount = details.pointerCount;
  }

  void _onScaleUpdate(ScaleUpdateDetails details, Size viewport) {
    if (viewport.width <= 0 || viewport.height <= 0) return;

    // If finger count changed mid-gesture, re-anchor so there is no jump.
    if (details.pointerCount != _gesturePointerCount) {
      _gestureStartCamera = _camera;
      _gesturePointerCount = details.pointerCount;
      return;
    }

    if (details.pointerCount == 1) {
      // Single-finger drag: Orbit (yaw & pitch).
      final delta = details.focalPointDelta;
      final dYaw = -(delta.dx / viewport.width) * 3.4;
      final dPitch = (delta.dy / viewport.height) * 2.2;
      _camera = VrmCameraPreset(
        yaw: _camera.yaw + dYaw,
        pitch: _camera.pitch + dPitch,
        distanceScale: _camera.distanceScale,
        panX: _camera.panX,
        panY: _camera.panY,
      ).clamped();
    } else if (details.pointerCount >= 2) {
      // Two-finger pinch: Zoom in/out; two-finger drag: Pan.
      final nextScale = details.scale > 0.01
          ? (_gestureStartCamera.distanceScale / details.scale)
          : _camera.distanceScale;
      final delta = details.focalPointDelta;
      final panFactor = 1.15 * _camera.distanceScale;
      final dPanX = -(delta.dx / viewport.width) * panFactor;
      final dPanY = (delta.dy / viewport.height) * panFactor;
      _camera = VrmCameraPreset(
        yaw: _camera.yaw,
        pitch: _camera.pitch,
        distanceScale: nextScale,
        panX: _camera.panX + dPanX,
        panY: _camera.panY + dPanY,
      ).clamped();
    }

    unawaited(_pushCamera(_camera));
  }

  void _onScaleEnd(ScaleEndDetails details) {
    _gesturePointerCount = 0;
    _scheduleCameraSave();
  }

  void _onDoubleTap() {
    _camera = VrmCameraPreset.defaults;
    if (_ready) {
      unawaited(_channel?.invokeMethod<void>('resetCamera'));
    }
    _scheduleCameraSave();
  }

  void _onTapUp(TapUpDetails details, Size viewport) {
    if (viewport.width <= 0 || viewport.height <= 0) return;
    final nx = (details.localPosition.dx / viewport.width).clamp(0.0, 1.0);
    final ny = (details.localPosition.dy / viewport.height).clamp(0.0, 1.0);
    if (_ready) {
      unawaited(_channel?.invokeMethod<void>('lookAt', {'x': nx, 'y': ny}));
    }
    widget.onTouch?.call(
      StageTouchEvent(
        zone: inferStageTouchZone(Offset(nx, ny)),
        normalizedPosition: Offset(nx, ny),
        timestamp: DateTime.now(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!vrmPlayerAvailable) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(20),
          child: Text(
            '此平台尚未支援 VRM 3D 播放（目前支援 Android，Windows WebView2 規劃中）',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    if (_errorText != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Text('VRM 模型載入失敗：$_errorText', textAlign: TextAlign.center),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = Size(constraints.maxWidth, constraints.maxHeight);
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTapUp: (details) => _onTapUp(details, viewport),
          onDoubleTap: _onDoubleTap,
          onScaleStart: _onScaleStart,
          onScaleUpdate: (details) => _onScaleUpdate(details, viewport),
          onScaleEnd: _onScaleEnd,
          child: AndroidView(
            key: ValueKey('${widget.modelDirectory}/${widget.modelFileName}'),
            viewType: 'agentatelier/vrm',
            creationParams: {
              'modelDirectory': widget.modelDirectory,
              'modelFileName': widget.modelFileName,
              'manifestFileName': widget.manifestFileName,
            },
            creationParamsCodec: const StandardMessageCodec(),
            onPlatformViewCreated: _attach,
            // Flutter GestureDetector owns orbit/zoom/pan/double-tap/tap so
            // overlays and drawers never fight with WebView touch interception.
            hitTestBehavior: PlatformViewHitTestBehavior.transparent,
          ),
        );
      },
    );
  }
}
