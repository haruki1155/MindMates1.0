import 'package:flutter_test/flutter_test.dart';
import 'package:mind_mates/features/announcements/models/announcement.dart';
import 'package:mind_mates/features/announcements/services/facebook_embed_parser.dart';

void main() {
  test('extractSourceInput extracts official Facebook embed iframes safely', () {
    const snippet =
        '<iframe src="https://www.facebook.com/plugins/post.php?href=https%3A%2F%2Fwww.facebook.com%2FUCUPACC%2Fposts%2Fpfbid02abc%3Ffbclid%3D12345&amp;show_text=true&amp;width=500" width="500" height="620"></iframe>';
    final extracted = FacebookEmbedParser.extractSourceInput(snippet);
    expect(extracted, isNotNull);
    expect(extracted!.fromIframe, isTrue);
    expect(extracted.explicitEmbedType, AnnouncementEmbedType.post);
    expect(
      extracted.sourceUrl,
      'https://www.facebook.com/UCUPACC/posts/pfbid02abc',
    );
  });

  test('extractSourceInput rejects untrusted or malformed iframes', () {
    for (final bad in [
      '<iframe src="https://evil.example/plugins/post.php?href=https%3A%2F%2Fwww.facebook.com%2FUCUPACC"></iframe>',
      '<iframe src="https://www.facebook.com/plugins/post.php?href=https%3A%2F%2Fevil.example%2Fphish"></iframe>',
      '<iframe src="javascript:alert(1)"></iframe>',
      'https://user:pass@www.facebook.com/UCUPACC',
    ]) {
      expect(FacebookEmbedParser.extractSourceInput(bad), isNull, reason: bad);
    }
  });

  test('classify handles Facebook pages, posts, videos, reels, and share links', () {
    final page = FacebookEmbedParser.classify(
      'https://www.facebook.com/UCUPACC?mibextid=abc',
    );
    expect(page?.type, AnnouncementEmbedType.page);
    expect(page?.canonicalUrl, 'https://www.facebook.com/UCUPACC');
    expect(
      page?.embedUrl,
      startsWith('https://www.facebook.com/plugins/page.php?href='),
    );

    final post = FacebookEmbedParser.classify(
      'https://m.facebook.com/UCUPACC/posts/pfbid0xyz?fbclid=abc',
    );
    expect(post?.type, AnnouncementEmbedType.post);
    expect(post?.canonicalUrl, 'https://www.facebook.com/UCUPACC/posts/pfbid0xyz');

    final share = FacebookEmbedParser.classify(
      'https://www.facebook.com/share/p/18AbCdEfGh/',
    );
    expect(share?.type, AnnouncementEmbedType.post);
    expect(share?.isOpaqueShareLink, isTrue);

    final reel = FacebookEmbedParser.classify(
      'https://www.facebook.com/reel/1234567890/',
    );
    expect(reel?.type, AnnouncementEmbedType.video);

    final watch = FacebookEmbedParser.classify('https://fb.watch/abc123XYZ/');
    expect(watch?.type, AnnouncementEmbedType.video);
    expect(watch?.canonicalUrl, 'https://fb.watch/abc123XYZ/');

    expect(FacebookEmbedParser.classify('https://www.facebook.com/'), isNull);
    expect(FacebookEmbedParser.classify('https://www.facebook.com/login/'), isNull);
    expect(FacebookEmbedParser.classify('https://example.com/article'), isNull);
  });

  test('Announcement.fromJson ignores untrusted embedUrl and derives safe plugin URL', () {
    final safe = Announcement.fromJson('fb1', {
      'kind': 'link',
      'title': 'UCU PACC Post',
      'body': '',
      'sourceUrl': 'https://www.facebook.com/UCUPACC/posts/pfbid01',
      'embedProvider': 'facebook',
      'embedType': 'post',
      'embedUrl':
          'https://www.facebook.com/plugins/post.php?href=https%3A%2F%2Fwww.facebook.com%2FUCUPACC%2Fposts%2Fpfbid01&show_text=true&width=500',
      'status': 'published',
    });
    expect(safe.hasFacebookEmbed, isTrue);
    expect(safe.embedType, AnnouncementEmbedType.post);

    final tampered = Announcement.fromJson('fb2', {
      'kind': 'link',
      'title': 'Untrusted',
      'body': 'Body',
      'sourceUrl': 'https://example.com/post',
      'embedProvider': 'facebook',
      'embedType': 'post',
      'embedUrl': 'https://evil.example/embed',
      'status': 'published',
    });
    expect(tampered.hasFacebookEmbed, isFalse);
    expect(tampered.embedUrl, isEmpty);
  });

  test('detects expiring Facebook CDN image hosts', () {
    expect(
      FacebookEmbedParser.isExpiringFacebookCdnImageUrl(
        'https://scontent.fmnl4-1.fna.fbcdn.net/v/t39.jpg',
      ),
      isTrue,
    );
    expect(
      FacebookEmbedParser.isExpiringFacebookCdnImageUrl(
        'https://firebasestorage.googleapis.com/v0/b/mindmate/o/cover.jpg',
      ),
      isFalse,
    );
  });
}
