import 'package:flutter_test/flutter_test.dart';
import 'package:plotpost/utils/image_urls.dart';

void main() {
  test('video files play as they are', () {
    expect(directVideoUrl('https://example.com/tour.mp4'), 'https://example.com/tour.mp4');
    expect(directVideoUrl('https://cdn.site.in/v/flat.MOV?token=1'), 'https://cdn.site.in/v/flat.MOV?token=1');
    expect(directVideoUrl('https://example.com/live/index.m3u8'), isNotNull);
    expect(directVideoUrl(' https://example.com/a.3gp '), 'https://example.com/a.3gp');
  });

  test('Google Drive share links become direct downloads', () {
    const id = '1AbCdEfGhIjKlMnOpQrStUvWxYz012345';
    const direct = 'https://drive.google.com/uc?export=download&id=$id';
    expect(directVideoUrl('https://drive.google.com/file/d/$id/view?usp=sharing'), direct);
    expect(directVideoUrl('https://drive.google.com/open?id=$id'), direct);
    expect(directVideoUrl('https://drive.google.com/uc?id=$id&export=download'), direct);
  });

  test('Dropbox video links get raw=1', () {
    final out = directVideoUrl('https://www.dropbox.com/scl/fi/abc123/house.mp4?rlkey=xyz&dl=0');
    expect(out, isNotNull);
    final uri = Uri.parse(out!);
    expect(uri.queryParameters['raw'], '1');
    expect(uri.queryParameters.containsKey('dl'), isFalse);
    expect(uri.queryParameters['rlkey'], 'xyz');
    // A Dropbox photo is not a video.
    expect(directVideoUrl('https://www.dropbox.com/s/abc/plot.jpg?dl=0'), isNull);
  });

  test('Cloudinary videos play', () {
    expect(directVideoUrl('https://res.cloudinary.com/demo/video/upload/v1/plotpost/videos/3_ab'), isNotNull);
  });

  test('YouTube, Instagram, Facebook, Vimeo and pages are not direct', () {
    for (final link in [
      'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
      'https://www.instagram.com/reel/Cabc123/',
      'https://www.facebook.com/watch/?v=123',
      'https://vimeo.com/123456',
      'https://example.com/listing/42',
      'not a link',
      '',
    ]) {
      expect(directVideoUrl(link), isNull, reason: link);
    }
  });
}
