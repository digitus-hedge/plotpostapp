import '../models/property_post.dart';

/// The sites whose own official player the card can show.
enum EmbedKind {
  youtube,
  facebook,
  instagram,
  x,
  linkedin,
  vimeo,
  dailymotion,
  tiktok,
  threads,
}

/// A post link the card shows with that site's own official player:
/// a YouTube video or Short, a Facebook video or reel, or an Instagram
/// post or reel (Instagram links give no picture otherwise).
class VideoEmbed {
  const VideoEmbed._(
    this.kind,
    this.url, {
    this.youtubeId,
    this.isTall = false,
  });

  final EmbedKind kind;

  /// The link to load (for Instagram, tidied to the post's address).
  final String url;

  /// The 11-character YouTube video ID.
  final String? youtubeId;

  /// A tall video: a YouTube Short or a reel.
  final bool isTall;

  String get siteName => switch (kind) {
    EmbedKind.youtube => 'YouTube',
    EmbedKind.facebook => 'Facebook',
    EmbedKind.instagram => 'Instagram',
    EmbedKind.x => 'X',
    EmbedKind.linkedin => 'LinkedIn',
    EmbedKind.vimeo => 'Vimeo',
    EmbedKind.dailymotion => 'Dailymotion',
    EmbedKind.tiktok => 'TikTok',
    EmbedKind.threads => 'Threads',
  };
}

/// Sites people paste links from, by address, for "From OLX" on the card.
/// Sites with their own player (YouTube, X ...) are named by [embedFor].
const Map<String, String> _linkSites = {
  'olx.in': 'OLX',
  'olx.com': 'OLX',
  '99acres.com': '99acres',
  'magicbricks.com': 'MagicBricks',
  'housing.com': 'Housing.com',
  'nobroker.in': 'NoBroker',
  'quikr.com': 'Quikr',
  'commonfloor.com': 'CommonFloor',
  'squareyards.com': 'Square Yards',
  'makaan.com': 'Makaan',
  'proptiger.com': 'PropTiger',
  'sulekha.com': 'Sulekha',
  'keralarealestate.com': 'Kerala Real Estate',
  'linkedin.com': 'LinkedIn',
  'lnkd.in': 'LinkedIn',
  'threads.net': 'Threads',
  'threads.com': 'Threads',
  'pinterest.com': 'Pinterest',
  'pin.it': 'Pinterest',
  'sharechat.com': 'ShareChat',
  'telegram.me': 'Telegram',
  't.me': 'Telegram',
  'whatsapp.com': 'WhatsApp',
  'wa.me': 'WhatsApp',
  'snapchat.com': 'Snapchat',
};

/// The name of the site a link is from ("OLX", "LinkedIn"), or null.
String? linkSiteName(String link) {
  final uri = Uri.tryParse(link.trim());
  if (uri == null || uri.host.isEmpty) return null;
  final host = uri.host.toLowerCase();
  for (final entry in _linkSites.entries) {
    if (host == entry.key || host.endsWith('.${entry.key}')) return entry.value;
  }
  return null;
}

final _youtubeIdPattern = RegExp(r'^[A-Za-z0-9_-]{11}$');
final _instagramCodePattern = RegExp(r'^[A-Za-z0-9_-]{5,40}$');

