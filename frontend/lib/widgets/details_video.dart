import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../services/property_video_playback.dart';
import 'property_image.dart';

/// The property's own video at the top of its details screen: plays with
/// sound, with play / pause, a seek bar, the time, sound on / off and full
/// screen along the bottom. Tapping the video plays or pauses it.
///
/// The player itself is [playback]; this is only its picture, so it can
/// come and go (swiping to a photo, scrolling the top away) without the
/// video starting over.
class DetailsVideo extends StatelessWidget {
  const DetailsVideo({
    super.key,
    required this.playback,
    this.poster,
    required this.fallback,
    required this.onFullScreen,
  });

  final PropertyVideoPlayback playback;

  /// The cover picture, shown until the video starts.
  final String? poster;

  /// Shown when there's no cover picture, or it doesn't load.
  final Widget fallback;

  final VoidCallback onFullScreen;

  @override
  Widget build(BuildContext context) {
    final poster = this.poster;
    return ListenableBuilder(
      listenable: playback,
      builder: (context, _) {
        final controller = playback.controller;
        return Stack(
          fit: StackFit.expand,
          children: [
            if (poster != null && poster.isNotEmpty)
              PropertyImage(
                path: poster,
                fit: BoxFit.cover,
                cacheWidth: 1080,
                errorBuilder: (_, _, _) => fallback,
              )
            else
              fallback,
            if (controller != null && !playback.failed) ...[
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: playback.togglePlay,
                child: Semantics(
                  label: 'Property video',
                  child: FittedBox(
                    fit: BoxFit.cover,
                    clipBehavior: Clip.hardEdge,
                    child: SizedBox(
                      width: controller.value.size.width,
                      height: controller.value.size.height,
                      child: VideoPlayer(controller),
                    ),
                  ),
                ),
              ),
              // Soft shade behind the buttons, so they read on a bright video.
              const IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Color(0x00000000),
                        Color(0x00000000),
                        Color(0x80000000),
                      ],
                      stops: [0, .62, 1],
                    ),
                  ),
                ),
              ),
              Center(
                child: VideoCenterButton(
                  playback: playback,
                  controller: controller,
                ),
              ),
              Positioned(
                left: 4,
                right: 4,
                bottom: 2,
                child: VideoControlBar(
                  playback: playback,
                  controller: controller,
                  fullScreen: false,
                  onFullScreen: onFullScreen,
                ),
              ),
            ] else if (playback.failed)
              Center(child: _VideoProblem(playback: playback))
            else
              const Center(
                child: SizedBox(
                  width: 30,
                  height: 30,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Colors.white,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// The big round button in the middle: play while paused, replay at the
/// end, a spinner while it waits for the connection. Nothing while playing.
class VideoCenterButton extends StatelessWidget {
  const VideoCenterButton({
    super.key,
    required this.playback,
    required this.controller,
  });

  final PropertyVideoPlayback playback;
  final VideoPlayerController controller;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<VideoPlayerValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        if (value.isPlaying) {
          if (!value.isBuffering) return const SizedBox.shrink();
          return const IgnorePointer(
            child: SizedBox(
              width: 34,
              height: 34,
              child: CircularProgressIndicator(
                strokeWidth: 2.5,
                color: Colors.white,
              ),
            ),
          );
        }
        final ended = PropertyVideoPlayback.hasEnded(value);
        return Material(
          color: Colors.black.withValues(alpha: .5),
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: IconButton(
            tooltip: ended ? 'Play again' : 'Play',
            onPressed: playback.togglePlay,
            iconSize: 38,
            padding: const EdgeInsets.all(12),
            color: Colors.white,
            icon: Icon(ended ? Icons.replay_rounded : Icons.play_arrow_rounded),
          ),
        );
      },
    );
  }
}

/// Play / pause, the time, the seek bar, sound and full screen, in a row.
class VideoControlBar extends StatelessWidget {
  const VideoControlBar({
    super.key,
    required this.playback,
    required this.controller,
    required this.fullScreen,
    required this.onFullScreen,
  });

  final PropertyVideoPlayback playback;
  final VideoPlayerController controller;

  /// True in the full-screen player (the last button closes it).
  final bool fullScreen;
  final VoidCallback onFullScreen;

