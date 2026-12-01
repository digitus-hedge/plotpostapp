import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:visibility_detector/visibility_detector.dart';

import '../services/feed_videos.dart';
import 'property_image.dart';

/// A video in the feed: shows its cover picture, and plays silently (on a
/// loop) while it's the video most on screen. See [FeedVideos].
///
/// It loads only when it scrolls into view and lets go of the video when it
/// leaves, so only one or two are ever held at once. It pauses when another
/// screen opens on top (such as the property's details) and when the app
/// goes to the background. Taps go to the card, which opens the details.
class FeedVideo extends StatefulWidget {
  const FeedVideo({
    super.key,
    required this.url,
    this.poster,
    required this.fallback,
  });

  /// The MP4 (or other video file) to play.
  final String url;

  /// The cover picture, shown until the video starts.
  final String? poster;

  /// Shown when there's no cover picture, or it doesn't load.
  final Widget fallback;

  @override
  State<FeedVideo> createState() => _FeedVideoState();
}

class _FeedVideoState extends State<FeedVideo> {
  final FeedVideos _feed = FeedVideos.instance;
  late final Key _detectorKey = UniqueKey();

  VideoPlayerController? _controller;
  bool _ready = false;
  bool _failed = false;
  bool _playing =
      false; // allowed to play now (shows the spinner while loading)
  double _visibleFraction = 0;

  // False while another screen covers this one.
  ValueListenable<bool>? _tickerMode;
  bool _screenShown = true;

  bool get _shouldPlay => _screenShown && identical(_feed.active, this);

  @override
  void initState() {
    super.initState();
    _feed.addListener(_sync);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final tickerMode = TickerMode.getNotifier(context);
    if (!identical(tickerMode, _tickerMode)) {
      _tickerMode?.removeListener(_onScreenShownChanged);
      _tickerMode = tickerMode..addListener(_onScreenShownChanged);
      _onScreenShownChanged();
    }
  }

  void _onScreenShownChanged() {
    final shown = _tickerMode?.value ?? true;
    if (shown == _screenShown) return;
    _screenShown = shown;
    // This is told in the middle of a rebuild (a screen opening on top), so
    // play or pause just after the frame instead.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_screenShown) _catchUp();
      _feed.report(this, _screenShown ? _visibleFraction : 0);
      _sync();
    });
  }

  @override
  void didUpdateWidget(covariant FeedVideo oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _release();
      _failed = false;
      if (_visibleFraction > 0.15) _load();
    }
  }

  void _onVisibilityChanged(VisibilityInfo info) {
    if (!mounted) return;
    _visibleFraction = info.visibleFraction;
    _feed.report(this, _screenShown ? _visibleFraction : 0);
    if (_visibleFraction > 0.15) {
      _load();
    } else if (_visibleFraction == 0) {
      _release();
    }
    _sync();
  }

  Future<void> _load() async {
    if (_controller != null || _failed) return;
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(widget.url),
      // Don't stop music or other apps' sound while the video is silent.
      videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
    );
    _controller = controller;
    try {
      await controller.initialize();
      if (!mounted || !identical(_controller, controller)) {
        await controller.dispose();
        return;
      }
      await controller.setLooping(true);
      await controller.setVolume(_feed.muted ? 0 : 1);
      // Carry on from where it got to (here before, or on the details screen).
      final resumeAt = _feed.positionOf(widget.url);
      if (resumeAt != null && resumeAt < controller.value.duration)
        await controller.seekTo(resumeAt);
      controller.addListener(_rememberPosition);
      setState(() => _ready = true);
      _sync();
    } catch (_) {
      if (identical(_controller, controller)) _controller = null;
      await controller.dispose();
      // The cover picture stays; tapping still opens the details.
      if (mounted) setState(() => _failed = true);
    }
  }

  // Only while it plays: once paused, the details screen may be playing it.
  void _rememberPosition() {
    final controller = _controller;
    if (controller != null && controller.value.isPlaying) {
      _feed.rememberPosition(widget.url, controller.value.position);
    }
  }

  /// Back from the details screen: carry on from where the video got to there.
  void _catchUp() {
    final controller = _controller;
    final at = _feed.positionOf(widget.url);
    if (controller == null || !_ready || at == null) return;
    final target = at < controller.value.duration ? at : Duration.zero;
    if ((controller.value.position - target).abs() >
        const Duration(milliseconds: 700)) {
      controller.seekTo(target);
    }
  }

  void _release() {
    final controller = _controller;
    if (controller == null) return;
    controller.removeListener(_rememberPosition);
    _controller = null;
    controller.dispose();
    if (mounted && _ready) {
      setState(() => _ready = false);
    } else {
      _ready = false;
    }
  }

  void _sync() {
    final should = _shouldPlay;
    if (should != _playing && mounted) setState(() => _playing = should);
    final controller = _controller;
    if (controller == null || !_ready) return;
    controller.setVolume(_feed.muted ? 0 : 1);
    if (_shouldPlay) {
      if (!controller.value.isPlaying) controller.play();
    } else if (controller.value.isPlaying) {
      _feed.rememberPosition(widget.url, controller.value.position);
      controller.pause();
    }
  }

  @override
  void dispose() {
    _feed.removeListener(_sync);
    _feed.forget(this);
    _tickerMode?.removeListener(_onScreenShownChanged);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final poster = widget.poster;
    return VisibilityDetector(
      key: _detectorKey,
      onVisibilityChanged: _onVisibilityChanged,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (poster != null && poster.isNotEmpty)
            PropertyImage(
              path: poster,
              fit: BoxFit.cover,
              cacheWidth: 1080,
              errorBuilder: (_, _, _) => widget.fallback,
            )
          else
            widget.fallback,
          if (_ready && controller != null)
            FittedBox(
              fit: BoxFit.cover,
              clipBehavior: Clip.hardEdge,
              child: SizedBox(
                width: controller.value.size.width,
                height: controller.value.size.height,
                child: VideoPlayer(controller),
              ),
            ),
          // Waiting for the video to start: a small spinner, the cover stays.
          if (!_ready && !_failed && _playing)
            const Positioned(
              right: 14,
              top: 64,
              child: SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white70,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
