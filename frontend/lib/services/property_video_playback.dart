import 'package:flutter/widgets.dart';
import 'package:video_player/video_player.dart';

import 'feed_videos.dart';

/// The property's own video on its details screen (an uploaded video, or a
/// link to a video file), with sound.
///
/// The details screen makes one when it opens and disposes it when it
/// closes. The pictures of it ([DetailsVideo] at the top of the screen and
/// [FullScreenVideoScreen]) come and go, so this keeps the player itself:
/// where it got to, the sound setting and whether the person paused it.
///
/// - It starts by itself, carrying on from where the feed card got to, and
///   plays once (at the end, a replay button shows).
/// - It pauses while it's out of sight (swiped to a photo, scrolled up off
///   the screen, another screen on top, the app in the background) and
///   carries on when it's back, unless the person paused it.
/// - Where it gets to is remembered (see [FeedVideos.rememberPosition]), so
///   the feed card carries on from there afterwards.
class PropertyVideoPlayback extends ChangeNotifier with WidgetsBindingObserver {
  PropertyVideoPlayback(this.url) {
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  final String url;

  final FeedVideos _feed = FeedVideos.instance;

  VideoPlayerController? _controller;
  bool _ready = false;
  bool _failed = false;
  bool _muted = false;
  bool _disposed = false;

  bool _userPaused = false; // the person pressed pause: don't start by itself
  bool _endRemembered = false;

  // The reasons it may not play right now.
  bool _shown = true; // on its page, and the top of the screen in view
  bool _screenShown = true; // no other screen on top
  bool _fullScreen = false; // the full-screen player is open (counts as shown)
  bool _appInForeground = true;
  bool _leaving = false; // the details screen is closing

  /// The player, once it has loaded ([ready]).
  VideoPlayerController? get controller => _ready ? _controller : null;

  bool get ready => _ready;
  bool get failed => _failed;
  bool get muted => _muted;

  bool get _canPlay =>
      _appInForeground &&
      !_leaving &&
      (_fullScreen || (_shown && _screenShown));

  /// True when the video has played to the end.
  static bool hasEnded(VideoPlayerValue value) =>
      value.isInitialized &&
      !value.isPlaying &&
      value.duration > Duration.zero &&
      value.position >= value.duration - const Duration(milliseconds: 300);

  Future<void> _load() async {
    final controller = VideoPlayerController.networkUrl(Uri.parse(url));
    _controller = controller;
    try {
      await controller.initialize();
      if (_disposed || !identical(_controller, controller)) {
        await controller.dispose();
        return;
      }
      // Carry on from where the feed card got to (not from the last second).
      final resumeAt = _feed.positionOf(url);
      final length = controller.value.duration;
      if (resumeAt != null &&
          resumeAt > Duration.zero &&
          resumeAt < length - const Duration(seconds: 1)) {
        await controller.seekTo(resumeAt);
      }
      await controller.setVolume(_muted ? 0 : 1);
      if (_disposed) return;
      controller.addListener(_onPlayerChanged);
      _ready = true;
      notifyListeners();
      _sync();
    } catch (_) {
      if (identical(_controller, controller)) _controller = null;
      await controller.dispose();
      if (_disposed) return;
      _failed = true;
      notifyListeners();
    }
  }

  void _onPlayerChanged() {
    final controller = _controller;
    if (controller == null) return;
    final value = controller.value;
    if (value.hasError && !_failed) {
      // The connection dropped part way: offer to try again.
      _remember(value.position);
      _failed = true;
      notifyListeners();
      return;
    }
    if (value.isPlaying) {
      _endRemembered = false;
      _remember(value.position);
    } else if (hasEnded(value) && !_endRemembered) {
      // Played to the end: the feed starts it from the beginning again.
      _endRemembered = true;
      _remember(Duration.zero);
    }
  }

  void _remember(Duration position) => _feed.rememberPosition(url, position);

  /// Plays or pauses, as the reasons above allow.
  void _sync() {
    final controller = _controller;
    if (controller == null || !_ready || _failed) return;
    final value = controller.value;
    if (_canPlay) {
      if (!_userPaused && !value.isPlaying && !hasEnded(value))
        controller.play();
    } else if (value.isPlaying) {
      _remember(value.position);
      controller.pause();
    }
  }

  /// Whether it's on screen: on its page in the gallery, and the top of the
  /// details screen not scrolled away.
  set shown(bool value) {
    if (_shown == value) return;
    _shown = value;
    _sync();
  }

  /// False while another screen (a photo, the seller's profile) is on top.
  set screenShown(bool value) {
    if (_screenShown == value) return;
    _screenShown = value;
    _sync();
  }

  /// True while the full-screen player is open.
  set fullScreen(bool value) {
    if (_fullScreen == value) return;
    _fullScreen = value;
    _sync();
  }

  /// The details screen is closing: stop now (and remember where it got to).
  void leave() {
    _leaving = true;
    _sync();
  }

  /// The play / pause button (and replay, at the end).
  void togglePlay() {
    final controller = _controller;
    if (controller == null || !_ready) return;
    final value = controller.value;
    if (value.isPlaying) {
      _userPaused = true;
      _remember(value.position);
      controller.pause();
    } else {
      _userPaused = false;
      if (hasEnded(value)) controller.seekTo(Duration.zero);
      controller.play();
    }
  }

  void toggleMute() {
    _muted = !_muted;
    _controller?.setVolume(_muted ? 0 : 1);
    notifyListeners();
  }

  /// After it failed to load (or stopped part way): load it again.
  void retry() {
    if (!_failed) return;
    final old = _controller;
    _controller = null;
    old?.removeListener(_onPlayerChanged);
    old?.dispose();
    _failed = false;
    _ready = false;
    notifyListeners();
    _load();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (foreground == _appInForeground) return;
    _appInForeground = foreground;
    _sync();
  }

  @override
  void dispose() {
    _disposed = true;
    WidgetsBinding.instance.removeObserver(this);
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      controller.removeListener(_onPlayerChanged);
      final value = controller.value;
      if (_ready && !hasEnded(value)) _remember(value.position);
      controller.dispose();
    }
    super.dispose();
  }
}