/// The official player for a post's link, or null (photo links, other sites).
VideoEmbed? embedFor(PropertyPost post) {
  final raw = post.socialUrl.trim();
  final uri = Uri.tryParse(raw);
  if (uri == null ||
      !(uri.scheme == 'https' || uri.scheme == 'http') ||
      uri.host.isEmpty)
    return null;
  final host = uri.host.toLowerCase().replaceFirst(
    RegExp(r'^(www|m|mobile|web|music)\.'),
    '',
  );
  final parts = uri.pathSegments.where((part) => part.isNotEmpty).toList();

  // YouTube: watch?v=ID, youtu.be/ID, /shorts/ID, /embed/ID, /live/ID
  if (host == 'youtube.com' ||
      host == 'youtu.be' ||
      host == 'youtube-nocookie.com') {
    String? id;
    var tall = false;
    if (host == 'youtu.be') {
      id = parts.isNotEmpty ? parts.first : null;
    } else if (parts.length >= 2 &&
        const ['shorts', 'embed', 'live', 'v'].contains(parts.first)) {
      id = parts[1];
      tall = parts.first == 'shorts';
    } else {
      id = uri.queryParameters['v'];
    }
    if (id == null || !_youtubeIdPattern.hasMatch(id)) return null;
    return VideoEmbed._(EmbedKind.youtube, raw, youtubeId: id, isTall: tall);
  }

  // Facebook videos and reels. Photo posts stay plain links.
  if (host == 'facebook.com' || host == 'fb.watch') {
    final share = parts.length >= 2 && parts.first == 'share' ? parts[1] : '';
    final isVideo =
        host == 'fb.watch' ||
        parts.contains('videos') ||
        parts.contains('reel') ||
        parts.contains('watch') ||
        share == 'v' ||
        share == 'r' ||
        post.video;
    if (!isVideo) return null;
    return VideoEmbed._(
      EmbedKind.facebook,
      raw,
      isTall: parts.contains('reel') || share == 'r',
    );
  }

  // Instagram posts, reels and videos: /p/CODE, /reel/CODE, /reels/CODE, /tv/CODE
  if (host == 'instagram.com') {
    final at = parts.indexWhere(
      (part) => const ['p', 'reel', 'reels', 'tv'].contains(part),
    );
    if (at < 0 || at + 1 >= parts.length) return null;
    final code = parts[at + 1];
    if (!_instagramCodePattern.hasMatch(code)) return null;
    final type = parts[at] == 'reels' ? 'reel' : parts[at];
    return VideoEmbed._(
      EmbedKind.instagram,
      'https://www.instagram.com/$type/$code/',
      isTall: type == 'reel',
    );
  }

  // X (Twitter) posts: x.com/<user>/status/ID, twitter.com/i/status/ID.
  // X doesn't hand out its video files, so the post's own embed is shown
  // and its video plays inside it.
  if (host == 'x.com' || host == 'twitter.com') {
    final at = parts.indexOf('status');
    if (at < 0 || at + 1 >= parts.length) return null;
    final id = parts[at + 1];
    if (!RegExp(r'^\d{5,25}$').hasMatch(id)) return null;
    return VideoEmbed._(EmbedKind.x, 'https://twitter.com/i/status/$id');
  }

  // LinkedIn posts: /posts/<name>-activity-ID-xxxx, /feed/update/urn:li:activity:ID
  // (also share: and ugcPost:). Shown with LinkedIn's embed of the post.
  if (host == 'linkedin.com' || host.endsWith('.linkedin.com')) {
    final text = Uri.decodeComponent(uri.path);
    final urn = RegExp(r'urn:li:(activity|share|ugcPost):(\d{10,25})').firstMatch(text);
    final activity = RegExp(r'-activity-(\d{10,25})').firstMatch(text);
    final String? id;
    if (urn != null) {
      id = 'urn:li:${urn.group(1)}:${urn.group(2)}';
    } else if (activity != null) {
      id = 'urn:li:activity:${activity.group(1)}';
    } else {
      id = null;
    }
    if (id == null) return null;
    return VideoEmbed._(
      EmbedKind.linkedin,
      'https://www.linkedin.com/embed/feed/update/$id',
    );
  }

  // Vimeo: vimeo.com/ID (or /channels/x/ID, player.vimeo.com/video/ID).
  if (host == 'vimeo.com' || host == 'player.vimeo.com') {
    final id = parts.lastWhere(
      (part) => RegExp(r'^\d{5,12}$').hasMatch(part),
      orElse: () => '',
    );
    if (id.isEmpty) return null;
    return VideoEmbed._(
      EmbedKind.vimeo,
      'https://player.vimeo.com/video/$id?playsinline=1&title=0&byline=0',
    );
  }

  // Dailymotion: dailymotion.com/video/xID, dai.ly/xID.
  if (host == 'dailymotion.com' || host == 'dai.ly') {
    final id = host == 'dai.ly'
        ? (parts.isNotEmpty ? parts.first : '')
        : (parts.length >= 2 && parts.first == 'video' ? parts[1] : '');
    final clean = id.split('_').first;
    if (!RegExp(r'^[a-zA-Z0-9]{5,12}$').hasMatch(clean)) return null;
    return VideoEmbed._(
      EmbedKind.dailymotion,
      'https://geo.dailymotion.com/player.html?video=$clean',
    );
  }

  // TikTok: tiktok.com/@user/video/ID.
  if (host == 'tiktok.com') {
    final at = parts.indexOf('video');
    final id = at >= 0 && at + 1 < parts.length ? parts[at + 1] : '';
    if (!RegExp(r'^\d{10,25}$').hasMatch(id)) return null;
    return VideoEmbed._(
      EmbedKind.tiktok,
      'https://www.tiktok.com/player/v1/$id?music_info=0&description=0',
      isTall: true,
    );
  }

  // Threads: threads.net/@user/post/CODE (or threads.com).
  if (host == 'threads.net' || host == 'threads.com') {
    final at = parts.indexOf('post');
    final code = at >= 0 && at + 1 < parts.length ? parts[at + 1] : '';
    if (at < 1 || !_instagramCodePattern.hasMatch(code)) return null;
    return VideoEmbed._(
      EmbedKind.threads,
      'https://www.threads.net/${parts[at - 1]}/post/$code',
    );
  }
  return null;
}
