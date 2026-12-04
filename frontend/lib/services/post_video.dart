import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import 'api_client.dart';

enum PostVideoStatus { checking, uploading, ready, failed }

/// The one video on a post being written or edited.
///
/// A picked video is checked first (100 MB and 60 seconds at most), then
/// uploaded straight to Cloudinary with a ticket from our server
/// (POST /api/upload/video/ticket), so the big file never goes through
/// Railway. Screens listen to it for the progress, and put [publicId] on
/// the post once it's [PostVideoStatus.ready].
///
/// A video the post already has (Edit Post) starts out ready.
class PostVideo extends ChangeNotifier {
  PostVideo.existing({required String publicId, this.posterUrl, this.seconds})
    : file = null,
      _publicId = publicId,
      _status = PostVideoStatus.ready,
      _progress = 1;

  PostVideo.local(XFile this.file)
    : posterUrl = null,
      _status = PostVideoStatus.checking;

  static const int maxSeconds = 60;
  static const int maxBytes = 100 * 1024 * 1024; // Cloudinary's free-plan limit

  /// The picked file (null for a video the post already has).
  final XFile? file;

  /// The cover picture of a video that's already online.
  final String? posterUrl;

  /// Length in seconds, once known.
  double? seconds;

  /// File size in bytes, once known.
  int? bytes;

  /// Shows the first frame of a picked video. Muted, never played here.
  VideoPlayerController? preview;

  PostVideoStatus _status;
  String? _publicId;
  String? _error;
  double _progress = 0;
  http.Client? _client;
  bool _disposed = false;

  PostVideoStatus get status => _status;
  bool get isReady => _status == PostVideoStatus.ready && _publicId != null;
  bool get isBusy =>
      _status == PostVideoStatus.checking ||
      _status == PostVideoStatus.uploading;
  bool get failed => _status == PostVideoStatus.failed;

  /// False when trying the same file again can't help (too long, too big):
  /// the seller has to pick another video.
  bool get canRetry => failed && _canRetry;
  bool _canRetry = true;

  /// The name to save on the post (only when ready).
  String? get publicId => isReady ? _publicId : null;

  /// Why it failed, in words for the seller.
  String? get error => _error;

  /// 0 to 1 while uploading.
  double get progress => _progress;

  /// "0:42", "1:05".
  static String clock(double seconds) {
    final total = seconds.round();
    return '${total ~/ 60}:${(total % 60).toString().padLeft(2, '0')}';
  }

  /// "38 MB", "0.6 MB".
  static String megabytes(int bytes) {
    final mb = bytes / (1024 * 1024);
    return mb >= 10 ? '${mb.round()} MB' : '${mb.toStringAsFixed(1)} MB';
  }

  /// Checks the picked video, then uploads it. Also used for "Try again".
  Future<void> start() async {
    final picked = file;
    if (picked == null || _disposed) return;
    _update(status: PostVideoStatus.checking, error: null, progress: 0);
    try {
      final size = bytes ??= await picked.length();
      if (size > maxBytes) {
        return _fail(
          'This video is ${megabytes(size)}. Videos can be up to 100 MB; please choose a shorter one.',
          retryable: false,
        );
      }
      await _loadPreview(picked);
      final length = seconds;
      if (length != null && length > maxSeconds + 0.5) {
        return _fail(
          'This video is ${clock(length)} long. Videos can be up to $maxSeconds seconds; '
          'please trim it on your phone and add it again.',
          retryable: false,
        );
      }
      await _upload(picked, size);
    } catch (_) {
      if (!_disposed)
        _fail('Something went wrong with this video. Please try again.');
    }
  }

  /// The first frame and the length, from the file on the phone. If the
  /// phone can't open it here, the upload still goes ahead (the server
  /// checks the length too).
  Future<void> _loadPreview(XFile picked) async {
    if (preview != null) return;
    final controller = kIsWeb
        ? VideoPlayerController.networkUrl(Uri.parse(picked.path))
        : VideoPlayerController.file(File(picked.path));
    try {
      await controller.initialize();
      await controller.setVolume(0);
      if (_disposed) {
        await controller.dispose();
        return;
      }
      preview = controller;
      final ms = controller.value.duration.inMilliseconds;
      if (ms > 0) seconds = ms / 1000;
      _notify();
    } catch (_) {
      await controller.dispose();
    }
  }

