enum AnnouncementEmbedProvider {
  facebook;

  String get label => 'Facebook';
}

enum AnnouncementEmbedType {
  post,
  video,
  page;

  String get label => switch (this) {
    AnnouncementEmbedType.post => 'Facebook Post',
    AnnouncementEmbedType.video => 'Facebook Video',
    AnnouncementEmbedType.page => 'Facebook Page',
  };
}

class ExtractedAnnouncementSource {
  const ExtractedAnnouncementSource({
    required this.sourceUrl,
    required this.fromIframe,
    this.explicitEmbedType,
  });

  final String sourceUrl;
  final bool fromIframe;
  final AnnouncementEmbedType? explicitEmbedType;
}

class FacebookEmbedMatch {
  const FacebookEmbedMatch({
    required this.provider,
    required this.type,
    required this.canonicalUrl,
    required this.embedUrl,
    required this.isOpaqueShareLink,
  });

  final AnnouncementEmbedProvider provider;
  final AnnouncementEmbedType type;
  final String canonicalUrl;
  final String embedUrl;
  final bool isOpaqueShareLink;
}

class FacebookEmbedParser {
  const FacebookEmbedParser._();

  static const _webHosts = <String>{
    'facebook.com',
    'www.facebook.com',
    'm.facebook.com',
    'mbasic.facebook.com',
    'web.facebook.com',
    'fb.com',
    'www.fb.com',
  };

  static const _shortHosts = <String>{'fb.watch', 'www.fb.watch'};

  static const _pluginPathToType = <String, AnnouncementEmbedType>{
    '/plugins/post.php': AnnouncementEmbedType.post,
    '/plugins/video.php': AnnouncementEmbedType.video,
    '/plugins/page.php': AnnouncementEmbedType.page,
  };

  static const _trackingParams = <String>{
    'fbclid',
    'mibextid',
    'rdid',
    'share_url',
    'ref',
    'refsrc',
    'fs',
    'eav',
    'paipv',
    'locale',
    'locale2',
    'sfnsn',
  };

  static const _nonEmbeddablePrefixes = <String>[
    '/login',
    '/checkpoint',
    '/recover',
    '/reg',
    '/r.php',
    '/sharer',
    '/dialog',
    '/plugins',
    '/privacy',
    '/policies',
    '/help',
    '/settings',
    '/messages',
    '/notifications',
    '/search',
    '/hashtag',
    '/bookmarks',
    '/friends',
    '/gaming',
    '/saved',
    '/memories',
    '/marketplace',
  ];

  static final _iframeOpenPattern = RegExp(r'<iframe\b', caseSensitive: false);
  static final _iframeSrcPattern = RegExp(
    r'''\bsrc\s*=\s*(?:"([^"]+)"|'([^']+)'|([^\s>]+))''',
    caseSensitive: false,
  );
  static final _opaqueSharePattern = RegExp(
    r'^/share/(?:[pvr]/|[A-Za-z0-9_-]{6,}/?$)',
    caseSensitive: false,
  );
  static final _videoPathPattern = RegExp(
    r'(/videos?(/|$)|/reels?(/|$)|^/watch(/|$)|^/share/[vr]/|^/video\.php$)',
    caseSensitive: false,
  );
  static final _postPathPattern = RegExp(
    r'(/posts/|^/permalink\.php$|^/story\.php$|^/photo(\.php|/|$)|/photos/|^/share/p/|^/share/[A-Za-z0-9_-]{6,}/?$|/pfbid[A-Za-z0-9]+|/groups/[^/]+/(posts|permalink)/|/notes/)',
    caseSensitive: false,
  );
  static final _pageSlugPattern = RegExp(r'^/[A-Za-z0-9._-]+/?$');
  static final _pagePrefixPattern = RegExp(
    r'^/(people|pg|pages)/',
    caseSensitive: false,
  );

