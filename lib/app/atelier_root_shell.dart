import 'dart:async';

import 'package:flutter/material.dart';

import '../core/navigation/onion_navigation_controller.dart';
import '../core/theme/atelier_semantic_colors.dart';
import '../features/activities/activities.dart';
import '../features/chat/chat.dart';
import '../features/companion/companion.dart';
import '../features/gallery/widgets/image_gallery_panel.dart';
import '../features/saves/widgets/local_saves_panel.dart';
import '../features/settings/settings.dart';
import '../features/stage/stage.dart';
import '../features/voice_asmr/voice_asmr.dart';
import '../src/ai_services.dart';
import '../src/android_companion_runtime.dart';
import '../src/app_controller.dart';
import '../src/app_localization.dart';
import '../src/continuous_asmr_page.dart';
import '../src/foreground_dialog_coordinator.dart';
import '../src/frame_rate_controller.dart';
import '../src/runtime_log.dart';
import '../src/soundscape_controller.dart';
import '../src/update/update_dialog.dart';
import '../src/update/update_models.dart';
import '../src/update/update_runtime.dart';
import 'atelier_adaptive_shell.dart';
import 'platform_layout.dart';

/// Root application shell replacing legacy `AppShell` + `ChatScreen`.
///
/// Hosts:
/// - [AtelierAdaptiveShell] (Mobile Thumb-First / Desktop GNOME HIG)
/// - [AtelierStageCanvas] for ImageSprite / Live2D / Spine rendering
/// - Unified non-modal overlays (Wardrobe/Models, Scene, Activities/ASMR,
///   Local Saves, Image Gallery, Resource Import)
/// - [AtelierSettingsPage] and [CompanionOnboardingFlow]
/// - App lifecycle hooks (session flush, frame rate, soundscape, updates)
class AtelierRootShell extends StatefulWidget {
  const AtelierRootShell({
    super.key,
    required this.controller,
    this.onCharacterReady,
    this.onCharacterLoadFailed,
    this.updateRuntime,
    this.startupUpdateCheckReady = true,
    this.shellModeOverride,
    this.enableLifecycleEffects = true,
  });

  final AppController controller;
  final VoidCallback? onCharacterReady;
  final VoidCallback? onCharacterLoadFailed;
  final UpdateRuntime? updateRuntime;
  final bool startupUpdateCheckReady;
  final AtelierShellMode? shellModeOverride;
  final bool enableLifecycleEffects;

  @override
  State<AtelierRootShell> createState() => _AtelierRootShellState();
}

