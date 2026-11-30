import {lookup} from "node:dns/promises";
import {isIP} from "node:net";
import * as http from "node:http";
import * as https from "node:https";
import {Transform} from "node:stream";
import * as zlib from "node:zlib";
import ipaddr from "ipaddr.js";
import {Parser} from "htmlparser2";
import {HttpsError} from "firebase-functions/v2/https";
import {Firestore} from "firebase-admin/firestore";
import {announcementUrl, canManageAnnouncements} from "./announcements";
import {
  AnnouncementEmbedProvider,
  AnnouncementEmbedType,
  cleanFacebookUrl,
  classifyFacebookEmbed,
  extractAnnouncementSourceInput,
  extractFacebookLoginNextUrl,
  isFacebookHost,
  isFacebookLoginTitle,
  isFacebookLoginUrl,
} from "./facebook_embed";

type Address = {address: string; family: number};
type Response = {status: number; type: string; body: Buffer; location?: string};
export type Preview = {
  sourceUrl: string;
  title: string;
  description: string;
  imageUrl?: string;
  available: boolean;
  metadataAvailable?: boolean;
  embedProvider?: AnnouncementEmbedProvider;
  embedType?: AnnouncementEmbedType;
  embedUrl?: string;
  suggestedMediaType?: "standard" | "video";
  notice?: string;
};
type Dependencies = {
  resolve: (host: string) => Promise<Address[]>;
  request: (url: URL, address: Address, signal: AbortSignal) => Promise<Response>;
};

const MAX_WIRE_BYTES = 512 * 1024;
const MAX_HEAD_BYTES = 512 * 1024;
const MAX_REDIRECTS = 5;
const HEAD_END_PATTERN = /<\/head\s*>/i;

export function isPublicAddress(address: string): boolean {
  try { return ipaddr.parse(address).range() === "unicast"; } catch { return false; }
}

function publicUrl(value: string): URL {
  const url = new URL(announcementUrl(value, true));
  const host = url.hostname.replace(/^\[|\]$/g, "").toLowerCase();
  if (
    url.port ||
    host === "localhost" ||
    /\.(localhost|local|internal)$/.test(host) ||
    (isIP(host) && !isPublicAddress(host))
  ) {
    throw new Error("Unavailable destination");
  }
  return url;
}

function extractYouTubeVideoId(rawUrl: string): string | null {
  try {
    const parsed = new URL(rawUrl);
    const host = parsed.hostname.toLowerCase();
    if (host === "youtu.be" || host === "www.youtu.be") {
      const id = parsed.pathname.split("/").filter(Boolean)[0] ?? "";
      return /^[A-Za-z0-9_-]{11}$/.test(id) ? id : null;
    }
    if (host === "youtube.com" || host === "www.youtube.com" || host === "m.youtube.com") {
      if (parsed.pathname === "/watch") {
        const id = parsed.searchParams.get("v") ?? "";
        return /^[A-Za-z0-9_-]{11}$/.test(id) ? id : null;
      }
      const segments = parsed.pathname.split("/").filter(Boolean);
      if ((segments[0] === "shorts" || segments[0] === "embed" || segments[0] === "live") &&
          segments[1] && /^[A-Za-z0-9_-]{11}$/.test(segments[1])) {
        return segments[1];
      }
    }
    return null;
  } catch {
    return null;
  }
}

type ParsedHtmlMetadata = Preview & {canonicalUrl?: string};

