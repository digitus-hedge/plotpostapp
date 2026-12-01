import 'package:flutter_test/flutter_test.dart';
import 'package:plotpost/models/property_post.dart';
import 'package:plotpost/utils/image_urls.dart';

void main() {
  test('reads uploaded-video metadata and uses its poster as the cover', () {
    final post = PropertyPost.fromJson({
      'video': true,
      'videoPublicId': 'plotpost/videos/account_random',
      'videoUrl': 'https://res.cloudinary.com/demo/video.mp4',
      'videoPoster': 'https://res.cloudinary.com/demo/poster.jpg',
      'videoDuration': 42.3,
    });

    expect(post.videoPublicId, 'plotpost/videos/account_random');
    expect(post.videoUrl, 'https://res.cloudinary.com/demo/video.mp4');
    expect(post.videoDuration, 42.3);
    expect(post.hasUploadedVideo, isTrue);
    expect(listingPhoto(post), 'https://res.cloudinary.com/demo/poster.jpg');
    expect(isVideoPost(post), isTrue);
  });

  test('posts without an uploaded video keep empty video metadata', () {
    final post = PropertyPost.fromJson({'video': false});

    expect(post.videoPublicId, isEmpty);
    expect(post.videoUrl, isEmpty);
    expect(post.videoPoster, isEmpty);
    expect(post.videoDuration, isNull);
    expect(post.hasUploadedVideo, isFalse);
    expect(isVideoPost(post), isFalse);
  });
}