  static String _decodeBasicHtmlEntities(String value) => value
      .replaceAll(RegExp(r'&amp;', caseSensitive: false), '&')
      .replaceAll(RegExp(r'&quot;', caseSensitive: false), '"')
      .replaceAll(RegExp(r'&#39;|&apos;', caseSensitive: false), "'")
      .replaceAll(RegExp(r'&#x2f;|&#47;', caseSensitive: false), '/')
      .replaceAll(RegExp(r'&lt;', caseSensitive: false), '<')
      .replaceAll(RegExp(r'&gt;', caseSensitive: false), '>');

  static Uri? _validHttpUri(String raw, {int maxLength = 2048}) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.length > maxLength) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null ||
        !const ['http', 'https'].contains(uri.scheme.toLowerCase()) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty) {
      return null;
    }
    return uri;
  }

  static bool isFacebookHost(String hostname) {
    final lower = hostname.toLowerCase();
    return _webHosts.contains(lower) || _shortHosts.contains(lower);
  }

  static bool isFacebookLoginUrl(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null || !isFacebookHost(uri.host)) return false;
    final path = uri.path.toLowerCase();
    return path == '/login' ||
        path.startsWith('/login/') ||
        path == '/login.php' ||
        path.startsWith('/checkpoint') ||
        path.startsWith('/recover') ||
        path == '/r.php';
  }

  static bool isIframeSnippet(String raw) => _iframeOpenPattern.hasMatch(raw);

  static String cleanFacebookUrl(String raw) {
    final uri = _validHttpUri(raw);
    if (uri == null) return raw.trim();
    final host = uri.host.toLowerCase();
    if (!isFacebookHost(host)) return uri.toString();

    final normalizedHost = _webHosts.contains(host)
        ? 'www.facebook.com'
        : 'fb.watch';
    final filteredQuery = <String, dynamic>{};
    uri.queryParametersAll.forEach((key, values) {
      final lower = key.toLowerCase();
      if (_trackingParams.contains(lower) ||
          lower.startsWith('__cft__') ||
          lower.startsWith('__tn__') ||
          lower.startsWith('utm_')) {
        return;
      }
      filteredQuery[key] = values.length == 1 ? values.first : values;
    });

    final fragment = uri.fragment == '_=_' ? '' : uri.fragment;
    final rebuilt = Uri(
      scheme: 'https',
      host: normalizedHost,
      path: uri.path.isEmpty ? '/' : uri.path,
      queryParameters: filteredQuery.isEmpty ? null : filteredQuery,
      fragment: fragment.isEmpty ? null : fragment,
    );
    return rebuilt.toString();
  }

  static bool isOpaqueShareLink(String raw) {
    final uri = _validHttpUri(raw);
    if (uri == null) return false;
    final host = uri.host.toLowerCase();
    if (_shortHosts.contains(host)) return true;
    if (!_webHosts.contains(host)) return false;
    return _opaqueSharePattern.hasMatch(uri.path);
  }

  static String buildPluginEmbedUrl(
    String canonicalUrl,
    AnnouncementEmbedType type,
  ) {
    final cleaned = cleanFacebookUrl(canonicalUrl);
    final encoded = Uri.encodeQueryComponent(cleaned);
    return switch (type) {
      AnnouncementEmbedType.video =>
        'https://www.facebook.com/plugins/video.php?href=$encoded&show_text=true&width=500',
      AnnouncementEmbedType.page =>
        'https://www.facebook.com/plugins/page.php?href=$encoded&tabs=timeline&width=500&height=520&small_header=false&adapt_container_width=true&hide_cover=false&show_facepile=false',
      AnnouncementEmbedType.post =>
        'https://www.facebook.com/plugins/post.php?href=$encoded&show_text=true&width=500',
    };
  }

  static bool isAllowedEmbedUrl(Object? value) {
    final raw = value?.toString().trim() ?? '';
    if (raw.isEmpty || raw.length > 2048) return false;
    final uri = Uri.tryParse(raw);
    if (uri == null ||
        uri.scheme.toLowerCase() != 'https' ||
        uri.userInfo.isNotEmpty ||
        uri.host.toLowerCase() != 'www.facebook.com' ||
        !_pluginPathToType.containsKey(uri.path)) {
      return false;
    }
    final href = uri.queryParameters['href'];
    if (href == null || href.isEmpty) return false;
    final inner = _validHttpUri(href);
    return inner != null &&
        isFacebookHost(inner.host) &&
        !isFacebookLoginUrl(inner.toString());
  }

  /// Extracts a clean URL from either a plain http(s) link or an official
  /// Facebook Embed (`<iframe src="https://www.facebook.com/plugins/...">`) code.
  static ExtractedAnnouncementSource? extractSourceInput(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || trimmed.length > 4096) return null;

    if (_iframeOpenPattern.hasMatch(trimmed)) {
      final match = _iframeSrcPattern.firstMatch(trimmed);
      final rawSrc = match?.group(1) ?? match?.group(2) ?? match?.group(3);
      if (rawSrc == null || rawSrc.trim().isEmpty) return null;
      final decodedSrc = _decodeBasicHtmlEntities(rawSrc.trim());
      final pluginUri = Uri.tryParse(decodedSrc);
      if (pluginUri == null ||
          pluginUri.scheme.toLowerCase() != 'https' ||
          pluginUri.userInfo.isNotEmpty ||
          !_webHosts.contains(pluginUri.host.toLowerCase())) {
        return null;
      }
      final explicitType = _pluginPathToType[pluginUri.path];
      if (explicitType == null) return null;
      final href = pluginUri.queryParameters['href'];
      if (href == null || href.isEmpty) return null;
      final inner = _validHttpUri(href);
      if (inner == null ||
          !isFacebookHost(inner.host) ||
          isFacebookLoginUrl(inner.toString())) {
        return null;
      }
      return ExtractedAnnouncementSource(
        sourceUrl: cleanFacebookUrl(inner.toString()),
        fromIframe: true,
        explicitEmbedType: explicitType,
      );
    }

    final uri = _validHttpUri(trimmed);
    if (uri == null) return null;
    final cleaned = isFacebookHost(uri.host)
        ? cleanFacebookUrl(uri.toString())
        : uri.toString();
    return ExtractedAnnouncementSource(sourceUrl: cleaned, fromIframe: false);
  }

  static FacebookEmbedMatch? classify(
    String rawUrl, {
    AnnouncementEmbedType? preferredType,
  }) {
    final uri = _validHttpUri(rawUrl);
    if (uri == null) return null;
    final host = uri.host.toLowerCase();
    if (!isFacebookHost(host)) return null;

    final path = uri.path.toLowerCase();
    if (path.isEmpty || path == '/') return null;
    if (_nonEmbeddablePrefixes.any(
      (prefix) =>
          path == prefix ||
          path.startsWith('$prefix/') ||
          path.startsWith('$prefix.php'),
    )) {
      return null;
    }

    final canonical = cleanFacebookUrl(uri.toString());
    final opaque = isOpaqueShareLink(canonical);

    AnnouncementEmbedType? type = preferredType;
    if (type == null) {
      if (_shortHosts.contains(host) || _videoPathPattern.hasMatch(path)) {
        type = AnnouncementEmbedType.video;
      } else if (_postPathPattern.hasMatch(uri.path) ||
          uri.queryParameters.containsKey('story_fbid') ||
          uri.queryParameters.containsKey('fbid')) {
        type = AnnouncementEmbedType.post;
      } else if (_pageSlugPattern.hasMatch(uri.path) ||
          _pagePrefixPattern.hasMatch(path) ||
          (path == '/profile.php' && uri.queryParameters.containsKey('id'))) {
        type = AnnouncementEmbedType.page;
      }
    }
    if (type == null) return null;

    return FacebookEmbedMatch(
      provider: AnnouncementEmbedProvider.facebook,
      type: type,
      canonicalUrl: canonical,
      embedUrl: buildPluginEmbedUrl(canonical, type),
      isOpaqueShareLink: opaque,
    );
  }

  static bool isExpiringFacebookCdnImageUrl(String raw) {
    final uri = _validHttpUri(raw);
    if (uri == null) return false;
    final host = uri.host.toLowerCase();
    return host == 'fbcdn.net' || host.endsWith('.fbcdn.net');
  }
}
