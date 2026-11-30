import {test} from "node:test";
import assert from "node:assert/strict";
import {gzipSync} from "node:zlib";
import {getAnnouncementLinkPreview, isPublicAddress, parseLinkMetadata, nextPreviewUsage, requestPinned} from "./announcement_link_preview";
import {createServer} from "node:http";
import {AddressInfo} from "node:net";

test("reserved, mapped, loopback, private and documentation addresses are rejected", () => {
  for (const ip of ["127.0.0.1", "10.0.0.1", "169.254.169.254", "100.64.0.1", "192.168.1.1", "192.0.2.1", "::1", "fc00::1", "fe80::1", "::ffff:127.0.0.1", "2001:db8::1", "2002:7f00:1::"]) {
    assert.equal(isPublicAddress(ip), false, ip);
  }
  assert.equal(isPublicAddress("8.8.8.8"), true);
  assert.equal(isPublicAddress("2606:4700:4700::1111"), true);
});

test("metadata uses Open Graph/Twitter precedence, entities, plain text, relative images and filters FB login titles", () => {
  const preview = parseLinkMetadata(
    '<title>Fallback</title><meta property="og:title" content="Career &amp; jobs"><meta name="description" content="Details"><meta property="og:image" content="/image.jpg"><script>alert(1)</script>',
    "https://example.com/post",
  );
  assert.equal(preview.title, "Career & jobs");
  assert.equal(preview.description, "Details");
  assert.equal(preview.imageUrl, "https://example.com/image.jpg");
  assert.equal(parseLinkMetadata('<title></title><script>bad</script>', "https://example.com").available, false);

  const loginShell = parseLinkMetadata(
    '<title>Log in or sign up to view</title><meta name="description" content="Log in to Facebook to connect with friends.">',
    "https://www.facebook.com/UCUPACC",
  );
  assert.equal(loginShell.title, "");
  assert.equal(loginShell.description, "");
  assert.equal(loginShell.metadataAvailable, false);
});

test("fetch pins the resolved address, validates redirect destinations and blocks rebinding", async () => {
  const connected: string[] = [];
  const result = await getAnnouncementLinkPreview("https://example.com/post", {
    resolve: async () => [{address: "8.8.8.8", family: 4}],
    request: async (_url, ip) => {
      connected.push(ip.address);
      return {status: 200, type: "text/html", body: Buffer.from("<title>Jobs</title>")};
    },
  });
  assert.equal(result.title, "Jobs");
  assert.deepEqual(connected, ["8.8.8.8"]);

  let calls = 0;
  const blocked = await getAnnouncementLinkPreview("https://example.com", {
    resolve: async (host) => [{address: host === "example.com" ? "8.8.8.8" : "127.0.0.1", family: 4}],
    request: async () => {
      calls++;
      return {status: 302, location: "http://private.test/", type: "", body: Buffer.alloc(0)};
    },
  });
  assert.equal(blocked.available, false);
  assert.equal(calls, 1);
});

test("unsafe URLs never connect and non-HTML, blank oversized and excessive redirects fall back", async () => {
  for (const url of ["file:///etc/passwd", "http://localhost", "https://user:secret@example.com", "http://example.com:8080", "http://127.0.0.1"]) {
    let connected = false;
    await getAnnouncementLinkPreview(url, {
      resolve: async () => [{address: "127.0.0.1", family: 4}],
      request: async () => { connected = true; throw new Error(); },
    }).catch(() => undefined);
    assert.equal(connected, false);
  }
  for (const response of [
    {status: 200, type: "application/json", body: Buffer.from("{}")},
    {status: 200, type: "text/html", body: Buffer.alloc(524289)},
    {status: 302, type: "", location: "/again", body: Buffer.alloc(0)},
  ]) {
    const result = await getAnnouncementLinkPreview("https://example.com", {
      resolve: async () => [{address: "8.8.8.8", family: 4}],
      request: async () => response,
    });
    assert.equal(result.available, false);
  }
});

