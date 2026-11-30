import 'dart:ui_web' as ui_web;
import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;
import '../models/announcement.dart';
import 'facebook_embed_view.dart';

Widget buildPlatformFacebookEmbed({
  required String embedUrl,
  required String sourceUrl,
  required AnnouncementEmbedType embedType,
  required double height,
  VoidCallback? onOpenExternal,
}) => _WebFacebookEmbedView(
  embedUrl: embedUrl,
  sourceUrl: sourceUrl,
  embedType: embedType,
  height: height,
  onOpenExternal: onOpenExternal,
);

class _WebFacebookEmbedView extends StatefulWidget {
  const _WebFacebookEmbedView({
    required this.embedUrl,
    required this.sourceUrl,
    required this.embedType,
    required this.height,
    this.onOpenExternal,
  });

  final String embedUrl;
  final String sourceUrl;
  final AnnouncementEmbedType embedType;
  final double height;
  final VoidCallback? onOpenExternal;

  @override
  State<_WebFacebookEmbedView> createState() => _WebFacebookEmbedViewState();
}

class _WebFacebookEmbedViewState extends State<_WebFacebookEmbedView> {
  static int _viewCounter = 0;
  late String _viewType;
  late String _registeredUrl;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _register(widget.embedUrl);
  }

  @override
  void didUpdateWidget(covariant _WebFacebookEmbedView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.embedUrl != widget.embedUrl) {
      _register(widget.embedUrl);
    }
  }

  void _register(String url) {
    _loaded = false;
    _registeredUrl = url;
    _viewType = 'mindmate-fb-embed-${++_viewCounter}';
    final safeSrc = FacebookEmbedView.sizedEmbedUrl(url, 500);
    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int _) {
      final iframe = web.HTMLIFrameElement()
        ..src = safeSrc
        ..style.border = 'none'
        ..style.overflow = 'hidden'
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.backgroundColor = '#ffffff'
        ..allow =
            'autoplay; clipboard-write; encrypted-media; picture-in-picture; web-share'
        ..setAttribute('scrolling', 'yes')
        ..setAttribute('frameborder', '0')
        ..setAttribute('allowfullscreen', 'true')
        ..setAttribute('referrerpolicy', 'strict-origin-when-cross-origin');
      iframe.onLoad.listen((_) {
        if (mounted && _registeredUrl == url && !_loaded) {
          setState(() => _loaded = true);
        }
      });
      return iframe;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
            child: Row(
              children: [
                Icon(Icons.public, size: 16, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${widget.embedType.label} · Live Facebook preview',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (widget.onOpenExternal != null)
                  TextButton.icon(
                    onPressed: widget.onOpenExternal,
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    icon: const Icon(Icons.open_in_new, size: 15),
                    label: const Text('Open on Facebook'),
                  ),
              ],
            ),
          ),
          SizedBox(
            height: widget.height,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (!_loaded)
                      const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircularProgressIndicator(strokeWidth: 2),
                            SizedBox(height: 10),
                            Text('Loading Facebook preview…'),
                          ],
                        ),
                      ),
                    HtmlElementView(
                      key: ValueKey(_viewType),
                      viewType: _viewType,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
