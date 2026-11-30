import {HttpsError} from "firebase-functions/v2/https";

export const ANNOUNCEMENT_EMBED_PROVIDERS = ["facebook"] as const;
export type AnnouncementEmbedProvider = typeof ANNOUNCEMENT_EMBED_PROVIDERS[number];

export const ANNOUNCEMENT_EMBED_TYPES = ["post", "video", "page"] as const;
export type AnnouncementEmbedType = typeof ANNOUNCEMENT_EMBED_TYPES[number];

export type FacebookEmbedInfo = {
  provider: "facebook";
  type: AnnouncementEmbedType;
  canonicalUrl: string;
  embedUrl: string;
  isOpaqueShareLink: boolean;
  suggestedMediaType: "standard" | "video";
};

export type ExtractedAnnouncementSource = {
  sourceUrl: string;
  fromIframe: boolean;
  explicitEmbedType?: AnnouncementEmbedType;
};

const FACEBOOK_WEB_HOSTS = new Set([
  "facebook.com",
  "www.facebook.com",
  "m.facebook.com",
  "mbasic.facebook.com",
  "web.facebook.com",
  "fb.com",
  "www.fb.com",
]);

const FACEBOOK_SHORT_HOSTS = new Set([
  "fb.watch",
  "www.fb.watch",
]);

const FACEBOOK_PLUGIN_PATH_TO_TYPE: Record<string, AnnouncementEmbedType> = {
  "/plugins/post.php": "post",
  "/plugins/video.php": "video",
  "/plugins/page.php": "page",
};

const TRACKING_PARAM_EXACT = new Set([
  "fbclid",
  "mibextid",
  "rdid",
  "share_url",
  "ref",
  "refsrc",
  "fs",
  "eav",
  "paipv",
  "locale",
  "locale2",
  "sfnsn",
]);

const NON_EMBEDDABLE_FACEBOOK_PREFIXES = [
  "/login",
  "/checkpoint",
  "/recover",
  "/reg",
  "/r.php",
  "/sharer",
  "/dialog",
  "/plugins",
  "/privacy",
  "/policies",
  "/help",
  "/settings",
  "/messages",
  "/notifications",
  "/search",
  "/hashtag",
  "/bookmarks",
  "/friends",
  "/gaming",
  "/saved",
  "/memories",
  "/marketplace",
];

const LOGIN_WALL_TITLES = new Set([
  "facebook",
  "log in or sign up to view",
  "log into facebook",
  "log in to facebook",
  "facebook - log in or sign up",
  "facebook – log in or sign up",
  "sign up for facebook",
  "error",
  "content not found",
  "page not found",
  "this content isn't available right now",
]);