  Future<void> _upload(XFile picked, int size) async {
    final ticketResponse = await ApiClient.post(
      '/upload/video/ticket',
      auth: true,
    );
    if (_disposed) return;
    final ticket = ticketResponse.data['ticket'];
    if (!ticketResponse.success || ticket is! Map) {
      // Fallback to direct multipart video upload on /upload/video
      _update(status: PostVideoStatus.uploading, progress: 0.2);
      final directRes = await ApiClient.uploadVideo('/upload/video', picked);
      if (_disposed) return;
      if (directRes.success) {
        final publicId = directRes.data['publicId'] ?? directRes.data['videoUrl'];
        if (publicId != null) {
          _publicId = publicId.toString();
          _update(status: PostVideoStatus.ready, progress: 1);
          return;
        }
      }
      return _fail(ticketResponse.message.isNotEmpty ? ticketResponse.message : directRes.message);
    }
    final uploadUrl = ticket['uploadUrl']?.toString() ?? '';
    final name = ticket['publicId']?.toString() ?? '';
    final fields = ticket['fields'];
    if (uploadUrl.isEmpty || name.isEmpty || fields is! Map) {
      return _fail(
        'The server sent an incomplete upload ticket. Please update the app and try again.',
      );
    }

    _update(status: PostVideoStatus.uploading, progress: 0);
    final client = http.Client();
    _client = client;
    try {
      final request = _ProgressRequest(
        Uri.parse(uploadUrl),
        onProgress: (sent, total) {
          if (total > 0) _update(progress: (sent / total).clamp(0.0, 0.99));
        },
      );
      // Every ticket field exactly as the server signed it.
      fields.forEach(
        (key, value) => request.fields[key.toString()] = value.toString(),
      );
      request.files.add(
        http.MultipartFile(
          'file',
          picked.openRead(),
          size,
          filename: picked.name.isNotEmpty ? picked.name : 'video.mp4',
        ),
      );

      final streamed = await client
          .send(request)
          .timeout(const Duration(minutes: 20));
      final response = await http.Response.fromStream(streamed)
          .timeout(const Duration(minutes: 2));
      if (_disposed) return;

      Map<String, dynamic> body = const {};
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) body = decoded;
      } catch (_) {}

      if (response.statusCode < 200 || response.statusCode >= 300) {
        // Cloudinary's own reason, for whoever is debugging (browser console
        // / flutter logs). The seller gets a friendly message below.
        debugPrint(
          'Cloudinary video upload failed (${response.statusCode}): ${response.body}',
        );
        final reason = body['error'] is Map
            ? (body['error']['message']?.toString() ?? '').toLowerCase()
            : '';
        if (reason.contains('file size')) {
          return _fail(
            'This video is too big. Videos can be up to 100 MB.',
            retryable: false,
          );
        }
        if (reason.contains('format')) {
          return _fail(
            "This kind of video file can't be used. Please choose an MP4 or MOV video.",
          );
        }
        return _fail("The video couldn't be uploaded. Please try again.");
      }
      final returnedId = body['public_id']?.toString() ?? '';
      if (returnedId.isEmpty) {
        return _fail("The video couldn't be uploaded. Please try again.");
      }
      // Whatever id Cloudinary actually stored (with dynamic folders it has
      // no "plotpost/videos/" prefix, so the ticket's name may not exist).
      _publicId = returnedId;
      final length = (body['duration'] as num?)?.toDouble();
      if (length != null) seconds = length;
      if ((seconds ?? 0) > maxSeconds + 0.5) {
        return _fail(
          'This video is ${clock(seconds!)} long. Videos can be up to $maxSeconds seconds.',
          retryable: false,
        );
      }
      _update(status: PostVideoStatus.ready, progress: 1);
    } on TimeoutException {
      if (!_disposed)
        _fail('The upload took too long. Check your internet and try again.');
    } on http.ClientException {
      // Also what a cancelled upload throws: nothing to say then.
      if (!_disposed)
        _fail('The upload stopped. Check your internet and try again.');
    } finally {
      client.close();
      if (identical(_client, client)) _client = null;
    }
  }

  void _fail(String message, {bool retryable = true}) {
    _canRetry = retryable;
    _update(status: PostVideoStatus.failed, error: message);
  }

  void _update({
    PostVideoStatus? status,
    Object? error = _keep,
    double? progress,
  }) {
    if (_disposed) return;
    final changed =
        (status != null && status != _status) ||
        !identical(error, _keep) ||
        // Progress only redraws in whole percent steps.
        (progress != null &&
            (progress * 100).floor() != (_progress * 100).floor());
    if (status != null) _status = status;
    if (!identical(error, _keep)) _error = error as String?;
    if (progress != null) _progress = progress;
    if (changed) _notify();
  }

  static const Object _keep = Object();

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  /// Stops any upload and frees the preview. Call when the video is removed
  /// or the screen closes.
  @override
  void dispose() {
    _disposed = true;
    _client?.close();
    preview?.dispose();
    super.dispose();
  }
}

/// A multipart upload that reports how many bytes have been sent.
class _ProgressRequest extends http.MultipartRequest {
  _ProgressRequest(Uri url, {required this.onProgress}) : super('POST', url);

  final void Function(int sent, int total) onProgress;

  @override
  http.ByteStream finalize() {
    final total = contentLength;
    var sent = 0;
    final counted = super.finalize().transform(
      StreamTransformer<List<int>, List<int>>.fromHandlers(
        handleData: (chunk, sink) {
          sent += chunk.length;
          onProgress(sent, total);
          sink.add(chunk);
        },
      ),
    );
    return http.ByteStream(counted);
  }
}
