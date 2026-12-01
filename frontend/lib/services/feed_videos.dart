import 'package:flutter/widgets.dart';
import 'package:visibility_detector/visibility_detector.dart';

/// Decides which feed video may play, like Instagram:
///
/// - only the video most on screen, and only once at least 60% of it shows;
/// - one at a time (the others pause);
/// - none while the app is in the background.
///
/// It also keeps the sound setting for every feed video: silent to start,
/// and once someone turns the sound on, the next videos play with sound
/// until they turn it off again.
///
/// Feed videos report how much of them is visible; they listen to this to
/// know when to play, pause or change the volume.
class FeedVideos extends ChangeNotifier with WidgetsBindingObserver {
  FeedVideos._() {
    WidgetsBinding.instance.addObserver(this);
    // Notice scrolling quickly, so the next video starts without a pause.
    VisibilityDetectorController.instance.updateInterval = const Duration(
      milliseconds: 150,
    );
  }

  static final FeedVideos instance = FeedVideos._();

  /// At least this much of a video must be on screen before it plays.
  static const double playFrom = 0.6;

  final Map<Object, double> _visible = {};
  Object? _active;
  bool _appInForeground = true;
  bool _muted = true;

  /// The video allowed to play now (null = none).
  Object? get active => _appInForeground ? _active : null;

  bool get muted => _muted;

  /// A video says how much of it is on screen (0 = not at all).
  void report(Object video, double visibleFraction) {
    if (visibleFraction <= 0) {
      if (_visible.remove(video) == null) return;
    } else {
      if (_visible[video] == visibleFraction) return;
      _visible[video] = visibleFraction;
    }
    _choose();
  }

  /// A video left the screen for good (its card was closed or scrolled far away).
  void forget(Object video) {
    if (_visible.remove(video) != null || identical(_active, video)) _choose();
  }

  void _choose() {
    Object? best;
    var bestFraction = playFrom;
    _visible.forEach((video, fraction) {
      if (fraction >= bestFraction) {
        best = video;
        bestFraction = fraction;
      }
    });
    // Keep the playing video while it's still mostly on screen, unless
    // another one is clearly more visible (no flicking between two).
    final current = _active;
    final currentFraction = current == null ? 0.0 : (_visible[current] ?? 0.0);
    if (current != null &&
        currentFraction >= playFrom &&
        !identical(best, current)) {
      if (bestFraction < currentFraction + 0.15) best = current;
    }
    if (!identical(best, _active)) {
      _active = best;
      notifyListeners();
    }
  }

  void setMuted(bool value) {
    if (_muted == value) return;
    _muted = value;
    notifyListeners();
  }

  // Where each video got to, so the details screen carries on from the
  // feed (and the feed from the details screen). The last 40 videos only.
  final Map<String, Duration> _positions = {};

  void rememberPosition(String url, Duration position) {
    _positions.remove(url);
    _positions[url] = position;
    if (_positions.length > 40) _positions.remove(_positions.keys.first);
  }

  Duration? positionOf(String url) => _positions[url];

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final foreground = state == AppLifecycleState.resumed;
    if (foreground == _appInForeground) return;
    _appInForeground = foreground;
    notifyListeners();
  }
}