function decodeBasicHtmlEntities(value: string): string {
  return value
    .replace(/&amp;/gi, "&")
    .replace(/&quot;/gi, "\"")
    .replace(/&#39;|&apos;/gi, "'")
    .replace(/&#x2f;|&#47;/gi, "/")
    .replace(/&lt;/gi, "<")
    .replace(/&gt;/gi, ">");
}

function parseHttpUrl(value: string, maxLength = 2048): URL {
  const trimmed = value.trim();
  if (!trimmed || trimmed.length > maxLength) {
    throw new HttpsError("invalid-argument", "Invalid link.");
  }
  try {
    const parsed = new URL(trimmed);
    if (!["http:", "https:"].includes(parsed.protocol) || parsed.username || parsed.password) {
      throw new Error("invalid protocol or credentials");
    }
    return parsed;
  } catch {
    throw new HttpsError("invalid-argument", "Use an http or https link without credentials.");
  }
}

export function isFacebookHost(hostname: string): boolean {
  const host = hostname.toLowerCase();
  return FACEBOOK_WEB_HOSTS.has(host) || FACEBOOK_SHORT_HOSTS.has(host);
}

export function isFacebookUrl(value: string): boolean {
  try {
    const url = parseHttpUrl(value);
    return isFacebookHost(url.hostname);
  } catch {
    return false;
  }
}

export function isFacebookLoginUrl(value: string): boolean {
  try {
    const url = new URL(value);
    if (!isFacebookHost(url.hostname)) return false;
    const path = url.pathname.toLowerCase();
    return path === "/login" || path.startsWith("/login/") || path === "/login.php" ||
      path.startsWith("/checkpoint") || path.startsWith("/recover") || path === "/r.php";
  } catch {
    return false;
  }
}

export function extractFacebookLoginNextUrl(loginUrl: string): string | null {
  try {
    const parsed = new URL(loginUrl);
    if (!isFacebookLoginUrl(parsed.href)) return null;
    const next = parsed.searchParams.get("next");
    if (!next) return null;
    const nextUrl = parseHttpUrl(next);
    if (!isFacebookHost(nextUrl.hostname) || isFacebookLoginUrl(nextUrl.href)) return null;
    return cleanFacebookUrl(nextUrl.href);
  } catch {
    return null;
  }
}

export function isFacebookLoginTitle(title: string): boolean {
  const normalized = title.trim().toLowerCase().replace(/\s+/g, " ");
  if (!normalized) return false;
  if (LOGIN_WALL_TITLES.has(normalized)) return true;
  return normalized.startsWith("log in or sign up") ||
    normalized.startsWith("log into facebook") ||
    normalized.startsWith("log in to facebook");
}

export function cleanFacebookUrl(rawUrl: string): string {
  const parsed = parseHttpUrl(rawUrl);
  const host = parsed.hostname.toLowerCase();
  if (!isFacebookHost(host)) return parsed.href;

  parsed.protocol = "https:";
  if (FACEBOOK_WEB_HOSTS.has(host)) {
    parsed.hostname = "www.facebook.com";
  } else if (FACEBOOK_SHORT_HOSTS.has(host)) {
    parsed.hostname = "fb.watch";
  }

  for (const key of Array.from(parsed.searchParams.keys())) {
    const lower = key.toLowerCase();
    if (
      TRACKING_PARAM_EXACT.has(lower) ||
      lower.startsWith("__cft__") ||
      lower.startsWith("__tn__") ||
      lower.startsWith("utm_")
    ) {
      parsed.searchParams.delete(key);
    }
  }

  if (parsed.hash === "#_=_" || parsed.hash === "#") {
    parsed.hash = "";
  }

  // Strip trailing slash from clean root-level page slugs only if harmless; keep exact path otherwise.
  return parsed.href;
}

export function isOpaqueFacebookShareUrl(rawUrl: string): boolean {
  try {
    const parsed = parseHttpUrl(rawUrl);
    const host = parsed.hostname.toLowerCase();
    if (FACEBOOK_SHORT_HOSTS.has(host)) return true;
    if (!FACEBOOK_WEB_HOSTS.has(host)) return false;
    return /^\/share\/(?:[pvr]\/|[A-Za-z0-9_-]{6,}\/?$)/i.test(parsed.pathname);
  } catch {
    return false;
  }
}

export function buildFacebookPluginEmbedUrl(canonicalUrl: string, type: AnnouncementEmbedType): string {
  const cleaned = cleanFacebookUrl(canonicalUrl);
  const encoded = encodeURIComponent(cleaned);
  if (type === "video") {
    return `https://www.facebook.com/plugins/video.php?href=${encoded}&show_text=true&width=500`;
  }
  if (type === "page") {
    return `https://www.facebook.com/plugins/page.php?href=${encoded}&tabs=timeline&width=500&height=520&small_header=false&adapt_container_width=true&hide_cover=false&show_facepile=false`;
  }
  return `https://www.facebook.com/plugins/post.php?href=${encoded}&show_text=true&width=500`;
}

export function isAllowedFacebookEmbedUrl(value: unknown): boolean {
  if (typeof value !== "string" || !value.trim() || value.length > 2048) return false;
  try {
    const parsed = new URL(value.trim());
    if (parsed.protocol !== "https:" || parsed.username || parsed.password) return false;
    if (parsed.hostname.toLowerCase() !== "www.facebook.com") return false;
    if (!(parsed.pathname in FACEBOOK_PLUGIN_PATH_TO_TYPE)) return false;
    const href = parsed.searchParams.get("href");
    return Boolean(href && isFacebookUrl(href) && !isFacebookLoginUrl(href));
  } catch {
    return false;
  }
}

export function classifyFacebookEmbed(
  rawUrl: string,
  preferredType?: AnnouncementEmbedType,
): FacebookEmbedInfo | null {
  let parsed: URL;
  try {
    parsed = parseHttpUrl(rawUrl);
  } catch {
    return null;
  }
  const host = parsed.hostname.toLowerCase();
  if (!isFacebookHost(host)) return null;

  const path = parsed.pathname.toLowerCase();
  if (path === "/" || path === "") {
    return null;
  }
  if (NON_EMBEDDABLE_FACEBOOK_PREFIXES.some((prefix) => path === prefix || path.startsWith(`${prefix}/`) || path.startsWith(`${prefix}.php`))) {
    return null;
  }

  const canonicalUrl = cleanFacebookUrl(parsed.href);
  const isOpaque = isOpaqueFacebookShareUrl(canonicalUrl);

  let detectedType: AnnouncementEmbedType | null = preferredType ?? null;
  if (!detectedType) {
    const isVideo =
      FACEBOOK_SHORT_HOSTS.has(host) ||
      /\/videos?(?:\/|$)/i.test(path) ||
      /\/reels?(?:\/|$)/i.test(path) ||
      /^\/watch(?:\/|$)/i.test(path) ||
      /^\/share\/[vr]\//i.test(path) ||
      path === "/video.php";

    const isPost =
      /\/posts\//i.test(path) ||
      path === "/permalink.php" ||
      path === "/story.php" ||
      path === "/photo" ||
      path === "/photo/" ||
      path === "/photo.php" ||
      /\/photos\//i.test(path) ||
      /^\/share\/p\//i.test(path) ||
      /^\/share\/[A-Za-z0-9_-]{6,}\/?$/i.test(parsed.pathname) ||
      /\/pfbid[A-Za-z0-9]+/i.test(parsed.pathname) ||
      /\/groups\/[^/]+\/(?:posts|permalink)\//i.test(path) ||
      /\/notes\//i.test(path) ||
      parsed.searchParams.has("story_fbid") ||
      parsed.searchParams.has("fbid");

    if (isVideo) {
      detectedType = "video";
    } else if (isPost) {
      detectedType = "post";
    } else {
      // Top-level page slug (e.g. /UCUPACC), /people/<name>/<id>, /pg/<name>, /pages/<name>/<id>, /profile.php?id=...
      const isPage =
        /^\/[A-Za-z0-9._-]+\/?$/i.test(parsed.pathname) ||
        /^\/(people|pg|pages)\//i.test(path) ||
        (path === "/profile.php" && parsed.searchParams.has("id"));
      if (isPage) detectedType = "page";
    }
  }

  if (!detectedType) return null;

  return {
    provider: "facebook",
    type: detectedType,
    canonicalUrl,
    embedUrl: buildFacebookPluginEmbedUrl(canonicalUrl, detectedType),
    isOpaqueShareLink: isOpaque,
    suggestedMediaType: detectedType === "video" ? "video" : "standard",
  };
}

/**
 * Accepts either a plain http(s) URL or a pasted official Facebook Embed
 * (`<iframe src="https://www.facebook.com/plugins/..."></iframe>`) snippet.
 * Strictly extracts only the validated `href` URL — raw HTML is never stored.
 */
export function extractAnnouncementSourceInput(raw: unknown): ExtractedAnnouncementSource {
  if (typeof raw !== "string") {
    throw new HttpsError("invalid-argument", "Enter a link.");
  }
  const trimmed = raw.trim();
  if (!trimmed) {
    throw new HttpsError("invalid-argument", "A source link is required.");
  }
  if (trimmed.length > 4096) {
    throw new HttpsError("invalid-argument", "Invalid link.");
  }

  if (/<iframe\b/i.test(trimmed)) {
    const srcMatch = /\bsrc\s*=\s*(?:"([^"]+)"|'([^']+)'|([^\s>]+))/i.exec(trimmed);
    const rawSrc = srcMatch?.[1] ?? srcMatch?.[2] ?? srcMatch?.[3] ?? "";
    if (!rawSrc) {
      throw new HttpsError(
        "invalid-argument",
        "Only official Facebook Embed codes or http/https links are supported.",
      );
    }
    const decodedSrc = decodeBasicHtmlEntities(rawSrc.trim());
    let pluginUrl: URL;
    try {
      pluginUrl = new URL(decodedSrc);
    } catch {
      throw new HttpsError(
        "invalid-argument",
        "Only official Facebook Embed codes or http/https links are supported.",
      );
    }
    const pluginHost = pluginUrl.hostname.toLowerCase();
    const explicitEmbedType = FACEBOOK_PLUGIN_PATH_TO_TYPE[pluginUrl.pathname];
    if (
      pluginUrl.protocol !== "https:" ||
      pluginUrl.username ||
      pluginUrl.password ||
      !FACEBOOK_WEB_HOSTS.has(pluginHost) ||
      !explicitEmbedType
    ) {
      throw new HttpsError(
        "invalid-argument",
        "Only official Facebook Embed codes or http/https links are supported.",
      );
    }
    const hrefParam = pluginUrl.searchParams.get("href");
    if (!hrefParam) {
      throw new HttpsError(
        "invalid-argument",
        "This Facebook Embed code is missing its post link.",
      );
    }
    const innerUrl = parseHttpUrl(hrefParam);
    if (!isFacebookHost(innerUrl.hostname) || isFacebookLoginUrl(innerUrl.href)) {
      throw new HttpsError(
        "invalid-argument",
        "This Facebook Embed code does not contain a valid Facebook link.",
      );
    }
    return {
      sourceUrl: cleanFacebookUrl(innerUrl.href),
      fromIframe: true,
      explicitEmbedType,
    };
  }

  const parsed = parseHttpUrl(trimmed);
  const cleaned = isFacebookHost(parsed.hostname) ? cleanFacebookUrl(parsed.href) : parsed.href;
  return {
    sourceUrl: cleaned,
    fromIframe: false,
  };
}
