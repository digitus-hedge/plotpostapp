import 'package:http/http.dart' as http;

/// Facebook "share" links (facebook.com/share/v/..., /share/r/..., fb.watch/...)
/// only redirect to the real video (facebook.com/reel/ID or /videos/ID), and
/// Facebook's player needs the real address. This follows that one redirect.
bool isFacebookShareLink(String link) {
  final uri = Uri.tryParse(link.trim());
  if (uri == null) return false;
  final host = uri.host.toLowerCase().replaceFirst(RegExp(r'^(www|m|web)\.'), '');
  if (host == 'fb.watch') return true;
  return host == 'facebook.com' &&
      uri.pathSegments.isNotEmpty &&
      uri.pathSegments.first == 'share';
}

final Map<String, String> _resolved = {};

/// The real Facebook video address for [link] (without tracking parameters),
/// or [link] itself when it isn't a share link or can't be resolved.
Future<String> resolveFacebookLink(String link) async {
  final trimmed = link.trim();
  if (!isFacebookShareLink(trimmed)) return trimmed;
  final cached = _resolved[trimmed];
  if (cached != null) return cached;

  var result = trimmed;
  final client = http.Client();
  try {
    var current = Uri.parse(trimmed);
    // At most a few hops, and only while still on Facebook.
    for (var hop = 0; hop < 4; hop++) {
      final request = http.Request('GET', current)
        ..followRedirects = false
        // A plain client name: Facebook answers phone-browser names with a
        // page instead of the redirect.
        ..headers['user-agent'] = 'Mozilla/5.0 (compatible; PlotPost/1.0)';
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 8));
      await response.stream.drain<void>();
      final location = response.headers['location'];
      if (response.statusCode < 300 ||
          response.statusCode >= 400 ||
          location == null) {
        break;
      }
      final next = current.resolve(location);
      final host = next.host.toLowerCase();
      if (!(host == 'facebook.com' || host.endsWith('.facebook.com'))) break;
      current = next;
      if (!isFacebookShareLink(next.toString())) {
        // facebook.com/reel/123/?rdid=...&share_url=... → facebook.com/reel/123/
        result = next.replace(query: '').toString().replaceFirst(RegExp(r'\?$'), '');
        break;
      }
    }
  } catch (_) {
    // Offline or blocked: keep the share link (the player shows its fallback).
  } finally {
    client.close();
  }
  _resolved[trimmed] = result;
  return result;
}