export function parseLinkMetadata(html: string, sourceUrl: string): ParsedHtmlMetadata {
  const values: Record<string, string> = {};
  let canonicalHref = "";
  let inTitle = false;
  let title = "";
  const parser = new Parser({
    onopentag(name, attrs) {
      if (name === "title") inTitle = true;
      if (name === "meta") {
        const key = (attrs.property ?? attrs.name ?? "").toLowerCase().trim();
        if (key && !values[key] && attrs.content) values[key] = attrs.content;
      }
      if (name === "link" && !canonicalHref) {
        const rel = (attrs.rel ?? "").toLowerCase().split(/\s+/);
        if (rel.includes("canonical") && attrs.href) canonicalHref = attrs.href.trim();
      }
    },
    ontext(text) { if (inTitle) title += text; },
    onclosetag(name) { if (name === "title") inTitle = false; },
  }, {decodeEntities: true});
  parser.end(html);

  const plain = (text: string, max: number) =>
    text.replace(/<[^>]*>/g, "").replace(/\s+/g, " ").trim().slice(0, max);

  let parsedTitle = plain(values["og:title"] || values["twitter:title"] || title, 160);
  let parsedDescription = plain(
    values["og:description"] || values["twitter:description"] || values.description || "",
    10000,
  );

  // Never auto-fill Facebook login-wall shell text into announcements.
  let isFb = false;
  try { isFb = isFacebookHost(new URL(sourceUrl).hostname); } catch { isFb = false; }
  if (isFb && isFacebookLoginTitle(parsedTitle)) {
    parsedTitle = "";
    if (/log in|sign up|create an account|connect with friends/i.test(parsedDescription)) {
      parsedDescription = "";
    }
  }

  const result: ParsedHtmlMetadata = {
    sourceUrl,
    title: parsedTitle,
    description: parsedDescription,
    available: false,
    metadataAvailable: false,
  };

  const rawImage =
    values["og:image:secure_url"] ||
    values["og:image"] ||
    values["twitter:image"] ||
    values["twitter:image:src"] ||
    "";
  try {
    if (rawImage) result.imageUrl = publicUrl(new URL(rawImage, sourceUrl).href).href;
  } catch { /* Image is optional. */ }

  if (!result.imageUrl) {
    const ytId = extractYouTubeVideoId(sourceUrl);
    if (ytId) {
      result.imageUrl = `https://i.ytimg.com/vi/${ytId}/hqdefault.jpg`;
      result.suggestedMediaType = "video";
    }
  } else if (extractYouTubeVideoId(sourceUrl)) {
    result.suggestedMediaType = "video";
  }

  if (canonicalHref) {
    try {
      const resolvedCanonical = publicUrl(new URL(canonicalHref, sourceUrl).href).href;
      result.canonicalUrl = resolvedCanonical;
    } catch { /* Canonical is optional. */ }
  }

  const hasMeta = Boolean(result.title || result.description || result.imageUrl);
  result.metadataAvailable = hasMeta;
  result.available = hasMeta;
  return result;
}

function createDecompressor(encodingHeader: string | string[] | undefined): Transform | null {
  const encoding = String(Array.isArray(encodingHeader) ? encodingHeader[0] : encodingHeader ?? "")
    .split(",")[0]
    .trim()
    .toLowerCase();
  if (!encoding || encoding === "identity") return null;
  if (encoding === "gzip" || encoding === "x-gzip") return zlib.createGunzip();
  if (encoding === "deflate") return zlib.createInflate();
  if (encoding === "br") return zlib.createBrotliDecompress();
  return null;
}

/**
 * Original hostname controls Host and TLS/SNI; lookup returns only the previously
 * validated public address. Streams HTML up to `</head>` or bounded byte budgets
 * so modern >512 KB pages still return Open Graph metadata safely.
 */
