import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../mpv/mpv.dart';
import '../../services/dlna/dlna_receiver_service.dart';
import '../../services/dlna/dlna_xml.dart';
import '../../services/playback_coordinator.dart';
import '../../services/settings_service.dart';
import '../../utils/app_logger.dart';
import '../../widgets/app_icon.dart';
import '../../widgets/dialog_action_button.dart';
import '../video_player/wakelock_controller.dart';

/// Full-screen Android TV player for DLNA / UPnP cast sessions.
class DlnaCastPlayerScreen extends StatefulWidget {
  const DlnaCastPlayerScreen({
    super.key,
    required this.service,
    required this.initialMedia,
    this.playerFactory,
    this.enableAndroidBackendFallbackOverride,
  });

  static const String routeName = '/dlna_cast_player';

  final DlnaReceiverService service;
  final DlnaMediaMetadata initialMedia;
  @visibleForTesting
  final Player Function({required bool useExoPlayer, required bool hardwareDecoding})? playerFactory;
  @visibleForTesting
  final bool? enableAndroidBackendFallbackOverride;

  @override
  State<DlnaCastPlayerScreen> createState() => _DlnaCastPlayerScreenState();
}

class _DlnaCastPlayerScreenState extends State<DlnaCastPlayerScreen> implements DlnaPlaybackDelegate {
  final FocusNode _rootFocusNode = FocusNode(debugLabel: 'dlna_cast_root');
  final FocusNode _retryFocusNode = FocusNode(debugLabel: 'dlna_cast_retry');
  final FocusNode _exitFocusNode = FocusNode(debugLabel: 'dlna_cast_exit');
  final WakelockController _wakelockController = WakelockController();

  Player? _player;
  PlayerState _playerState = const PlayerState();
  bool _usingExoPlayer = true;
  bool _enableHardwareDecoding = true;
  bool _relayAttemptedForCurrentUri = false;
  bool _backendFallbackAttemptedForCurrentUri = false;
  bool _usingRelayForCurrentUri = false;
  bool _completionReportedForCurrentUri = false;
  bool _hasStartedCurrentUri = false;

  late DlnaMediaMetadata _currentMedia;
  DlnaTransportState _transportState = DlnaTransportState.transitioning;
  int _volume = 100;
  bool _muted = false;
  String? _errorMessage;

  bool _showOverlay = true;
  Timer? _overlayHideTimer;
  bool _disposed = false;
  bool _closing = false;

  final List<StreamSubscription<Object?>> _subscriptions = [];
  int _playerGeneration = 0;
  Future<void> _retiredPlayerFuture = Future<void>.value();

  bool get _isLive =>
      _currentMedia.isLiveHint ||
      (!_playerState.seekable && _playerState.duration <= Duration.zero && _playerState.hasRenderedFrame);

  @override
  void initState() {
    super.initState();
    _currentMedia = widget.initialMedia;

    PlaybackCoordinator.instance.registerVideoSession(
      shutdown: _shutdownPlayerForCoordinator,
      stopAndExit: _stopAndExitForCoordinator,
      playerState: () => _player?.state,
    );

    unawaited(_initialize());
  }

  Future<void> _initialize() async {
    await PlaybackCoordinator.instance.claimVideo();
    if (_disposed || !mounted) return;

    final settings = await SettingsService.getInstance();
    if (_disposed || !mounted) return;

    _enableHardwareDecoding = settings.read(SettingsService.enableHardwareDecoding);
    _usingExoPlayer = Platform.isAndroid ? settings.read(SettingsService.useExoPlayer) : false;

    await _createPlayer(useExoPlayer: _usingExoPlayer);
    if (_disposed || !mounted) return;

    // Attach to DLNA service after the player core is ready; the service syncs
    // the latest URI, pending seek, volume, and desired play/pause state. If
    // this screen was opened directly without a pending service URI, start with
    // initialMedia locally.
    widget.service.attachDelegate(this);
    if (widget.service.currentMedia == null) {
      await _openCurrentMedia(autoPlay: true);
    }
  }

