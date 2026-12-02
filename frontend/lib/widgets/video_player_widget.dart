import 'dart:io';

import 'package:chewie/chewie.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

class VideoPlayerWidget extends StatefulWidget {
  const VideoPlayerWidget({
    super.key,
    required this.videoUrl,
    this.autoPlay = false,
    this.looping = false,
    this.aspectRatio,
  });

  final String videoUrl;
  final bool autoPlay;
  final bool looping;
  final double? aspectRatio;

  @override
  State<VideoPlayerWidget> createState() => _VideoPlayerWidgetState();
}

class _VideoPlayerWidgetState extends State<VideoPlayerWidget> {
  VideoPlayerController? _videoPlayerController;
  ChewieController? _chewieController;
  YoutubePlayerController? _youtubePlayerController;

  bool _isInitializing = true;
  bool _isYoutube = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _initializePlayer();
  }

  @override
  void didUpdateWidget(covariant VideoPlayerWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.videoUrl != widget.videoUrl) {
      _disposeControllers();
      _initializePlayer();
    }
  }

  String? _extractYoutubeId(String url) {
    final trimmed = url.trim();
    return YoutubePlayerController.convertUrlToId(trimmed);
  }

  String _formatVideoUrl(String rawUrl) {
    var url = rawUrl.trim();
    if (url.contains('res.cloudinary.com') && url.contains('/video/upload/')) {
      if (!url.toLowerCase().endsWith('.mp4') &&
          !url.toLowerCase().endsWith('.mov') &&
          !url.toLowerCase().endsWith('.webm')) {
        url = '$url.mp4';
      }
    }
    return url;
  }

  Future<void> _initializePlayer() async {
    setState(() {
      _isInitializing = true;
      _errorMessage = null;
    });

    try {
      final url = _formatVideoUrl(widget.videoUrl);
      final youtubeId = _extractYoutubeId(url);

      if (youtubeId != null && youtubeId.isNotEmpty) {
        _isYoutube = true;
        _youtubePlayerController = YoutubePlayerController.fromVideoId(
          videoId: youtubeId,
          autoPlay: widget.autoPlay,
          params: YoutubePlayerParams(
            loop: widget.looping,
            mute: false,
            enableCaption: true,
          ),
        );
        setState(() => _isInitializing = false);
        return;
      }

      _isYoutube = false;
      final isNetwork = url.startsWith('http://') || url.startsWith('https://');

      if (isNetwork) {
        _videoPlayerController = VideoPlayerController.networkUrl(
          Uri.parse(url),
        );
      } else {
        _videoPlayerController = VideoPlayerController.file(File(url));
      }

      await _videoPlayerController!.initialize();

      _chewieController = ChewieController(
        videoPlayerController: _videoPlayerController!,
        aspectRatio:
            widget.aspectRatio ?? _videoPlayerController!.value.aspectRatio,
        autoPlay: widget.autoPlay,
        looping: widget.looping,
        allowFullScreen: true,
        allowMuting: true,
        errorBuilder: (context, errorMessage) {
          return Center(
            child: Text(
              'Could not play video: $errorMessage',
              style: const TextStyle(color: Colors.white),
            ),
          );
        },
      );
    } catch (e) {
      _errorMessage = 'Could not load video player.';
    } finally {
      if (mounted) {
        setState(() => _isInitializing = false);
      }
    }
  }

  void _disposeControllers() {
    _chewieController?.dispose();
    _chewieController = null;
    _videoPlayerController?.dispose();
    _videoPlayerController = null;
    _youtubePlayerController?.close();
    _youtubePlayerController = null;
  }

  @override
  void dispose() {
    _disposeControllers();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isInitializing) {
      return Container(
        color: Colors.black,
        child: const Center(
          child: CircularProgressIndicator(color: Colors.white),
        ),
      );
    }

    if (_isYoutube && _youtubePlayerController != null) {
      // Has its own play/seek controls and fullscreen button.
      return YoutubePlayer(
        controller: _youtubePlayerController!,
        aspectRatio: widget.aspectRatio ?? 16 / 9,
        backgroundColor: Colors.black,
      );
    }

    if (_errorMessage != null || _chewieController == null) {
      return Container(
        color: Colors.black87,
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.error_outline_rounded,
                color: Colors.white,
                size: 42,
              ),
              const SizedBox(height: 8),
              Text(
                _errorMessage ?? 'Error loading video.',
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
            ],
          ),
        ),
      );
    }

    return Chewie(controller: _chewieController!);
  }
}
