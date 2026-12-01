// Smaller photos from Cloudinary.
//
// A PlotPost photo address looks like
//   https://res.cloudinary.com/<cloud>/image/upload/v1712345678/plotpost/posts/abc.jpg
// Adding "f_webp,q_auto,c_limit,w_800/" after "upload/" makes Cloudinary send
// a copy at most 800 px wide, as a compressed WebP (which every phone and
// browser Flutter runs on can show). A feed photo drops from a few MB to
// around 100–200 KB. Cloudinary makes each size once and then caches it.

import '../models/property_post.dart';

const _marker = '/image/upload/';
final RegExp _version = RegExp(r'^v\d+$');

/// [url] resized for showing at most [width] pixels wide. Addresses that
/// aren't Cloudinary photos, or that already have their own settings, come
/// back unchanged.
String cloudinarySized(String url, int width) {
  final at = url.indexOf(_marker);
  if (at < 0 || !url.contains('res.cloudinary.com')) return url;
  final rest = url.substring(at + _marker.length);
  final first = rest.split('/').first;
  // Already has settings ("c_fill,w_200"): leave it alone.
  if (!_version.hasMatch(first) && (first.contains(',') || first.contains('_')))
    return url;
  // Round up to steps of 200 px, so a few sizes are reused across screens.
  final step = (((width + 199) ~/ 200) * 200).clamp(200, 1600);
  return '${url.substring(0, at + _marker.length)}f_webp,q_auto,c_limit,w_$step/$rest';
}

/// The photo a listing shows: its first photo, or its uploaded video's cover
/// picture, or for a YouTube link the video's still frame, or the link itself
/// when it's an image address.
String? listingPhoto(PropertyPost post) {
  if (post.imagePaths.isNotEmpty) return post.imagePaths.first;
  if (post.videoPoster.isNotEmpty) return post.videoPoster;
  final url = post.socialUrl.trim();
  if (url.isEmpty) return null;
  final uri = Uri.tryParse(url);
  if (uri != null &&
      (uri.host.contains('youtube.com') || uri.host.contains('youtu.be'))) {
    String? videoId;
    if (uri.host.contains('youtu.be')) {
      if (uri.pathSegments.isNotEmpty) videoId = uri.pathSegments.first;
    } else if (uri.pathSegments.contains('shorts') &&
        uri.pathSegments.length >= 2) {
      videoId = uri.pathSegments[uri.pathSegments.indexOf('shorts') + 1];
    } else {
      videoId = uri.queryParameters['v'];
    }
    if (videoId != null && videoId.isNotEmpty) {
      return 'https://img.youtube.com/vi/$videoId/hqdefault.jpg';
    }
  }
  // A Google Drive video: Drive's own still frame.
  final driveId = _googleDriveFileId(uri);
  if (driveId != null) {
    return 'https://drive.google.com/thumbnail?id=$driveId&sz=w1080';
  }
  // A link to a video file isn't a picture: the card shows its placeholder.
  if (directVideoUrl(url) != null) return null;
  // Nor is an X (Twitter) post page; its embed shows the post itself.
  // Social media web page links (Instagram, Facebook, Twitter) are not direct image files.
  final host = uri?.host.toLowerCase() ?? '';
  if (host.contains('instagram.com') ||
      host.contains('facebook.com') ||
      host == 'x.com' ||
      host == 'twitter.com') {
    return null;
  }
  if (url.startsWith('http://') || url.startsWith('https://')) return url;
  return null;
}

const _videoExtensions = r'\.(mp4|m3u8|webm|mov|m4v|3gp|mkv)$';

/// The file id in a Google Drive link (/file/d/ID/..., open?id=ID, uc?id=ID).
String? _googleDriveFileId(Uri? uri) {
  if (uri == null) return null;
  final host = uri.host.toLowerCase();
  if (host != 'drive.google.com' && host != 'docs.google.com') return null;
  final parts = uri.pathSegments.where((p) => p.isNotEmpty).toList();
  final at = parts.indexOf('d');
  final id = at >= 0 && at + 1 < parts.length
      ? parts[at + 1]
      : uri.queryParameters['id'];
  return id != null && RegExp(r'^[A-Za-z0-9_-]{10,}$').hasMatch(id)
      ? id
      : null;
}

/// A link from another site turned into an address PlotPost's own player can
/// stream, or null. YouTube, Instagram and Facebook use their own players
/// (see embedFor), and sites like Vimeo only allow theirs, so those are null.
///   - a video file: https://example.com/tour.mp4 (.mp4 .mov .webm .m4v .3gp
///     .mkv, or .m3u8 streams)
///   - Google Drive: drive.google.com/file/d/ID/view → Drive's direct download
///     (the file must be shared as "Anyone with the link")
///   - Dropbox: a shared .mp4 / .mov ... link → Dropbox's direct file
///   - Cloudinary: `res.cloudinary.com/<cloud>/video/upload/...`
String? directVideoUrl(String link) {
  final url = link.trim();
  final uri = Uri.tryParse(url);
  if (uri == null ||
      !(uri.scheme == 'https' || uri.scheme == 'http') ||
      uri.host.isEmpty) {
    return null;
  }
  final host = uri.host.toLowerCase();
  final path = uri.path.toLowerCase();

  final driveId = _googleDriveFileId(uri);
  if (driveId != null) {
    return 'https://drive.google.com/uc?export=download&id=$driveId';
  }

  if (host == 'dropbox.com' || host.endsWith('.dropbox.com')) {
    if (!RegExp(_videoExtensions).hasMatch(path)) return null;
    // raw=1 sends the file itself instead of Dropbox's preview page.
    final query = Map<String, String>.from(uri.queryParameters)
      ..remove('dl')
      ..['raw'] = '1';
    return uri.replace(queryParameters: query).toString();
  }

  if (host == 'res.cloudinary.com' && path.contains('/video/upload/')) {
    return url;
  }

  return RegExp(_videoExtensions).hasMatch(path) ? url : null;
}

/// A video PlotPost can play itself, in the feed: the post's uploaded video,
/// or a link straight to a video file (.mp4, .m3u8, .webm, .mov, .m4v).
/// Null for everything else (YouTube, Instagram and Facebook pages).
String? playableVideoUrl(PropertyPost post) {
  if (post.hasUploadedVideo) return post.videoUrl;
  return directVideoUrl(post.socialUrl);
}

/// True for videos: marked as video, a video link PlotPost plays itself, or
/// a YouTube, reel, short or watch link.
bool isVideoPost(PropertyPost post) {
  if (post.video || post.hasUploadedVideo) return true;
  if (directVideoUrl(post.socialUrl) != null) return true;
  final url = post.socialUrl.toLowerCase();
  return url.contains('youtube.com') ||
      url.contains('youtu.be') ||
      url.contains('/reel/') ||
      url.contains('/reels/') ||
      url.contains('/shorts/') ||
      url.contains('/watch');
}