  Future<void> _createPlayer({required bool useExoPlayer}) async {
    final generation = ++_playerGeneration;
    await _disposeCurrentPlayer();
    if (_disposed || generation != _playerGeneration) return;

    final player =
        widget.playerFactory?.call(useExoPlayer: useExoPlayer, hardwareDecoding: _enableHardwareDecoding) ??
        Player(useExoPlayer: useExoPlayer, hardwareDecoding: _enableHardwareDecoding);
    if (_disposed || generation != _playerGeneration) {
      await player.dispose();
      return;
    }

    _player = player;
    _usingExoPlayer = useExoPlayer;
    _playerState = player.state;
    _bindPlayerStreams(player, generation);

    if (!useExoPlayer) {
      final hwdec = _enableHardwareDecoding ? (Platform.isAndroid ? 'mediacodec,mediacodec-copy' : 'auto') : 'no';
      try {
        await player.setProperty('hwdec', hwdec);
      } catch (_) {}
    }

    final effectiveVolume = _muted ? 0.0 : _volume.toDouble();
    try {
      await player.setVolume(effectiveVolume);
    } catch (_) {}

    if (mounted) {
      setState(() {});
    }
  }

  void _bindPlayerStreams(Player player, int generation) {
    _cancelStreamSubscriptions();
    _subscriptions.addAll([
      player.streams.playing.listen((playing) {
        if (_disposed || generation != _playerGeneration) return;
        _playerState = player.state;
        if (playing) {
          _hasStartedCurrentUri = true;
          _errorMessage = null;
          _transportState = DlnaTransportState.playing;
        } else if (_playerState.completed) {
          _transportState = DlnaTransportState.stopped;
        } else if (_transportState != DlnaTransportState.stopped &&
            _transportState != DlnaTransportState.noMediaPresent) {
          _transportState = DlnaTransportState.pausedPlayback;
        }
        _syncWakelock();
        _scheduleOverlayAutoHide();
        widget.service.notifyPlaybackStateChanged();
        if (mounted) setState(() {});
      }),
      player.streams.buffering.listen((buffering) {
        if (_disposed || generation != _playerGeneration) return;
        _playerState = player.state;
        if (buffering && _transportState != DlnaTransportState.stopped) {
          _transportState = DlnaTransportState.transitioning;
        } else if (!buffering && _playerState.playing) {
          _transportState = DlnaTransportState.playing;
        }
        _scheduleOverlayAutoHide();
        widget.service.notifyPlaybackStateChanged();
        if (mounted) setState(() {});
      }),
      player.streams.position.listen((_) {
        if (_disposed || generation != _playerGeneration) return;
        _playerState = player.state;
        if (_showOverlay && mounted) {
          setState(() {});
        }
      }),
      player.streams.duration.listen((_) {
        if (_disposed || generation != _playerGeneration) return;
        _playerState = player.state;
        widget.service.notifyPlaybackStateChanged();
        if (mounted) setState(() {});
      }),
      player.streams.completed.listen((completed) {
        if (_disposed || generation != _playerGeneration) return;
        _playerState = player.state;
        if (completed && !_isLive && _hasStartedCurrentUri && !_completionReportedForCurrentUri) {
          _completionReportedForCurrentUri = true;
          _transportState = DlnaTransportState.stopped;
          _syncWakelock();
          widget.service.handlePlaybackCompleted();
          if (mounted) setState(() {});
        }
      }),
      player.streams.error.listen((error) {
        if (_disposed || generation != _playerGeneration) return;
        unawaited(_handlePlayerError(error.message, generation));
      }),
    ]);
  }

