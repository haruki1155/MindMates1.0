import {test} from "node:test";
import assert from "node:assert/strict";
import {
  buildFacebookPluginEmbedUrl,
  classifyFacebookEmbed,
  cleanFacebookUrl,
  extractAnnouncementSourceInput,
  extractFacebookLoginNextUrl,
  isAllowedFacebookEmbedUrl,
  isFacebookLoginTitle,
} from "./facebook_embed";

test("extractAnnouncementSourceInput extracts official Facebook embed iframes and strips tracking params", () => {
  const snippet = `<iframe src="https://www.facebook.com/plugins/post.php?href=https%3A%2F%2Fwww.facebook.com%2FUCUPACC%2Fposts%2Fpfbid02abc%3Ffbclid%3D12345&amp;show_text=true&amp;width=500" width="500" height="620" style="border:none;overflow:hidden" scrolling="no" frameborder="0"></iframe>`;
  const extracted = extractAnnouncementSourceInput(snippet);
  assert.equal(extracted.fromIframe, true);
  assert.equal(extracted.explicitEmbedType, "post");
  assert.equal(extracted.sourceUrl, "https://www.facebook.com/UCUPACC/posts/pfbid02abc");

  const videoSnippet = `<iframe src="https://web.facebook.com/plugins/video.php?href=https%3A%2F%2Fm.facebook.com%2FUCUPACC%2Fvideos%2F987654321%2F" width="500"></iframe>`;
  const extractedVideo = extractAnnouncementSourceInput(videoSnippet);
  assert.equal(extractedVideo.fromIframe, true);
  assert.equal(extractedVideo.explicitEmbedType, "video");
  assert.equal(extractedVideo.sourceUrl, "https://www.facebook.com/UCUPACC/videos/987654321/");
});

test("extractAnnouncementSourceInput rejects arbitrary/non-Facebook iframes and credentials", () => {
  for (const bad of [
    `<iframe src="https://evil.example/plugins/post.php?href=https%3A%2F%2Fwww.facebook.com%2FUCUPACC"></iframe>`,
    `<iframe src="https://www.facebook.com/plugins/post.php?href=https%3A%2F%2Fevil.example%2Fphish"></iframe>`,
    `<iframe src="https://www.facebook.com/plugins/post.php?href=https%3A%2F%2Fwww.facebook.com%2Flogin%2F"></iframe>`,
    `<iframe src="javascript:alert(1)"></iframe>`,
    `https://user:pass@www.facebook.com/UCUPACC`,
  ]) {
    assert.throws(() => extractAnnouncementSourceInput(bad), bad);
  }
});

test("classifyFacebookEmbed classifies posts, videos, reels, pages, and share links accurately", () => {
  const page = classifyFacebookEmbed("https://www.facebook.com/UCUPACC?mibextid=abc");
  assert.equal(page?.type, "page");
  assert.equal(page?.canonicalUrl, "https://www.facebook.com/UCUPACC");
  assert.match(page?.embedUrl ?? "", /^https:\/\/www\.facebook\.com\/plugins\/page\.php\?href=/);
  assert.equal(page?.suggestedMediaType, "standard");

  const post = classifyFacebookEmbed("https://m.facebook.com/UCUPACC/posts/pfbid0xyz?__cft__[0]=abc&__tn__=def");
  assert.equal(post?.type, "post");
  assert.equal(post?.canonicalUrl, "https://www.facebook.com/UCUPACC/posts/pfbid0xyz");
  assert.match(post?.embedUrl ?? "", /^https:\/\/www\.facebook\.com\/plugins\/post\.php\?href=/);

  const sharePost = classifyFacebookEmbed("https://www.facebook.com/share/p/18AbCdEfGh/");
  assert.equal(sharePost?.type, "post");
  assert.equal(sharePost?.isOpaqueShareLink, true);

  const reel = classifyFacebookEmbed("https://www.facebook.com/reel/1234567890/");
  assert.equal(reel?.type, "video");
  assert.equal(reel?.suggestedMediaType, "video");
  assert.match(reel?.embedUrl ?? "", /^https:\/\/www\.facebook\.com\/plugins\/video\.php\?href=/);

  const fbWatch = classifyFacebookEmbed("https://fb.watch/abc123XYZ/");
  assert.equal(fbWatch?.type, "video");
  assert.equal(fbWatch?.canonicalUrl, "https://fb.watch/abc123XYZ/");
  assert.equal(fbWatch?.isOpaqueShareLink, true);

  assert.equal(classifyFacebookEmbed("https://www.facebook.com/"), null);
  assert.equal(classifyFacebookEmbed("https://www.facebook.com/login/"), null);
  assert.equal(classifyFacebookEmbed("https://example.com/article"), null);
});

test("cleanFacebookUrl preserves meaningful identifiers while stripping trackers", () => {
  assert.equal(
    cleanFacebookUrl("https://m.facebook.com/permalink.php?story_fbid=111&id=222&fbclid=xyz&utm_source=test#_=_"),
    "https://www.facebook.com/permalink.php?story_fbid=111&id=222",
  );
});

test("login-wall URL next extraction and title detection work safely", () => {
  assert.equal(
    extractFacebookLoginNextUrl("https://www.facebook.com/login/?next=https%3A%2F%2Fwww.facebook.com%2FUCUPACC%2Fposts%2F123"),
    "https://www.facebook.com/UCUPACC/posts/123",
  );
  assert.equal(
    extractFacebookLoginNextUrl("https://www.facebook.com/login/?next=https%3A%2F%2Fevil.example%2Fx"),
    null,
  );
  assert.equal(isFacebookLoginTitle("Log in or sign up to view"), true);
  assert.equal(isFacebookLoginTitle("Facebook"), true);
  assert.equal(isFacebookLoginTitle("UCU PACC Counseling Week"), false);
});

test("isAllowedFacebookEmbedUrl strictly enforces official plugin endpoints", () => {
  const valid = buildFacebookPluginEmbedUrl("https://www.facebook.com/UCUPACC/posts/123", "post");
  assert.equal(isAllowedFacebookEmbedUrl(valid), true);
  assert.equal(isAllowedFacebookEmbedUrl("https://evil.example/plugins/post.php?href=https%3A%2F%2Fwww.facebook.com%2FUCUPACC"), false);
  assert.equal(isAllowedFacebookEmbedUrl("http://www.facebook.com/plugins/post.php?href=https%3A%2F%2Fwww.facebook.com%2FUCUPACC"), false);
  assert.equal(isAllowedFacebookEmbedUrl("https://www.facebook.com/plugins/post.php?href=https%3A%2F%2Fevil.example"), false);
});
