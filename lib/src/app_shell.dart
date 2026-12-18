import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_controller.dart';
import 'app_identity.dart';
import 'android_companion_runtime.dart';
import 'app_localization.dart';
import 'chat_screen.dart';
import 'frame_rate_controller.dart';
import 'foreground_dialog_coordinator.dart';
import 'glass_ui.dart';
import 'page_navigation.dart';
import 'page_transition_surface.dart';
import 'runtime_log.dart';
import 'settings_screen.dart';
import 'soundscape_controller.dart';
import '../features/companion/companion.dart';
import '../features/settings/settings.dart';
import 'update/update_dialog.dart';
import 'update/update_runtime.dart';
import 'update/update_models.dart';

enum AppDestination {
  chat,
  settings,
  runtimeLogs,
}

extension AppDestinationData on AppDestination {
  String label(AppLanguage language) => switch (this) {
    AppDestination.chat => language.text('角色陪伴', 'Companion', 'キャラクター会話'),
    AppDestination.settings => language.text('設定', 'Settings', '設定'),
    AppDestination.runtimeLogs => language.text('運行日誌', 'Runtime logs', '実行ログ'),
  };

  IconData get icon => switch (this) {
    AppDestination.chat => Icons.chat_bubble_outline,
    AppDestination.settings => Icons.settings_outlined,
    AppDestination.runtimeLogs => Icons.bug_report_outlined,
  };
}

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.controller,
    this.onCharacterReady,
    this.onCharacterLoadFailed,
    this.updateRuntime,
    this.startupUpdateCheckReady = true,
  });

  final AppController controller;
  final VoidCallback? onCharacterReady;
  final VoidCallback? onCharacterLoadFailed;
  final UpdateRuntime? updateRuntime;
  final bool startupUpdateCheckReady;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  late final ForegroundDialogCoordinator _dialogCoordinator;
  UpdateRuntime? _updates;
  bool _ownsUpdates = false;
  bool _startupUpdateCheckScheduled = false;
  bool _disposed = false;
  final _scaffoldKey = GlobalKey<ScaffoldState>();
  final _soundscape = SoundscapeController();
  final _companionRuntime = AndroidCompanionRuntime.instance;
  bool _companionStopped = false;
  final _navigation = PageNavigation(AppDestination.chat);
  AppDestination get _destination => _navigation.current;
  final _settingsKey = GlobalKey<SettingsScreenState>();
  final _runtimeLogsKey = GlobalKey();
  bool _menuOpen = false;
  bool _chatUiHidden = false;
  bool _chatFullscreen = false;
  bool _borderless = false;
  bool _showLegacyAdvancedSettings = false;
  bool _showOnboarding = false;
  late final AnimationController _pageTransition;
  late final AnimationController _pageReveal;
  bool _pageTransitionActive = false;
  bool _revealingPage = false;
  AppDestination? _outgoingDestination;
  final Set<int> _activePointers = <int>{};

  @override
  void initState() {
    super.initState();
    _dialogCoordinator = ForegroundDialogCoordinator();
    _updates = widget.updateRuntime;
    _pageTransition = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    );
    _pageReveal = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    WidgetsBinding.instance.addObserver(this);
    _companionStopped = _companionRuntime.stopRequested;
    _companionRuntime.addListener(_handleCompanionRuntimeChange);
    widget.controller.addListener(_syncCompanionIdentity);
    _syncCompanionIdentity();
    if (_updates == null) {
      unawaited(_initializeUpdates());
    } else {
      _maybeScheduleStartupUpdateCheck();
    }
  }

  @override
  void didUpdateWidget(AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_syncCompanionIdentity);
      widget.controller.addListener(_syncCompanionIdentity);
      _syncCompanionIdentity();
    }
    if (!oldWidget.startupUpdateCheckReady && widget.startupUpdateCheckReady) {
      _maybeScheduleStartupUpdateCheck();
    }
  }

  Future<void> _initializeUpdates() async {
    final runtime = await UpdateRuntime.production();
    if (_disposed) {
      runtime.dispose();
      return;
    }
    _ownsUpdates = true;
    setState(() => _updates = runtime);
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

  String? _companionName;

  void _syncCompanionIdentity({bool force = false}) {
    final name = widget.controller.activeModelId == null
        ? ''
        : widget.controller.activeModelDisplayName;
    if (!force && name == _companionName) return;
    _companionName = name;
    unawaited(_companionRuntime.setCompanionName(name));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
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

  void _handleCompanionRuntimeChange() {
    final stopped = _companionRuntime.stopRequested;
    if (!mounted || stopped == _companionStopped) return;
    _soundscape.invalidate();
    setState(() => _companionStopped = stopped);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_syncCompanionIdentity);
    _disposed = true;
    _companionRuntime.removeListener(_handleCompanionRuntimeChange);
    WidgetsBinding.instance.removeObserver(this);
    _pageTransition.dispose();
    _pageReveal.dispose();
    widget.controller.frameRate.setActivity(FrameRateActivity.touch, false);
    unawaited(_soundscape.dispose());
    if (_ownsUpdates) _updates?.dispose();
    _dialogCoordinator.dispose();
    super.dispose();
  }

  void _openMenu() {
    if (_pageTransitionActive) return;
    widget.controller.frameRate.boost(FrameRateActivity.interfaceAnimation);
    setState(() => _menuOpen = !_menuOpen);
  }

  void _toggleChatUiVisibility() {
    setState(() {
      _chatUiHidden = !_chatUiHidden;
      if (_chatUiHidden) _menuOpen = false;
    });
  }

  void _selectDestination(AppDestination value) {
    if (_pageTransitionActive) return;
    if (value == _destination) {
      if (_menuOpen) setState(() => _menuOpen = false);
      return;
    }
    unawaited(
      _transitionTo(value, () {
        _navigation.select(value);
      }),
    );
  }

  Future<void> _prepareDestination(AppDestination destination) async {}

  Future<void> _transitionTo(
    AppDestination destination,
    VoidCallback changePage,
  ) async {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    setState(() {
      _pageTransitionActive = true;
      _menuOpen = false;
    });
    widget.controller.frameRate.boost(FrameRateActivity.interfaceAnimation);
    try {
      if (!reduceMotion) await _pageTransition.forward();
      if (!mounted) return;
      try {
        await _prepareDestination(destination);
      } on Object catch (error, stackTrace) {
        RuntimeLog.instance.error('Navigation', error, stackTrace);
      }
      if (!mounted) return;
      final previous = _destination;
      setState(() {
        _outgoingDestination = previous;
        changePage();
      });
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted) return;
      setState(() => _revealingPage = true);
      if (!reduceMotion) await _pageReveal.forward();
    } finally {
      if (mounted) {
        _pageTransition.reset();
        _pageReveal.reset();
        setState(() {
          _outgoingDestination = null;
          _revealingPage = false;
          _pageTransitionActive = false;
        });
      }
    }
  }

  void _handleBack() {
    if (_pageTransitionActive) return;
    // One owner handles root back events. Nested PopScopes on the same route
    // would all be notified, potentially closing two levels in one gesture.
    if (_showOnboarding) {
      setState(() => _showOnboarding = false);
      return;
    }
    if (_menuOpen) {
      setState(() => _menuOpen = false);
      return;
    }
    if (_destination == AppDestination.settings) {
      if (_showLegacyAdvancedSettings) {
        if (_settingsKey.currentState?.handleBack() ?? false) {
          return;
        }
        setState(() => _showLegacyAdvancedSettings = false);
        return;
      }
    }
    if (_chatUiHidden) {
      setState(() => _chatUiHidden = false);
      return;
    }
    if (_navigation.canGoBack) {
      unawaited(_transitionTo(_navigation.previous!, _navigation.goBack));
    }
  }

  void _handleOnboardingComplete(OnboardingResult result) {
    if (result.endpointPreset.isGemini) {
      widget.controller.configureGemini(
        enabled: true,
        baseUrl: result.baseUrl,
        model: result.modelName,
      );
    } else {
      widget.controller.configureAi(
        enabled: true,
        baseUrl: result.baseUrl,
        model: result.modelName,
      );
    }
    widget.controller.completeOnboarding(
      personaPresetId: result.personaPresetId,
      personaNote: result.personaNote,
    );
    setState(() {
      _showOnboarding = false;
    });
    if (_destination != AppDestination.chat) {
      _selectDestination(AppDestination.chat);
    }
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

  Widget _buildDestinationPage(AppDestination destination) {
    if (_showOnboarding) {
      return CompanionOnboardingFlow(
        language: widget.controller.interfaceLanguage,
        initialPersonaPresetId: widget.controller.quickPersonaPresetId,
        initialPersonaNote: widget.controller.quickPersonaNote,
        onComplete: _handleOnboardingComplete,
      );
    }
    return switch (destination) {
      AppDestination.chat => const SizedBox.shrink(),
      AppDestination.runtimeLogs => RuntimeLogScreen(
        key: _runtimeLogsKey,
        language: widget.controller.interfaceLanguage,
        liquidGlass: widget.controller.liquidGlassChatUi,
        onMenuPressed: _openMenu,
      ),
      AppDestination.settings => _showLegacyAdvancedSettings
          ? SettingsScreen(
              key: _settingsKey,
              backHandledByShell: true,
              controller: widget.controller,
              onMenuPressed: () =>
                  setState(() => _showLegacyAdvancedSettings = false),
              updateRuntime: _updates,
            )
          : AtelierSettingsPage(
              controller: widget.controller,
              onClose: _handleBack,
              onRelaunchOnboarding: () =>
                  setState(() => _showOnboarding = true),
              onOpenLegacyAdvancedSettings: () =>
                  setState(() => _showLegacyAdvancedSettings = true),
              onOpenRuntimeLogs: () =>
                  _selectDestination(AppDestination.runtimeLogs),
            ),
    };
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _soundscape.sync(widget.controller);
        });
        final displayedDestination = _outgoingDestination ?? _destination;
        final chatDestination = _revealingPage
            ? _destination
            : displayedDestination;
        final overlayDestination = chatDestination == AppDestination.settings;
        final pauseCharacterAnimation =
            widget.controller.pauseCharacterAnimationOnFullscreenPages &&
            (chatDestination != AppDestination.chat ||
                _chatFullscreen ||
                ModalRoute.isCurrentOf(context) == false);
        // Keep chat at a stable tree location so switching pages never
        // disposes its draft, replayable audio, or active performance state.
        final chat = ChatScreen(
          pageActive: chatDestination == AppDestination.chat,
          pauseCharacterAnimation: pauseCharacterAnimation,
          controller: widget.controller,
          updateRuntime: _updates,
          onMenuPressed: _openMenu,
          onSettingsPressed: () => _selectDestination(AppDestination.settings),
          onCharacterReady: widget.onCharacterReady,
          onCharacterLoadFailed: widget.onCharacterLoadFailed,
          hideUi: _chatUiHidden || overlayDestination,
          onFullscreenChanged: (value) => setState(() {
            _chatFullscreen = value;
            if (value) _menuOpen = false;
          }),
        );
        final page = _buildDestinationPage(displayedDestination);
        final incomingPage =
            _outgoingDestination != null && _destination != AppDestination.chat
            ? _buildDestinationPage(_destination)
            : null;
        final content = Stack(
          children: [
            chat,
            if (_updates case final updates?)
              UpdateForegroundHost(
                runtime: updates,
                dialogCoordinator: _dialogCoordinator,
                language: widget.controller.interfaceLanguage,
              ),
            if (displayedDestination != AppDestination.chat)
              Positioned.fill(
                child: _outgoingDestination != null
                    ? AnimatedBuilder(
                        animation: _pageReveal,
                        child: page,
                        builder: (context, child) => Opacity(
                          opacity: 1 - _pageReveal.value,
                          child: child,
                        ),
                      )
                    : page,
              ),
          ],
        );
        final safeTop = MediaQuery.paddingOf(context).top;
        return TickerMode(
          enabled: !widget.controller.continuousAsmr,
          child: PopScope(
            canPop:
                !_pageTransitionActive &&
                !_navigation.canGoBack &&
                !_menuOpen &&
                !_chatUiHidden,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) _handleBack();
            },
            child: Scaffold(
              resizeToAvoidBottomInset: false,
              key: _scaffoldKey,
              body: AnimatedBuilder(
                animation: Listenable.merge([_pageTransition, _pageReveal]),
                child: Column(
                  children: [
                    if (Platform.isWindows && _borderless)
                      _buildWindowControls(),
                    Expanded(
                      child: Listener(
                        behavior: HitTestBehavior.translucent,
                        onPointerDown: _handlePointerDown,
                        onPointerUp: _handlePointerEnd,
                        onPointerCancel: _handlePointerEnd,
                        child: Stack(
                          children: [
                            content,
                            if (displayedDestination == AppDestination.chat &&
                                !_chatFullscreen)
                              Positioned(
                                left: MediaQuery.paddingOf(context).left + 8,
                                top: safeTop + 8,
                                child: GlassIconButton(
                                  liquidGlass:
                                      widget.controller.liquidGlassChatUi,
                                  size: 48,
                                  icon: _chatUiHidden
                                      ? Icons.visibility_rounded
                                      : Icons.visibility_off_rounded,
                                  tooltip: widget.controller.interfaceLanguage
                                      .text(
                                        _chatUiHidden ? '恢复界面' : '隐藏界面',
                                        _chatUiHidden
                                            ? 'Restore interface'
                                            : 'Hide interface',
                                        _chatUiHidden ? 'UIを表示' : 'UIを隠す',
                                      ),
                                  onPressed: _toggleChatUiVisibility,
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                builder: (context, outgoing) => AbsorbPointer(
                  absorbing: _pageTransitionActive,
                  child: PageTransitionSurface(
                    outgoing: outgoing!,
                    incoming: incomingPage == null
                        ? null
                        : Padding(
                            padding: EdgeInsets.only(
                              top: Platform.isWindows && _borderless ? 32 : 0,
                            ),
                            child: incomingPage,
                          ),
                    collapseProgress: _pageTransition.value,
                    revealProgress: _pageReveal.value,
                    active: _pageTransitionActive,
                    loadingIndicator: TickerMode(
                      enabled: true,
                      child: SizedBox.square(
                        dimension: 48,
                        child: CircularProgressIndicator.adaptive(
                          semanticsLabel: widget.controller.interfaceLanguage
                              .text('正在加载', 'Loading', '読み込み中'),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _windowCommand(String method, [Object? argument]) async {
    try {
      await const MethodChannel('agentatelier/window')
          .invokeMethod<void>(method, argument);
      if (mounted && method == 'setBorderless') {
        setState(() => _borderless = argument as bool);
      }
    } on PlatformException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.message ?? error.code)));
      }
    }
  }

  Widget _buildWindowControls() {
    final language = widget.controller.interfaceLanguage;
    return SizedBox(
      height: 32,
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onPanStart: (_) => _windowCommand('startDrag'),
              child: const Center(
                child: Text(appDisplayName, style: TextStyle(fontSize: 12)),
              ),
            ),
          ),
          IconButton(
            iconSize: 16,
            tooltip: language.text('调整大小', 'Resize', 'サイズ変更'),
            onPressed: () => _windowCommand('startResize'),
            icon: const Icon(Icons.open_in_full),
          ),
          IconButton(
            iconSize: 16,
            tooltip: language.text('恢复窗口边框', 'Restore frame', 'ウィンドウ枠を戻す'),
            onPressed: () => _windowCommand('setBorderless', false),
            icon: const Icon(Icons.web_asset),
          ),
          IconButton(
            iconSize: 16,
            tooltip: language.text('最小化', 'Minimize', '最小化'),
            onPressed: () => _windowCommand('minimize'),
            icon: const Icon(Icons.remove),
          ),
          IconButton(
            iconSize: 16,
            tooltip: language.text('关闭', 'Close', '閉じる'),
            onPressed: () => _windowCommand('close'),
            icon: const Icon(Icons.close),
          ),
        ],
      ),
    );
  }
}