  Future<void> _handlePlayerError(String error, int generation) async {
    if (_disposed || generation != _playerGeneration) return;
    appLogger.w(
      'DLNA player error (exo=$_usingExoPlayer, relay=$_usingRelayForCurrentUri, hasFrame=${_playerState.hasRenderedFrame}): $error',
    );

    if (!_playerState.hasRenderedFrame) {
      if (!_relayAttemptedForCurrentUri) {
        final relayUrl = widget.service.buildLocalRelayUrl(_currentMedia.uri);
        if (relayUrl != null) {
          _relayAttemptedForCurrentUri = true;
          appLogger.i('DLNA retrying via Happy-Eyeballs local relay for ${_currentMedia.displayTitle}');
          await _openCurrentMedia(autoPlay: true, useRelay: true);
          return;
        }
      }

      final allowBackendFallback = widget.enableAndroidBackendFallbackOverride ?? Platform.isAndroid;
      if (allowBackendFallback && !_backendFallbackAttemptedForCurrentUri) {
        _backendFallbackAttemptedForCurrentUri = true;
        final nextUseExo = !_usingExoPlayer;
        appLogger.i(
          'DLNA falling back to ${nextUseExo ? 'ExoPlayer' : 'MPV'} backend for ${_currentMedia.displayTitle}',
        );
        await _createPlayer(useExoPlayer: nextUseExo);
        if (_disposed || generation + 1 != _playerGeneration) return;
        await _openCurrentMedia(autoPlay: true, useRelay: _usingRelayForCurrentUri);
        return;
      }
    }

    _showError(error);
  }