class _AtelierRootShellState extends State<AtelierRootShell>
    with WidgetsBindingObserver {
  late final OnionNavigationController _navigation;
  late final AtelierChatCoordinator _chat;
  late final PomodoroCompanionController _pomodoro;
  late final BedtimeAsmrController _bedtimeAsmr;
  late final ProactiveCompanionEngine _proactive;
  late final ForegroundDialogCoordinator _dialogCoordinator;
  late final TextEditingController _composerController;
  late final FocusNode _composerFocusNode;

  final SoundscapeController _soundscape = SoundscapeController();
  final AndroidCompanionRuntime _companionRuntime =
      AndroidCompanionRuntime.instance;
  final Set<int> _activePointers = <int>{};

  UpdateRuntime? _updates;
  bool _ownsUpdates = false;
  bool _startupUpdateCheckScheduled = false;
  bool _showOnboarding = false;
  bool _disposed = false;
  String? _companionName;
  CompanionLifeMoment? _currentMoment;

  @override
  void initState() {
    super.initState();
    _navigation = OnionNavigationController();
    _chat = AtelierChatCoordinator(controller: widget.controller);
    _pomodoro = PomodoroCompanionController();
    _bedtimeAsmr = BedtimeAsmrController(
      onVolumeMultiplierChanged: (multiplier) =>
          widget.controller.setVoiceVolume(multiplier),
    );
    _proactive = ProactiveCompanionEngine();
    _dialogCoordinator = ForegroundDialogCoordinator();
    _composerController = TextEditingController();
    _composerFocusNode = FocusNode();
    _updates = widget.updateRuntime;

    _refreshLifeMoment();

    if (widget.enableLifecycleEffects) {
      WidgetsBinding.instance.addObserver(this);
      widget.controller.addListener(_syncCompanionIdentity);
      _syncCompanionIdentity();
      if (_updates == null) {
        unawaited(_initializeUpdates());
      } else {
        _maybeScheduleStartupUpdateCheck();
      }
    }
  }

  @override
  void didUpdateWidget(AtelierRootShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller &&
        widget.enableLifecycleEffects) {
      oldWidget.controller.removeListener(_syncCompanionIdentity);
      widget.controller.addListener(_syncCompanionIdentity);
      _syncCompanionIdentity();
    }
    if (!oldWidget.startupUpdateCheckReady &&
        widget.startupUpdateCheckReady &&
        widget.enableLifecycleEffects) {
      _maybeScheduleStartupUpdateCheck();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    if (widget.enableLifecycleEffects) {
      widget.controller.removeListener(_syncCompanionIdentity);
      WidgetsBinding.instance.removeObserver(this);
      widget.controller.frameRate.setActivity(FrameRateActivity.touch, false);
      unawaited(_soundscape.dispose());
    }
    if (_ownsUpdates) _updates?.dispose();
    _dialogCoordinator.dispose();
    _composerController.dispose();
    _composerFocusNode.dispose();
    _pomodoro.dispose();
    _bedtimeAsmr.dispose();
    _chat.dispose();
    _navigation.dispose();
    super.dispose();
  }

  Future<void> _initializeUpdates() async {
    final runtime = await UpdateRuntime.production();
    if (_disposed) {
      runtime.dispose();
      return;
    }
    _ownsUpdates = true;
    if (mounted) setState(() => _updates = runtime);
    _maybeScheduleStartupUpdateCheck();
  }

  void _maybeScheduleStartupUpdateCheck() {
    if (!widget.startupUpdateCheckReady ||
        _updates == null ||
        _startupUpdateCheckScheduled) {
      return;
    }
    _startupUpdateCheckScheduled = true;
    Future<void>.delayed(const Duration(milliseconds: 700), () async {
      if (_disposed || !widget.startupUpdateCheckReady) return;
      await _updates?.check(trigger: UpdateCheckTrigger.startup);
    });
  }

  void _syncCompanionIdentity({bool force = false}) {
    final name = widget.controller.activeModelId == null
        ? ''
        : widget.controller.activeModelDisplayName;
    if (!force && name == _companionName) return;
    _companionName = name;
    unawaited(_companionRuntime.setCompanionName(name));
  }

  void _refreshLifeMoment() {
    _currentMoment = _proactive.buildLifeMoment(
      characterName: _speakerName(),
      language: widget.controller.interfaceLanguage,
    );
  }

  String _speakerName() {
    final name = widget.controller.activeModelDisplayName.trim();
    if (name.isNotEmpty) return name;
    return widget.controller.interfaceLanguage.text('夥伴', 'Companion', 'パートナー');
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!widget.enableLifecycleEffects) return;
    if (state != AppLifecycleState.resumed) {
      unawaited(
        widget.controller.flushModelSession().catchError((
          Object error,
          StackTrace stack,
        ) {
          RuntimeLog.instance.error('Model package', error, stack);
        }),
      );
      _activePointers.clear();
      widget.controller.frameRate.setActivity(FrameRateActivity.touch, false);
      return;
    }
    _syncCompanionIdentity(force: true);
    if (widget.startupUpdateCheckReady) {
      unawaited(_updates?.check(trigger: UpdateCheckTrigger.foreground));
    }
    widget.controller.frameRate.setMode(
      widget.controller.frameRateMode,
      force: true,
    );
    widget.controller.frameRate.boost(FrameRateActivity.interfaceAnimation);
    _soundscape.invalidate();
    unawaited(_soundscape.sync(widget.controller));
  }

  void _handlePointerDown(PointerDownEvent event) {
    widget.controller.lastUiInteraction = DateTime.now();
    _activePointers.add(event.pointer);
    widget.controller.frameRate.setActivity(FrameRateActivity.touch, true);
  }

  void _handlePointerEnd(PointerEvent event) {
    _activePointers.remove(event.pointer);
    if (_activePointers.isNotEmpty) return;
    widget.controller.frameRate.setActivity(FrameRateActivity.touch, false);
    widget.controller.frameRate.boost(FrameRateActivity.interfaceAnimation);
  }

  void _handleSend() {
    final text = _composerController.text;
    if (text.trim().isEmpty && _chat.pendingAttachments.isEmpty) return;
    _composerController.clear();
    unawaited(_chat.sendMessage(text));
  }

  Future<void> _handleUndo() async {
    final restored = await _chat.undoLastTurn();
    if (restored != null && restored.isNotEmpty && mounted) {
      _composerController.text = restored;
      _composerController.selection = TextSelection.collapsed(
        offset: restored.length,
      );
    }
  }

  Future<void> _toggleContinuousAsmr(bool enable) async {
    if (!enable) {
      widget.controller.setContinuousAsmr(false);
      if (_navigation.activityMode == StageActivityMode.asmr) {
        _navigation.setActivityMode(StageActivityMode.none);
      }
      return;
    }

    await _chat.cancelReply();
    await _chat.stopSpeech();

    final previousMode = widget.controller.ttsVoiceMode;
    final switched = widget.controller.setTtsVoiceMode(TtsVoiceMode.asmr);
    if (!switched) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              widget.controller.interfaceLanguage.text(
                '請先在設定 → 語音與活動中配置 ASMR 語音模型',
                'Configure an ASMR voice model in Settings -> Voice & Activities first.',
                '設定 → 音声とアクティビティで ASMR 音声モデルを設定してください',
              ),
            ),
          ),
        );
      }
      return;
    }

    widget.controller.setContinuousAsmr(true);
    _navigation.setActivityMode(StageActivityMode.asmr);
    try {
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => ContinuousAsmrPage(controller: widget.controller),
        ),
      );
    } finally {
      widget.controller.setContinuousAsmr(false);
      widget.controller.setTtsVoiceMode(previousMode);
      if (_navigation.activityMode == StageActivityMode.asmr &&
          !_bedtimeAsmr.isActive) {
        _navigation.setActivityMode(StageActivityMode.none);
      }
    }
  }

  void _handleOnboardingComplete(OnboardingResult result) {
    final trimmedKey = result.apiKey.trim();
    if (result.endpointPreset.isGemini) {
      widget.controller.configureGemini(
        enabled: true,
        baseUrl: result.baseUrl,
        model: result.modelName,
      );
      if (trimmedKey.isNotEmpty) {
        unawaited(const SecretStore().writeGeminiKey(trimmedKey));
      }
    } else {
      widget.controller.configureAi(
        enabled: true,
        baseUrl: result.baseUrl,
        model: result.modelName,
      );
      if (trimmedKey.isNotEmpty) {
        unawaited(
          const SecretStore().writeOpenAiSlotKeys({
            widget.controller.activeOpenAiSlot: trimmedKey,
          }),
        );
      }
    }
    widget.controller.completeOnboarding(
      personaPresetId: result.personaPresetId,
      personaNote: result.personaNote,
    );
    setState(() => _showOnboarding = false);
    _navigation.setSettingsOpen(false);
  }

  double? _activeActivityProgress() {
    if (_pomodoro.isActive) return _pomodoro.progress;
    if (_bedtimeAsmr.isActive) return _bedtimeAsmr.progress;
    return null;
  }

  StageAtmospherePreset _stageAtmospherePreset() {
    final period = switch (widget.controller.sceneTime) {
      SceneTime.morning => CompanionTimePeriod.morning,
      SceneTime.afternoon => CompanionTimePeriod.afternoon,
      SceneTime.evening => CompanionTimePeriod.evening,
      SceneTime.night => CompanionTimePeriod.lateNight,
    };
    return StageAtmospherePreset.forPeriod(period);
  }

  Widget? _buildComposerAccessory(BuildContext context) {
    final attachments = _chat.pendingAttachments;
    final showActions =
        _chat.isReplying ||
        _chat.canReplayAudio ||
        widget.controller.messages.isNotEmpty;
    if (attachments.isEmpty && !showActions) return null;

    final lang = widget.controller.interfaceLanguage;
    final semantics = AtelierSemanticColors.of(context);
    final theme = Theme.of(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (attachments.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (int i = 0; i < attachments.length; i++) ...[
                  InputChip(
                    avatar: Icon(
                      attachments[i].isImage
                          ? Icons.image_outlined
                          : Icons.insert_drive_file_outlined,
                      size: 16,
                    ),
                    label: Text(
                      attachments[i].name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onDeleted: () => _chat.removePendingAttachment(i),
                  ),
                  const SizedBox(width: 6),
                ],
              ],
            ),
          ),
        if (_chat.isReplying || _chat.canReplayAudio || _chat.lastError != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  if (_chat.isReplying)
                    ActionChip(
                      key: const Key('composer_cancel_reply_chip'),
                      backgroundColor: semantics.tonalElevated.withValues(
                        alpha: 0.9,
                      ),
                      avatar: const Icon(Icons.stop_circle_outlined, size: 16),
                      label: Text(lang.text('停止生成', 'Stop', '停止')),
                      onPressed: () => unawaited(_chat.cancelReply()),
                    ),
                  if (!_chat.isReplying && _chat.canReplayAudio) ...[
                    ActionChip(
                      key: const Key('composer_replay_audio_chip'),
                      backgroundColor: semantics.tonalElevated.withValues(
                        alpha: 0.9,
                      ),
                      avatar: Icon(
                        _chat.isSpeaking
                            ? Icons.volume_off_outlined
                            : Icons.volume_up_outlined,
                        size: 16,
                      ),
                      label: Text(
                        _chat.isSpeaking
                            ? lang.text('停止語音', 'Mute', '停止')
                            : lang.text('重播語音', 'Replay', '再生'),
                      ),
                      onPressed: () => unawaited(
                        _chat.isSpeaking
                            ? _chat.stopSpeech()
                            : _chat.replayLastSpeech(),
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  if (!_chat.isReplying && widget.controller.messages.isNotEmpty)
                    ActionChip(
                      key: const Key('composer_undo_chip'),
                      backgroundColor: semantics.tonalElevated.withValues(
                        alpha: 0.9,
                      ),
                      avatar: const Icon(Icons.undo_rounded, size: 16),
                      label: Text(lang.text('撤回', 'Undo', '取り消す')),
                      onPressed: () => unawaited(_handleUndo()),
                    ),
                  if (_chat.lastError != null) ...[
                    const SizedBox(width: 6),
                    InputChip(
                      backgroundColor: theme.colorScheme.errorContainer,
                      label: Text(
                        _chat.lastError!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: theme.colorScheme.onErrorContainer,
                        ),
                      ),
                      onDeleted: _chat.clearError,
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildOverlayPanel(BuildContext context, StageOverlayPanel panel) {
    final lang = widget.controller.interfaceLanguage;
    return switch (panel) {
      StageOverlayPanel.wardrobe || StageOverlayPanel.characterSwitch =>
        ModelWardrobePanel(
          controller: widget.controller,
          onOpenImport: () =>
              _navigation.toggleOverlayPanel(StageOverlayPanel.importResources),
          onModelChanged: () {
            if (mounted) setState(() => _refreshLifeMoment());
          },
        ),
      StageOverlayPanel.scene => SceneSelectorPanel(
        controller: widget.controller,
        onOpenImport: () =>
            _navigation.toggleOverlayPanel(StageOverlayPanel.importResources),
      ),
      StageOverlayPanel.activities || StageOverlayPanel.asmr =>
        ActivitiesOverlayPanel(
          language: lang,
          pomodoro: _pomodoro,
          bedtimeAsmr: _bedtimeAsmr,
          navigation: _navigation,
          initialTab: panel == StageOverlayPanel.asmr
              ? ActivitiesOverlayTab.bedtimeAsmr
              : ActivitiesOverlayTab.pomodoro,
          continuousAsmrEnabled: widget.controller.continuousAsmr,
          onToggleContinuousAsmr: (value) =>
              unawaited(_toggleContinuousAsmr(value)),
          currentMoment: _currentMoment,
          isGeneratingCandid: _chat.isGeneratingCandid,
          onTriggerCandidSnapshot: _currentMoment?.hasCandidPrompt == true
              ? () => unawaited(
                  _chat.generateImage(
                    _currentMoment!.candidImagePrompt!,
                    isCandid: true,
                  ),
                )
              : null,
          onChatAboutMoment: _currentMoment == null
              ? null
              : () {
                  final caption = _currentMoment!.caption;
                  _navigation.closeOverlayPanel();
                  unawaited(_chat.sendMessage(caption));
                },
          onRefreshMoment: () => setState(_refreshLifeMoment),
          onOpenImageGallery: () =>
              _navigation.toggleOverlayPanel(StageOverlayPanel.imageGallery),
        ),
      StageOverlayPanel.imageGallery => ImageGalleryPanel(
        store: widget.controller.imageGenerationStore,
        language: lang,
        onGeneratePrompt: (prompt) => _chat.generateImage(prompt),
        onRetry: _chat.retryImageTask,
      ),
      StageOverlayPanel.saves => LocalSavesPanel(controller: widget.controller),
      StageOverlayPanel.importResources => ResourceImportPanel(
        controller: widget.controller,
        onImported: (_) {
          if (mounted) setState(() => _refreshLifeMoment());
          _navigation.closeOverlayPanel();
        },
        onSceneImported: (_) {
          _navigation.toggleOverlayPanel(StageOverlayPanel.scene);
        },
      ),
      StageOverlayPanel.none => const SizedBox.shrink(),
    };
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: widget.enableLifecycleEffects ? _handlePointerDown : null,
      onPointerUp: widget.enableLifecycleEffects ? _handlePointerEnd : null,
      onPointerCancel: widget.enableLifecycleEffects ? _handlePointerEnd : null,
      child: AnimatedBuilder(
        animation: Listenable.merge([
          widget.controller,
          _navigation,
          _chat,
          _pomodoro,
          _bedtimeAsmr,
        ]),
        builder: (context, _) {
          if (widget.enableLifecycleEffects) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!_disposed) unawaited(_soundscape.sync(widget.controller));
            });
          }

          final lang = widget.controller.interfaceLanguage;
          final subtitle = _chat.latestAssistantSubtitle();
          final pauseAnimation =
              widget.controller.pauseCharacterAnimationOnFullscreenPages &&
              (_navigation.settingsOpen ||
                  _showOnboarding ||
                  ModalRoute.isCurrentOf(context) == false);

          final stageCanvas = AtelierStageCanvas(
            controller: widget.controller,
            paused: pauseAnimation,
            onOpenImport: () => _navigation.toggleOverlayPanel(
              StageOverlayPanel.importResources,
            ),
            onCharacterReady: widget.onCharacterReady,
            onCharacterLoadFailed: widget.onCharacterLoadFailed,
          );

          return Scaffold(
            resizeToAvoidBottomInset: false,
            body: Stack(
              fit: StackFit.expand,
              children: [
                AtelierAdaptiveShell(
                  shellModeOverride: widget.shellModeOverride,
                  navigation: _navigation,
                  language: lang,
                  stageWidget: stageCanvas,
                  speakerName: _speakerName(),
                  latestDialogue: subtitle.dialogue,
                  latestTranslation: subtitle.translation,
                  messages: widget.controller.messages,
                  userLabel: lang.text('你', 'You', 'あなた'),
                  textController: _composerController,
                  focusNode: _composerFocusNode,
                  onSend: _handleSend,
                  onAttachPressed: () => unawaited(_chat.pickAttachments()),
                  composerAccessory: _buildComposerAccessory(context),
                  overlayBuilder: _buildOverlayPanel,
                  onOpenSettings: () => _navigation.setSettingsOpen(true),
                  leftHanded: widget.controller.leftHandedThumbMode,
                  isBusy: _chat.isReplying,
                  isStreaming: _chat.isStreaming,
                  activityProgress: _activeActivityProgress(),
                  stageAtmosphere: _stageAtmospherePreset(),
                ),
                if (_updates case final updates?)
                  UpdateForegroundHost(
                    runtime: updates,
                    dialogCoordinator: _dialogCoordinator,
                    language: lang,
                  ),
                if (_navigation.settingsOpen)
                  Positioned.fill(
                    child: PopScope(
                      canPop: false,
                      onPopInvokedWithResult: (didPop, _) {
                        if (!didPop) _navigation.setSettingsOpen(false);
                      },
                      child: AtelierSettingsPage(
                        controller: widget.controller,
                        onClose: () => _navigation.setSettingsOpen(false),
                        onRelaunchOnboarding: () =>
                            setState(() => _showOnboarding = true),
                        onOpenRuntimeLogs: () => pushAtelierSettingsSubpage<void>(
                          context: context,
                          builder: (_) => RuntimeLogsSubpage(
                            language: lang,
                            leftHanded: widget.controller.leftHandedThumbMode,
                          ),
                        ),
                        onOpenUpdateCenter: () =>
                            pushAtelierSettingsSubpage<void>(
                              context: context,
                              builder: (_) => UpdateCenterSubpage(
                                runtime: _updates,
                                language: lang,
                                leftHanded:
                                    widget.controller.leftHandedThumbMode,
                              ),
                            ),
                      ),
                    ),
                  ),
                if (_showOnboarding)
                  Positioned.fill(
                    child: PopScope(
                      canPop: false,
                      onPopInvokedWithResult: (didPop, _) {
                        if (!didPop) setState(() => _showOnboarding = false);
                      },
                      child: CompanionOnboardingFlow(
                        language: lang,
                        initialPersonaPresetId:
                            widget.controller.quickPersonaPresetId,
                        initialPersonaNote: widget.controller.quickPersonaNote,
                        onComplete: _handleOnboardingComplete,
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}
