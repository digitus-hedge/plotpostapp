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
  if (!_version.hasMatch(first) && (first.contains(',') || first.contains('_'))) return url;
  // Round up to steps of 200 px, so a few sizes are reused across screens.
  final step = (((width + 199) ~/ 200) * 200).clamp(200, 1600);
  return '${url.substring(0, at + _marker.length)}f_webp,q_auto,c_limit,w_$step/$rest';
}

/// The photo a listing shows: its first photo, or for a YouTube link the
/// video's still frame, or the link itself when it's an image address.
String? listingPhoto(PropertyPost post) {
  if (post.imagePaths.isNotEmpty) return post.imagePaths.first;
  final url = post.socialUrl.trim();
  if (url.isEmpty) return null;
  final uri = Uri.tryParse(url);
  if (uri != null && (uri.host.contains('youtube.com') || uri.host.contains('youtu.be'))) {
    String? videoId;
    if (uri.host.contains('youtu.be')) {
      if (uri.pathSegments.isNotEmpty) videoId = uri.pathSegments.first;
    } else if (uri.pathSegments.contains('shorts') && uri.pathSegments.length >= 2) {
      videoId = uri.pathSegments[uri.pathSegments.indexOf('shorts') + 1];
    } else {
      videoId = uri.queryParameters['v'];
    }
    if (videoId != null && videoId.isNotEmpty) {
      return 'https://img.youtube.com/vi/$videoId/hqdefault.jpg';
    }
  }
  if (url.startsWith('http://') || url.startsWith('https://')) return url;
  return null;
}

/// True for videos: marked as video, or a YouTube, reel, short or watch link.
bool isVideoPost(PropertyPost post) {
  if (post.video) return true;
  final url = post.socialUrl.toLowerCase();
  return url.contains('youtube.com') ||
      url.contains('youtu.be') ||
      url.contains('/reel/') ||
      url.contains('/reels/') ||
      url.contains('/shorts/') ||
      url.contains('/watch');
}