export function requestPinned(url: URL, address: Address, signal: AbortSignal): Promise<Response> {
  return new Promise((resolve, reject) => {
    let settled = false;
    const transport = url.protocol === "https:" ? https : http;
    let decompressor: Transform | null = null;
    let activeRes: http.IncomingMessage | null = null;

    const cleanup = () => {
      if (decompressor) {
        decompressor.removeAllListeners();
        decompressor.on("error", () => undefined);
        decompressor.destroy();
        decompressor = null;
      }
      if (activeRes) {
        activeRes.removeAllListeners();
        activeRes.on("error", () => undefined);
        activeRes.destroy();
        activeRes = null;
      }
      req.destroy();
    };

    const finishResolve = (value: Response) => {
      if (settled) return;
      settled = true;
      resolve(value);
      cleanup();
    };

    const finishReject = (error: Error) => {
      if (settled) return;
      settled = true;
      reject(error);
      cleanup();
    };

    const req = transport.request(url, {
      method: "GET",
      agent: false,
      signal,
      family: address.family,
      lookup: (_hostname, options, callback) => {
        // Node may ask for an array when auto-selecting address families.
        if (options.all) callback(null, [address] as never);
        else callback(null, address.address, address.family);
      },
      headers: {
        "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
        "Accept-Language": "en-US,en;q=0.9",
        "Accept-Encoding": "gzip, deflate, br",
        "User-Agent": "Mozilla/5.0 (compatible; MindMateLinkPreview/1.1; +https://paaccmindmate.com)",
      },
    }, (res) => {
      activeRes = res;
      const status = res.statusCode ?? 0;
      const type = String(res.headers["content-type"] ?? "");
      if (
        [301, 302, 303, 307, 308].includes(status) ||
        !/^(text\/html|application\/xhtml\+xml)(;|$)/i.test(type)
      ) {
        finishResolve({status, type, location: res.headers.location, body: Buffer.alloc(0)});
        return;
      }

      const chunks: Buffer[] = [];
      let wireBytes = 0;
      let decodedBytes = 0;
      let tail = "";

      const finalizeBody = () => {
        const combined = Buffer.concat(chunks);
        const bounded = combined.length > MAX_HEAD_BYTES
          ? combined.subarray(0, MAX_HEAD_BYTES)
          : combined;
        finishResolve({status, type, body: bounded});
      };

      const onDecodedChunk = (chunk: Buffer) => {
        if (settled) return;
        const remaining = MAX_HEAD_BYTES - decodedBytes;
        const slice = chunk.length > remaining ? chunk.subarray(0, remaining) : chunk;
        if (slice.length > 0) {
          chunks.push(slice);
          decodedBytes += slice.length;
          const text = slice.toString("utf8");
          const combinedTail = tail + text;
          if (HEAD_END_PATTERN.test(combinedTail)) {
            finalizeBody();
            return;
          }
          tail = combinedTail.slice(-32);
        }
        if (decodedBytes >= MAX_HEAD_BYTES) {
          finalizeBody();
        }
      };

      res.on("data", (wireChunk: Buffer) => {
        if (settled) return;
        wireBytes += wireChunk.length;
        if (wireBytes >= MAX_WIRE_BYTES && !decompressor) {
          onDecodedChunk(wireChunk);
          finalizeBody();
          return;
        }
        if (!decompressor) {
          onDecodedChunk(wireChunk);
        } else if (wireBytes >= MAX_WIRE_BYTES) {
          finalizeBody();
        }
      });

      decompressor = createDecompressor(res.headers["content-encoding"]);
      if (decompressor) {
        decompressor.on("data", onDecodedChunk);
        decompressor.on("end", finalizeBody);
        decompressor.on("error", () => {
          if (chunks.length > 0) finalizeBody();
          else finishReject(new Error("Invalid compressed response"));
        });
        res.on("error", (err) => {
          if (chunks.length > 0) finalizeBody();
          else finishReject(err);
        });
        res.pipe(decompressor);
      } else {
        res.on("end", finalizeBody);
        res.on("error", (err) => {
          if (chunks.length > 0) finalizeBody();
          else finishReject(err);
        });
      }
    });

    req.on("error", (err) => {
      if (!settled) finishReject(err);
    });
    req.end();
  });
}

function attachFacebookEmbed(
  base: Preview,
  resolvedSourceUrl: string,
  explicitType?: AnnouncementEmbedType,
): Preview {
  const embed = classifyFacebookEmbed(resolvedSourceUrl, explicitType);
  if (!embed) return base;

  const hasMeta = Boolean(base.title || base.description || base.imageUrl);
  let notice: string;
  if (hasMeta) {
    notice = "Preview loaded and live Facebook embed is ready. Review and edit before publishing.";
  } else if (embed.isOpaqueShareLink) {
    notice = "Live Facebook preview is ready below. Share shortlinks sometimes hide post text — if the embed looks blank, open the post on Facebook → click ⋯ → Embed → Copy Code and paste it here.";
  } else if (embed.type === "page") {
    notice = "Live Facebook Page preview is ready below. Add a short headline (description is optional for Facebook embeds).";
  } else {
    notice = "Live Facebook embed is ready below. Facebook didn't share post text automatically — add a short headline (description is optional).";
  }

  return {
    ...base,
    sourceUrl: embed.canonicalUrl,
    available: true,
    metadataAvailable: hasMeta,
    embedProvider: "facebook",
    embedType: embed.type,
    embedUrl: embed.embedUrl,
    suggestedMediaType: embed.suggestedMediaType,
    notice,
  };
}