  static String clock(Duration time) {
    final seconds = time.inSeconds;
    return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return IconButtonTheme(
      data: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: Colors.white,
          minimumSize: const Size(44, 44),
        ),
      ),
      child: ValueListenableBuilder<VideoPlayerValue>(
        valueListenable: controller,
        builder: (context, value, _) {
          final ended = PropertyVideoPlayback.hasEnded(value);
          return Row(
            children: [
              IconButton(
                tooltip: value.isPlaying
                    ? 'Pause'
                    : (ended ? 'Play again' : 'Play'),
                onPressed: playback.togglePlay,
                icon: Icon(
                  value.isPlaying
                      ? Icons.pause_rounded
                      : (ended
                            ? Icons.replay_rounded
                            : Icons.play_arrow_rounded),
                ),
              ),
              Text(
                '${clock(value.position)} / ${clock(value.duration)}',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  fontFeatures: [FontFeature.tabularFigures()],
                  shadows: [Shadow(color: Color(0x99000000), blurRadius: 6)],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Semantics(
                  label: 'Seek bar. Drag to move through the video.',
                  child: VideoProgressIndicator(
                    controller,
                    allowScrubbing: true,
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    colors: VideoProgressColors(
                      playedColor: Colors.white,
                      bufferedColor: Colors.white.withValues(alpha: .45),
                      backgroundColor: Colors.white.withValues(alpha: .22),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 2),
              ListenableBuilder(
                listenable: playback,
                builder: (context, _) => IconButton(
                  tooltip: playback.muted ? 'Sound on' : 'Sound off',
                  onPressed: playback.toggleMute,
                  icon: Icon(
                    playback.muted
                        ? Icons.volume_off_rounded
                        : Icons.volume_up_rounded,
                  ),
                ),
              ),
              IconButton(
                tooltip: fullScreen ? 'Exit full screen' : 'Full screen',
                onPressed: onFullScreen,
                icon: Icon(
                  fullScreen
                      ? Icons.fullscreen_exit_rounded
                      : Icons.fullscreen_rounded,
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _VideoProblem extends StatelessWidget {
  const _VideoProblem({required this.playback});

  final PropertyVideoPlayback playback;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: .62),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            "The video didn't load",
            style: TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          const Text(
            'Check your connection.',
            style: TextStyle(color: Colors.white70, fontSize: 12),
          ),
          const SizedBox(height: 6),
          TextButton.icon(
            onPressed: playback.retry,
            style: TextButton.styleFrom(
              foregroundColor: Colors.white,
              minimumSize: const Size(44, 44),
            ),
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Try again'),
          ),
        ],
      ),
    );
  }
}

/// The video on its own, filling the screen (sideways for a wide video).
/// Tap to show or hide the buttons; they hide by themselves while it plays.
///
/// Open it with the details screen's own method, which turns the phone
/// sideways and hides the status bar first, and puts them back after.
class FullScreenVideoScreen extends StatefulWidget {
  const FullScreenVideoScreen({super.key, required this.playback});

  final PropertyVideoPlayback playback;

  @override
  State<FullScreenVideoScreen> createState() => _FullScreenVideoScreenState();
}

class _FullScreenVideoScreenState extends State<FullScreenVideoScreen> {
  bool _controlsShown = true;
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();
    _hideLater();
  }

  /// Hides the buttons after 3 seconds, if it's still playing.
  void _hideLater() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      final playing = widget.playback.controller?.value.isPlaying ?? false;
      if (mounted && playing) setState(() => _controlsShown = false);
    });
  }

  void _toggleControls() {
    setState(() => _controlsShown = !_controlsShown);
    if (_controlsShown) _hideLater();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final playback = widget.playback;
    return Scaffold(
      backgroundColor: Colors.black,
      body: ListenableBuilder(
        listenable: playback,
        builder: (context, _) {
          final controller = playback.controller;
          if (controller == null || playback.failed) {
            return Center(child: _VideoProblem(playback: playback));
          }
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggleControls,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Center(
                  child: AspectRatio(
                    aspectRatio: controller.value.aspectRatio,
                    child: VideoPlayer(controller),
                  ),
                ),
                IgnorePointer(
                  ignoring: !_controlsShown,
                  child: AnimatedOpacity(
                    opacity: _controlsShown ? 1 : 0,
                    duration: const Duration(milliseconds: 200),
                    // Any touch on the buttons keeps them up a little longer.
                    child: Listener(
                      onPointerDown: (_) => _hideLater(),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          const IgnorePointer(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Color(0x66000000),
                                    Color(0x00000000),
                                    Color(0x00000000),
                                    Color(0x8C000000),
                                  ],
                                  stops: [0, .22, .7, 1],
                                ),
                              ),
                            ),
                          ),
                          SafeArea(
                            child: Align(
                              alignment: Alignment.topLeft,
                              child: Padding(
                                padding: const EdgeInsets.all(6),
                                child: IconButton(
                                  tooltip: 'Close full screen',
                                  color: Colors.white,
                                  onPressed: () =>
                                      Navigator.of(context).maybePop(),
                                  icon: const Icon(Icons.close_rounded),
                                ),
                              ),
                            ),
                          ),
                          Center(
                            child: VideoCenterButton(
                              playback: playback,
                              controller: controller,
                            ),
                          ),
                          Align(
                            alignment: Alignment.bottomCenter,
                            child: SafeArea(
                              top: false,
                              minimum: const EdgeInsets.fromLTRB(8, 0, 8, 6),
                              child: VideoControlBar(
                                playback: playback,
                                controller: controller,
                                fullScreen: true,
                                onFullScreen: () =>
                                    Navigator.of(context).maybePop(),
                              ),
                            ),
                          ),
                        ],
                      ),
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
