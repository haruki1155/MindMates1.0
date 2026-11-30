import 'package:flutter/material.dart';
import '../services/facebook_embed_parser.dart';
import 'facebook_embed_view_stub.dart'
    if (dart.library.js_interop) 'facebook_embed_view_web.dart'
    if (dart.library.io) 'facebook_embed_view_mobile.dart'
    as impl;

typedef FacebookEmbedTestBuilder =
    Widget Function(
      BuildContext context, {
      required String embedUrl,
      required String sourceUrl,
      required AnnouncementEmbedType embedType,
      required double height,
      VoidCallback? onOpenExternal,
    });

/// Renders an official, allowlisted Facebook Embed plugin (`post.php`,
/// `video.php`, or `page.php`) natively on Web (`<iframe>`) and Android/iOS
/// (`webview_flutter`), with automatic safe fallback if offline or restricted.
class FacebookEmbedView extends StatelessWidget {
  const FacebookEmbedView({
    super.key,
    required this.embedUrl,
    required this.sourceUrl,
    required this.embedType,
    this.height = 460,
    this.onOpenExternal,
  });

  /// Test-only hook to override platform rendering in headless widget tests.
  @visibleForTesting
  static FacebookEmbedTestBuilder? testBuilder;

  final String embedUrl;
  final String sourceUrl;
  final AnnouncementEmbedType embedType;
  final double height;
  final VoidCallback? onOpenExternal;

  /// Replaces the `width=` query param so Facebook's plugin matches the host
  /// viewport cleanly (clamped to Facebook's supported 320–500 px range).
  static String sizedEmbedUrl(String embedUrl, double availableWidth) {
    final uri = Uri.tryParse(embedUrl);
    if (uri == null || !FacebookEmbedParser.isAllowedEmbedUrl(embedUrl)) {
      return '';
    }
    final width = availableWidth.isFinite
        ? availableWidth.round().clamp(320, 500)
        : 500;
    final params = Map<String, String>.from(uri.queryParameters);
    params['width'] = '$width';
    return uri.replace(queryParameters: params).toString();
  }

  @override
  Widget build(BuildContext context) {
    if (!FacebookEmbedParser.isAllowedEmbedUrl(embedUrl)) {
      return FacebookEmbedFallbackCard(
        embedType: embedType,
        sourceUrl: sourceUrl,
        message: 'Facebook preview is unavailable for this link.',
        onOpenExternal: onOpenExternal,
      );
    }
    final override = testBuilder;
    if (override != null) {
      return override(
        context,
        embedUrl: embedUrl,
        sourceUrl: sourceUrl,
        embedType: embedType,
        height: height,
        onOpenExternal: onOpenExternal,
      );
    }
    return impl.buildPlatformFacebookEmbed(
      embedUrl: embedUrl,
      sourceUrl: sourceUrl,
      embedType: embedType,
      height: height,
      onOpenExternal: onOpenExternal,
    );
  }
}

class FacebookEmbedFallbackCard extends StatelessWidget {
  const FacebookEmbedFallbackCard({
    super.key,
    required this.embedType,
    required this.sourceUrl,
    required this.message,
    this.onOpenExternal,
  });

  final AnnouncementEmbedType embedType;
  final String sourceUrl;
  final String message;
  final VoidCallback? onOpenExternal;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final host = Uri.tryParse(sourceUrl)?.host ?? 'www.facebook.com';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.public, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  embedType.label,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(host, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
          const SizedBox(height: 8),
          Text(message, style: Theme.of(context).textTheme.bodyMedium),
          if (onOpenExternal != null) ...[
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: onOpenExternal,
              icon: const Icon(Icons.open_in_new, size: 18),
              label: const Text('Open on Facebook'),
            ),
          ],
        ],
      ),
    );
  }
}