export async function getAnnouncementLinkPreview(
  value: string,
  dependencies: Dependencies = {
    resolve: (host) => lookup(host, {all: true}),
    request: requestPinned,
  },
): Promise<Preview> {
  const extracted = extractAnnouncementSourceInput(value);
  let resolvedSourceUrl = extracted.sourceUrl;

  // Validate upfront so private/unsafe URLs never connect or return embeds.
  let initialUrl: URL;
  try {
    initialUrl = publicUrl(resolvedSourceUrl);
  } catch {
    return {
      sourceUrl: resolvedSourceUrl,
      title: "",
      description: "",
      available: false,
      metadataAvailable: false,
    };
  }

  const baseFallback = (): Preview =>
    attachFacebookEmbed(
      {
        sourceUrl: resolvedSourceUrl,
        title: "",
        description: "",
        available: false,
        metadataAvailable: false,
      },
      resolvedSourceUrl,
      extracted.explicitEmbedType,
    );

  const controller = new AbortController();
  let timer: ReturnType<typeof setTimeout> | undefined;
  const timeout = new Promise<never>((_, reject) => {
    timer = setTimeout(() => {
      controller.abort();
      reject(new Error("Preview timed out"));
    }, 8000);
  });

  try {
    return await Promise.race([
      timeout,
      (async (): Promise<Preview> => {
        let url = initialUrl;
        for (let redirects = 0; redirects <= MAX_REDIRECTS; redirects++) {
          const host = url.hostname.replace(/^\[|\]$/g, "");
          const addresses = isIP(host)
            ? [{address: host, family: isIP(host)}]
            : await dependencies.resolve(host);
          if (
            controller.signal.aborted ||
            !addresses.length ||
            addresses.some((ip) => !isPublicAddress(ip.address))
          ) {
            return {
              sourceUrl: resolvedSourceUrl,
              title: "",
              description: "",
              available: false,
              metadataAvailable: false,
            };
          }

          const response = await dependencies.request(url, addresses[0], controller.signal);
          if ([301, 302, 303, 307, 308].includes(response.status)) {
            if (!response.location || redirects === MAX_REDIRECTS) return baseFallback();
            const nextUrl = publicUrl(new URL(response.location, url).href);
            if (isFacebookLoginUrl(nextUrl.href)) {
              const loginNext = extractFacebookLoginNextUrl(nextUrl.href);
              if (loginNext) resolvedSourceUrl = loginNext;
              return baseFallback();
            }
            if (isFacebookHost(nextUrl.hostname)) {
              resolvedSourceUrl = cleanFacebookUrl(nextUrl.href);
            }
            url = nextUrl;
            continue;
          }

          if (
            response.status !== 200 ||
            !/^(text\/html|application\/xhtml\+xml)(;|$)/i.test(response.type)
          ) {
            return baseFallback();
          }

          const boundedBody = response.body.length > MAX_HEAD_BYTES
            ? response.body.subarray(0, MAX_HEAD_BYTES)
            : response.body;
          const parsed = parseLinkMetadata(boundedBody.toString("utf8"), url.href);

          if (
            parsed.canonicalUrl &&
            isFacebookHost(new URL(parsed.canonicalUrl).hostname) &&
            !isFacebookLoginUrl(parsed.canonicalUrl)
          ) {
            const cleanedCanonical = cleanFacebookUrl(parsed.canonicalUrl);
            if (classifyFacebookEmbed(cleanedCanonical, extracted.explicitEmbedType)) {
              resolvedSourceUrl = cleanedCanonical;
            }
          }

          const preview: Preview = {
            sourceUrl: resolvedSourceUrl,
            title: parsed.title,
            description: parsed.description,
            ...(parsed.imageUrl ? {imageUrl: parsed.imageUrl} : {}),
            available: parsed.available,
            metadataAvailable: parsed.metadataAvailable,
            ...(parsed.suggestedMediaType ? {suggestedMediaType: parsed.suggestedMediaType} : {}),
          };
          return attachFacebookEmbed(preview, resolvedSourceUrl, extracted.explicitEmbedType);
        }
        return baseFallback();
      })(),
    ]);
  } catch {
    return baseFallback();
  } finally {
    clearTimeout(timer);
    controller.abort();
  }
}

export function nextPreviewUsage(
  previous: {start?: number; count?: number},
  now: number,
): {start: number; count: number} {
  const usage = previous.start != null && now - previous.start < 60000
    ? {start: previous.start, count: Number(previous.count ?? 0)}
    : {start: now, count: 0};
  if (usage.count >= 10) {
    throw new HttpsError("resource-exhausted", "Please wait a minute before loading another preview.");
  }
  return {...usage, count: usage.count + 1};
}

export async function admitAnnouncementPreview(db: Firestore, uid: string): Promise<void> {
  await db.runTransaction(async (tx) => {
    const ref = db.doc(`_announcement_preview_limits/${uid}`);
    const [actor, previous] = await Promise.all([tx.get(db.doc(`users/${uid}`)), tx.get(ref)]);
    if (!canManageAnnouncements(actor.data() ?? {})) {
      throw new HttpsError("permission-denied", "Staff or administrator access is required.");
    }
    tx.set(ref, nextPreviewUsage(previous.data() ?? {}, Date.now()));
  });
}