  void _showError(String error) {
    _transportState = DlnaTransportState.stopped;
    _errorMessage = error.trim().isEmpty ? '无法播放该投屏地址' : error;
    _showOverlayNow(autoHide: false);
    _syncWakelock();
    widget.service.notifyPlaybackStateChanged();
    if (mounted) {
      setState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_disposed && mounted && _errorMessage != null) {
          _retryFocusNode.requestFocus();
        }
      });
    }
  }

  Future<void> _openCurrentMedia({required bool autoPlay, bool useRelay = false}) async {
    final player = _player;
    if (_disposed || player == null) return;

    _usingRelayForCurrentUri = useRelay;
    final openUri = useRelay
        ? (widget.service.buildLocalRelayUrl(_currentMedia.uri) ?? _currentMedia.uri)
        : _currentMedia.uri;

    final hadError = _errorMessage != null;
    _errorMessage = null;
    _completionReportedForCurrentUri = false;
    _hasStartedCurrentUri = false;
    _transportState = DlnaTransportState.transitioning;
    _showOverlayNow(autoHide: true);
    widget.service.notifyPlaybackStateChanged();
    if (mounted) {
      setState(() {});
      if (hadError) {
        _rootFocusNode.requestFocus();
      }
    }

    try {
      await player.open(Media(openUri), play: autoPlay, isLive: _currentMedia.isLiveHint);
      if (!autoPlay) {
        _transportState = DlnaTransportState.pausedPlayback;
      }
    } catch (e, st) {
      appLogger.w('DLNA open failed', error: e, stackTrace: st);
      await _handlePlayerError('$e', _playerGeneration);
      return;
    }

    _syncWakelock();
    widget.service.notifyPlaybackStateChanged();
    if (mounted) setState(() {});
  }

  void _retryCurrentMedia() {
    _relayAttemptedForCurrentUri = false;
    _backendFallbackAttemptedForCurrentUri = false;
    unawaited(_openCurrentMedia(autoPlay: true, useRelay: _usingRelayForCurrentUri));
  }

  void _exitFromUser() {
    widget.service.handleLocalUserExit();
    unawaited(_closeRouteIfMounted());
  }

  @override
  DlnaPlaybackSnapshot get snapshot {
    final state = _player?.state ?? _playerState;
    final DlnaTransportState resolvedState;
    if (_transportState == DlnaTransportState.stopped || _transportState == DlnaTransportState.noMediaPresent) {
      resolvedState = _transportState;
    } else if (state.buffering) {
      resolvedState = DlnaTransportState.transitioning;
    } else if (state.isActive) {
      resolvedState = DlnaTransportState.playing;
    } else if (_transportState == DlnaTransportState.transitioning && !state.hasRenderedFrame) {
      resolvedState = DlnaTransportState.transitioning;
    } else {
      resolvedState = DlnaTransportState.pausedPlayback;
    }

    return DlnaPlaybackSnapshot(
      transportState: resolvedState,
      position: state.position,
      duration: _isLive ? Duration.zero : state.duration,
      volume: _volume,
      muted: _muted,
      isLive: _isLive,
      seekable: state.seekable && !_isLive,
    );
  }

  @override
  Future<void> loadMedia(DlnaMediaMetadata media, {required bool autoPlay}) async {
    if (_disposed) return;
    _currentMedia = media;
    _relayAttemptedForCurrentUri = false;
    _backendFallbackAttemptedForCurrentUri = false;
    _usingRelayForCurrentUri = false;
    _completionReportedForCurrentUri = false;
    await _openCurrentMedia(autoPlay: autoPlay);
  }

  @override
  Future<void> play() async {
    final player = _player;
    if (_disposed || player == null) return;
    await player.play();
    _transportState = DlnaTransportState.playing;
    _syncWakelock();
    _showOverlayNow(autoHide: true);
    widget.service.notifyPlaybackStateChanged();
    if (mounted) setState(() {});
  }

  @override
  Future<void> pause() async {
    final player = _player;
    if (_disposed || player == null) return;
    await player.pause();
    _transportState = DlnaTransportState.pausedPlayback;
    _syncWakelock();
    _showOverlayNow(autoHide: false);
    widget.service.notifyPlaybackStateChanged();
    if (mounted) setState(() {});
  }

  @override
  Future<void> stop() async {
    final player = _player;
    _transportState = DlnaTransportState.stopped;
    if (player != null && !_disposed) {
      try {
        await player.stop();
      } catch (_) {}
    }
    _syncWakelock();
    widget.service.notifyPlaybackStateChanged();
    if (mounted) setState(() {});
  }

  @override
  Future<void> seek(Duration position) async {
    final player = _player;
    if (_disposed || player == null || _isLive) return;
    final duration = player.state.duration;
    var target = position.isNegative ? Duration.zero : position;
    if (duration > Duration.zero && target > duration) {
      target = duration;
    }
    await player.seek(target);
    _showOverlayNow(autoHide: true);
    if (mounted) setState(() {});
  }

  @override
  Future<void> setVolume(int volume) async {
    _volume = volume.clamp(0, 100);
    final player = _player;
    if (player != null && !_disposed) {
      await player.setVolume(_muted ? 0.0 : _volume.toDouble());
    }
    _showOverlayNow(autoHide: true);
    widget.service.notifyPlaybackStateChanged();
    if (mounted) setState(() {});
  }

  @override
  Future<void> setMute(bool muted) async {
    _muted = muted;
    final player = _player;
    if (player != null && !_disposed) {
      await player.setVolume(_muted ? 0.0 : _volume.toDouble());
    }
    _showOverlayNow(autoHide: true);
    widget.service.notifyPlaybackStateChanged();
    if (mounted) setState(() {});
  }

  @override
  Future<void> closeScreen() async {
    await _closeRouteIfMounted();
  }

  Future<void> _shutdownPlayerForCoordinator() async {
    await _disposeCurrentPlayer();
  }

  Future<bool> _stopAndExitForCoordinator() async {
    widget.service.handleLocalUserExit();
    await _closeRouteIfMounted();
    return true;
  }

  Future<void> _closeRouteIfMounted() async {
    if (_closing || _disposed || !mounted) return;
    _closing = true;
    final current = _player;
    if (current != null) {
      unawaited(current.setVisible(false).catchError((_) => false));
    }
    final navigator = Navigator.maybeOf(context);
    if (navigator != null && navigator.canPop()) {
      navigator.pop();
    }
  }

  void _syncWakelock() {
    final active = _player?.state.isActive == true && _transportState == DlnaTransportState.playing;
    unawaited(_wakelockController.setEnabled(active));
  }

  void _showOverlayNow({required bool autoHide}) {
    if (!mounted) return;
    if (!_showOverlay) {
      setState(() => _showOverlay = true);
    }
    _overlayHideTimer?.cancel();
    if (autoHide && _errorMessage == null && _transportState == DlnaTransportState.playing) {
      _overlayHideTimer = Timer(const Duration(seconds: 4), () {
        if (mounted && _transportState == DlnaTransportState.playing && _errorMessage == null) {
          setState(() => _showOverlay = false);
        }
      });
    }
  }

  void _scheduleOverlayAutoHide() {
    _overlayHideTimer?.cancel();
    if (_transportState == DlnaTransportState.playing && _errorMessage == null && !_playerState.buffering) {
      _overlayHideTimer = Timer(const Duration(seconds: 4), () {
        if (mounted && _transportState == DlnaTransportState.playing && _errorMessage == null) {
          setState(() => _showOverlay = false);
        }
      });
    } else if (!_showOverlay && mounted) {
      setState(() => _showOverlay = true);
    }
  }

  KeyEventResult _handleKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape || key == LogicalKeyboardKey.goBack) {
      if (event is KeyDownEvent) {
        widget.service.handleLocalUserExit();
        unawaited(_closeRouteIfMounted());
      }
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.mediaStop) {
      if (event is KeyDownEvent) {
        _exitFromUser();
      }
      return KeyEventResult.handled;
    }

    // Let focused DialogActionButtons handle all D-pad / Enter keys when an error card is visible.
    if (_errorMessage != null) {
      return KeyEventResult.ignored;
    }

    if (key == LogicalKeyboardKey.select ||
        key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.space ||
        key == LogicalKeyboardKey.mediaPlayPause) {
      if (event is KeyDownEvent) {
        unawaited(_togglePlayPause());
      }
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.mediaPlay) {
      if (event is KeyDownEvent) unawaited(play());
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.mediaPause) {
      if (event is KeyDownEvent) unawaited(pause());
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.arrowRight || key == LogicalKeyboardKey.mediaFastForward) {
      if (!_isLive) {
        unawaited(seek(_playerState.position + const Duration(seconds: 10)));
      } else {
        _showOverlayNow(autoHide: true);
      }
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.arrowLeft || key == LogicalKeyboardKey.mediaRewind) {
      if (!_isLive) {
        unawaited(seek(_playerState.position - const Duration(seconds: 10)));
      } else {
        _showOverlayNow(autoHide: true);
      }
      return KeyEventResult.handled;
    }

    if (key == LogicalKeyboardKey.arrowUp || key == LogicalKeyboardKey.arrowDown) {
      _showOverlayNow(autoHide: true);
      return KeyEventResult.handled;
    }

    return KeyEventResult.ignored;
  }

  Future<void> _togglePlayPause() async {
    if (_playerState.isActive) {
      await pause();
    } else {
      await play();
    }
  }

  void _cancelStreamSubscriptions() {
    for (final sub in _subscriptions) {
      unawaited(sub.cancel());
    }
    _subscriptions.clear();
  }

  Future<void> _disposeCurrentPlayer() async {
    _cancelStreamSubscriptions();
    final current = _player;
    _player = null;
    if (current != null) {
      try {
        await current.stop();
      } catch (_) {}
      try {
        await current.abandonAudioFocus();
      } catch (_) {}
      try {
        await current.dispose();
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _overlayHideTimer?.cancel();
    _overlayHideTimer = null;
    widget.service.detachDelegate(this);
    unawaited(_wakelockController.setEnabled(false));
    _retiredPlayerFuture = _disposeCurrentPlayer();
    PlaybackCoordinator.instance.unregisterVideoSession(
      _shutdownPlayerForCoordinator,
      retirement: _retiredPlayerFuture,
    );
    _rootFocusNode.dispose();
    _retryFocusNode.dispose();
    _exitFocusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final player = _player;
    final position = _playerState.position;
    final duration = _playerState.duration;
    final isBuffering =
        _playerState.buffering || (_transportState == DlnaTransportState.transitioning && _errorMessage == null);
    final progress = (!_isLive && duration.inMilliseconds > 0)
        ? (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0)
        : 0.0;

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && !_closing) {
          widget.service.handleLocalUserExit();
        }
      },
      child: Scaffold(
        // Android composites the native SurfaceView video plane beneath the Flutter window,
        // so the player Scaffold must remain transparent for hole-punch compositing.
        backgroundColor: Colors.transparent,
        body: Focus(
          focusNode: _rootFocusNode,
          autofocus: true,
          onKeyEvent: _handleKeyEvent,
          child: GestureDetector(
            behavior: HitTestBehavior.translucent,
            onTap: () => _showOverlayNow(autoHide: true),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (player != null && _errorMessage == null)
                  Video(player: player, backgroundColor: Colors.black)
                else
                  const ColoredBox(color: Colors.black),

                // Top header bar
                AnimatedOpacity(
                  opacity: (_showOverlay || _errorMessage != null) ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 200),
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(32, 24, 32, 28),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xCC000000), Colors.transparent],
                        ),
                      ),
                      child: Row(
                        children: [
                          const AppIcon(Symbols.cast_connected_rounded, color: Colors.white, size: 26),
                          const SizedBox(width: 12),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.16),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              'DLNA 投屏',
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          if (_isLive) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.redAccent.withValues(alpha: 0.85),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '直播',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                          const SizedBox(width: 16),
                          Expanded(
                            child: Text(
                              _currentMedia.displayTitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Center buffering or error state
                if (_errorMessage != null)
                  Center(
                    child: Container(
                      constraints: const BoxConstraints(maxWidth: 460),
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: const Color(0xE6141414),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.white24),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const AppIcon(Symbols.error_outline_rounded, color: Colors.orangeAccent, size: 42),
                          const SizedBox(height: 12),
                          Text('投屏播放失败', style: theme.textTheme.titleMedium?.copyWith(color: Colors.white)),
                          const SizedBox(height: 8),
                          Text(
                            _errorMessage!,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(color: Colors.white70),
                          ),
                          const SizedBox(height: 20),
                          FocusTraversalGroup(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                DialogActionButton(
                                  focusNode: _retryFocusNode,
                                  autofocus: true,
                                  isPrimary: true,
                                  icon: const AppIcon(Symbols.refresh_rounded, size: 18),
                                  label: '重试',
                                  onPressed: _retryCurrentMedia,
                                  onNavigateRight: () => _exitFocusNode.requestFocus(),
                                  onBack: _exitFromUser,
                                ),
                                const SizedBox(width: 12),
                                DialogActionButton(
                                  focusNode: _exitFocusNode,
                                  isPrimary: false,
                                  icon: const AppIcon(Symbols.close_rounded, size: 18),
                                  label: '退出',
                                  onPressed: _exitFromUser,
                                  onNavigateLeft: () => _retryFocusNode.requestFocus(),
                                  onBack: _exitFromUser,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (isBuffering)
                  const Center(
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 3.5),
                    ),
                  ),

                // Bottom playback bar
                AnimatedOpacity(
                  opacity: (_showOverlay && _errorMessage == null) ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 200),
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(32, 32, 32, 24),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [Color(0xCC000000), Colors.transparent],
                        ),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (!_isLive)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(3),
                                child: LinearProgressIndicator(
                                  value: progress,
                                  minHeight: 5,
                                  backgroundColor: Colors.white24,
                                  valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
                                ),
                              ),
                            ),
                          Row(
                            children: [
                              AppIcon(
                                _playerState.isActive ? Symbols.pause_rounded : Symbols.play_arrow_rounded,
                                color: Colors.white,
                                size: 28,
                              ),
                              const SizedBox(width: 12),
                              if (!_isLive) ...[
                                Text(
                                  '${formatDlnaDuration(position)} / ${formatDlnaDuration(duration)}',
                                  style: theme.textTheme.bodyMedium?.copyWith(color: Colors.white),
                                ),
                                const SizedBox(width: 16),
                              ],
                              const Spacer(),
                              AppIcon(
                                _muted ? Symbols.volume_off_rounded : Symbols.volume_up_rounded,
                                color: Colors.white70,
                                size: 20,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _muted ? '静音' : '$_volume%',
                                style: theme.textTheme.bodySmall?.copyWith(color: Colors.white70),
                              ),
                              const SizedBox(width: 20),
                              Text(
                                _isLive ? '确认键暂停/播放 · 返回键退出投屏' : '确认键暂停/播放 · 左右键快进/快退 · 返回键退出投屏',
                                style: theme.textTheme.bodySmall?.copyWith(color: Colors.white60),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