test("Facebook share links resolve canonical permalinks and still produce official embed when login-walled", async () => {
  const sharePreview = await getAnnouncementLinkPreview("https://www.facebook.com/share/p/18AbCdEfGh/", {
    resolve: async () => [{address: "157.240.1.35", family: 4}],
    request: async (url) => {
      if (url.pathname.startsWith("/share/p/")) {
        return {
          status: 302,
          type: "",
          location: "https://www.facebook.com/login/?next=https%3A%2F%2Fwww.facebook.com%2FUCUPACC%2Fposts%2Fpfbid0999",
          body: Buffer.alloc(0),
        };
      }
      throw new Error("Should not fetch /login");
    },
  });
  assert.equal(sharePreview.available, true);
  assert.equal(sharePreview.metadataAvailable, false);
  assert.equal(sharePreview.sourceUrl, "https://www.facebook.com/UCUPACC/posts/pfbid0999");
  assert.equal(sharePreview.embedProvider, "facebook");
  assert.equal(sharePreview.embedType, "post");
  assert.match(sharePreview.embedUrl ?? "", /^https:\/\/www\.facebook\.com\/plugins\/post\.php\?href=/);

  const iframeInput = `<iframe src="https://www.facebook.com/plugins/post.php?href=https%3A%2F%2Fwww.facebook.com%2FUCUPACC%2Fposts%2Fpfbid0777&show_text=true&width=500"></iframe>`;
  const iframePreview = await getAnnouncementLinkPreview(iframeInput, {
    resolve: async () => [{address: "157.240.1.35", family: 4}],
    request: async () => ({
      status: 200,
      type: "text/html",
      body: Buffer.from('<head><meta property="og:title" content="PACC Wellness Fair"><meta property="og:description" content="Join us on Friday!"></head>'),
    }),
  });
  assert.equal(iframePreview.available, true);
  assert.equal(iframePreview.metadataAvailable, true);
  assert.equal(iframePreview.title, "PACC Wellness Fair");
  assert.equal(iframePreview.description, "Join us on Friday!");
  assert.equal(iframePreview.sourceUrl, "https://www.facebook.com/UCUPACC/posts/pfbid0777");
  assert.equal(iframePreview.embedType, "post");
});

test("preview usage is bounded per minute", () => {
  assert.deepEqual(nextPreviewUsage({start: 1000, count: 9}, 2000), {start: 1000, count: 10});
  assert.throws(() => nextPreviewUsage({start: 1000, count: 10}, 2000));
  assert.deepEqual(nextPreviewUsage({start: 1000, count: 10}, 61000), {start: 61000, count: 1});
});

test("real pinned transport reads gzip, stops early after </head> on >512KB pages, bounds bytes and aborts hangs", async () => {
  const bigHtml = `<html><head><meta property="og:title" content="Large Page Title"></head><body>${"x".repeat(900_000)}</body></html>`;
  const gzippedHtml = gzipSync(Buffer.from('<html><head><meta property="og:title" content="Compressed Title"></head><body>ok</body></html>'));

  const server = createServer((req, res) => {
    if (req.url === "/hang") return;
    res.setHeader("Content-Type", "text/html; charset=utf-8");
    if (req.url === "/large-html") {
      res.setHeader("Content-Length", String(Buffer.byteLength(bigHtml)));
      res.end(bigHtml);
    } else if (req.url === "/gzip") {
      res.setHeader("Content-Encoding", "gzip");
      res.end(gzippedHtml);
    } else if (req.url === "/endless-junk") {
      res.write(Buffer.alloc(600_000, 65));
      res.end();
    } else {
      res.end(`<title>${req.headers.host}</title>`);
    }
  });
  await new Promise<void>((resolve) => server.listen(0, "127.0.0.1", resolve));
  const port = (server.address() as AddressInfo).port;
  const address = {address: "127.0.0.1", family: 4};
  try {
    // No external lookup: the unresolvable hostname must connect via the supplied address.
    const response = await requestPinned(new URL(`http://does-not-resolve.invalid:${port}/`), address, new AbortController().signal);
    assert.match(response.body.toString(), /does-not-resolve.invalid/);

    // Large (>512 KB) modern HTML page stops early at </head> and extracts metadata cleanly.
    const largeRes = await requestPinned(new URL(`http://does-not-resolve.invalid:${port}/large-html`), address, new AbortController().signal);
    assert.ok(largeRes.body.length <= 512 * 1024);
    assert.equal(parseLinkMetadata(largeRes.body.toString("utf8"), "https://example.com").title, "Large Page Title");

    // Gzipped HTML decompresses cleanly.
    const gzRes = await requestPinned(new URL(`http://does-not-resolve.invalid:${port}/gzip`), address, new AbortController().signal);
    assert.equal(parseLinkMetadata(gzRes.body.toString("utf8"), "https://example.com").title, "Compressed Title");

    // Streams without </head> stay strictly bounded at 512 KB.
    const junkRes = await requestPinned(new URL(`http://does-not-resolve.invalid:${port}/endless-junk`), address, new AbortController().signal);
    assert.ok(junkRes.body.length <= 512 * 1024);
    assert.equal(parseLinkMetadata(junkRes.body.toString("utf8"), "https://example.com").available, false);

    // Hanging responses still abort promptly.
    const abort = new AbortController();
    const pending = requestPinned(new URL(`http://does-not-resolve.invalid:${port}/hang`), address, abort.signal);
    setTimeout(() => abort.abort(), 25);
    await assert.rejects(pending);
  } finally {
    server.closeAllConnections();
    await new Promise<void>((resolve) => server.close(() => resolve()));
  }
});
