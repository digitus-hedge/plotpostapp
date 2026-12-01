import 'package:flutter_test/flutter_test.dart';
import 'package:plotpost/models/property_post.dart';
import 'package:plotpost/utils/image_urls.dart';
import 'package:plotpost/utils/video_links.dart';

PropertyPost _link(String url) => PropertyPost(
  platform: 'Other',
  seller: 'S',
  age: '1h',
  title: 'T',
  type: 'Plot',
  deal: 'For sale',
  socialUrl: url,
);

void main() {
  test('X post links use X\'s embed', () {
    // The link from post 5 in the database.
    final embed = embedFor(_link(
      'https://x.com/Surehomadvisory/status/2123787883219935655?a=1B95DxeaReVRg8sPVkw&s=20',
    ));
    expect(embed, isNotNull);
    expect(embed!.kind, EmbedKind.x);
    expect(embed.siteName, 'X');
    expect(embed.url, 'https://twitter.com/i/status/2123787883219935655');

    expect(embedFor(_link('https://twitter.com/i/status/1234567890123'))?.kind, EmbedKind.x);
    expect(embedFor(_link('https://mobile.twitter.com/someone/status/1234567890123'))?.kind, EmbedKind.x);
  });

  test('X profile pages and junk are not embeds', () {
    expect(embedFor(_link('https://x.com/Surehomadvisory')), isNull);
    expect(embedFor(_link('https://x.com/a/status/notanid')), isNull);
  });

  test('an X link is not used as the cover picture', () {
    expect(listingPhoto(_link('https://x.com/a/status/1234567890123')), isNull);
  });

  test('LinkedIn posts', () {
    final a = embedFor(_link(
      'https://www.linkedin.com/posts/surehome_luxury-villa-activity-7262612345678901234-AbCd?utm_source=share',
    ));
    expect(a?.kind, EmbedKind.linkedin);
    expect(a?.url, 'https://www.linkedin.com/embed/feed/update/urn:li:activity:7262612345678901234');
    final b = embedFor(_link('https://www.linkedin.com/feed/update/urn:li:ugcPost:7262612345678901234/'));
    expect(b?.url, 'https://www.linkedin.com/embed/feed/update/urn:li:ugcPost:7262612345678901234');
    expect(embedFor(_link('https://www.linkedin.com/in/someone/')), isNull);
  });

  test('Vimeo, Dailymotion, TikTok, Threads', () {
    expect(embedFor(_link('https://vimeo.com/76979871'))?.url,
        'https://player.vimeo.com/video/76979871?playsinline=1&title=0&byline=0');
    expect(embedFor(_link('https://www.dailymotion.com/video/x8abcd1_house-tour'))?.url,
        'https://geo.dailymotion.com/player.html?video=x8abcd1');
    expect(embedFor(_link('https://dai.ly/x8abcd1'))?.kind, EmbedKind.dailymotion);
    final t = embedFor(_link('https://www.tiktok.com/@agent/video/7312345678901234567'));
    expect(t?.kind, EmbedKind.tiktok);
    expect(t?.isTall, isTrue);
    expect(embedFor(_link('https://www.threads.net/@agent/post/C8abcDEF123'))?.url,
        'https://www.threads.net/@agent/post/C8abcDEF123');
  });

  test('site names for links without a player', () {
    expect(linkSiteName('https://www.olx.in/item/3bhk-villa-iid-1789'), 'OLX');
    expect(linkSiteName('https://m.olx.in/item/x'), 'OLX');
    expect(linkSiteName('https://www.99acres.com/3-bhk-flat'), '99acres');
    expect(linkSiteName('https://www.magicbricks.com/propertyDetails/x'), 'MagicBricks');
    expect(linkSiteName('https://housing.com/in/buy/x'), 'Housing.com');
    expect(linkSiteName('https://www.nobroker.in/property/x'), 'NoBroker');
    expect(linkSiteName('https://evil-olx.in.example.com/'), isNull);
    expect(linkSiteName('https://example.com/'), isNull);
  });
}
