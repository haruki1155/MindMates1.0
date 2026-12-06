import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import '../models/announcement.dart';
import '../services/announcement_link_launcher.dart';
import 'facebook_embed_view.dart';

Widget buildPlatformFacebookEmbed({
  required String embedUrl,
  required String sourceUrl,
  required AnnouncementEmbedType embedType,
  required double height,
  VoidCallback? onOpenExternal,
}) => _MobileFacebookEmbedView(
  embedUrl: embedUrl,
  sourceUrl: sourceUrl,
  embedType: embedType,
  height: height,
  onOpenExternal: onOpenExternal,
);

class _MobileFacebookEmbedView extends StatefulWidget {
  const _MobileFacebookEmbedView({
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
  State<_MobileFacebookEmbedView> createState() =>
      _MobileFacebookEmbedViewState();
}

class _MobileFacebookEmbedViewState extends State<_MobileFacebookEmbedView> {
  WebViewController? _controller;
  Timer? _slowTimer;
  bool _loaded = false;
  bool _failed = false;
  bool _slow = false;
  double? _configuredWidth;
  // Height the post actually renders at, so short posts leave no blank space.
  double? _contentHeight;

  bool get _supportsWebView =>
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS) &&
      WebViewPlatform.instance != null;

  @override
  void dispose() {
    _slowTimer?.cancel();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _MobileFacebookEmbedView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.embedUrl != widget.embedUrl && _configuredWidth != null) {
      _loadEmbed(_configuredWidth!);
    }
  }

  String _escapeHtmlAttr(String value) => value
      .replaceAll('&', '&amp;')
      .replaceAll('"', '&quot;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');

  void _openExternalUri(String rawUrl) {
    final uri = announcementHttpUri(rawUrl);
    if (uri != null) {
      openAnnouncementSource(uri);
    } else {
      widget.onOpenExternal?.call();
    }
  }

  void _loadEmbed(double availableWidth) {
    if (!_supportsWebView) return;
    _configuredWidth = availableWidth;
    _slowTimer?.cancel();
    _loaded = false;
    _failed = false;
    _slow = false;
    _contentHeight = null;

    final safeSrc = FacebookEmbedView.sizedEmbedUrl(
      widget.embedUrl,
      availableWidth,
    );
    if (safeSrc.isEmpty) {
      setState(() => _failed = true);
      return;
    }

    final controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(Colors.white)
      ..addJavaScriptChannel(
        'FbHeight',
        onMessageReceived: (message) {
          final measured = double.tryParse(message.message);
          if (measured == null || measured < 80 || !mounted) return;
          final next = measured.ceilToDouble().clamp(80.0, widget.height);
          if (next != _contentHeight) setState(() => _contentHeight = next);
        },
      )
      ..setNavigationDelegate(
        NavigationDelegate(
          onNavigationRequest: (request) {
            final uri = Uri.tryParse(request.url);
            if (uri == null) return NavigationDecision.prevent;
            final lowerUrl = request.url.toLowerCase();
            if (lowerUrl == 'about:blank' ||
                lowerUrl == 'https://www.facebook.com/' ||
                lowerUrl == 'https://www.facebook.com') {
              return NavigationDecision.navigate;
            }
            final host = uri.host.toLowerCase();
            final isPluginHost =
                host == 'www.facebook.com' ||
                host == 'web.facebook.com' ||
                host == 'm.facebook.com';
            final isPluginPath = uri.path.startsWith('/plugins/');
            if (request.isMainFrame) {
              if (isPluginHost && isPluginPath) {
                return NavigationDecision.navigate;
              }
              _openExternalUri(request.url);
              return NavigationDecision.prevent;
            }
            if (host == 'facebook.com' ||
                host.endsWith('.facebook.com') ||
                host.endsWith('.fbcdn.net') ||
                host.endsWith('.fbsbx.com')) {
              return NavigationDecision.navigate;
            }
            return NavigationDecision.prevent;
          },
          onPageFinished: (_) {
            _slowTimer?.cancel();
            if (mounted) {
              setState(() {
                _loaded = true;
                _slow = false;
              });
            }
          },
          onWebResourceError: (error) {
            if (error.isForMainFrame == true && mounted) {
              _slowTimer?.cancel();
              setState(() => _failed = true);
            }
          },
        ),
      );

    final escaped = _escapeHtmlAttr(safeSrc);
    final html =
        '''
<!DOCTYPE html>
<html>
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0">
  <style>
    html, body { margin: 0; padding: 0; width: 100%; height: 100%; background: #ffffff; overflow-x: hidden; }
    .wrap { width: 100%; height: 100%; display: flex; justify-content: center; }
    iframe { border: none; width: 100%; height: 100%; overflow: hidden; background: #ffffff; }
  </style>
</head>
<body>
  <div class="wrap">
    <iframe src="$escaped" scrolling="yes" frameborder="0" allowfullscreen="true" allow="autoplay; clipboard-write; encrypted-media; picture-in-picture; web-share"></iframe>
  </div>
  <script>
    // The page's origin is www.facebook.com (baseUrl), so the plugin iframe is
    // same-origin and its rendered height can be read. Viewport-sized
    // containers are skipped; if nothing measurable is found the height stays.
    (function () {
      var frame = document.querySelector('iframe');
      var last = 0;
      function measure() {
        try {
          var doc = frame.contentDocument;
          if (!doc || !doc.body) return;
          var limit = frame.clientHeight * 0.98, bottom = 0;
          var all = doc.body.getElementsByTagName('*');
          for (var i = 0; i < all.length; i++) {
            var r = all[i].getBoundingClientRect();
            if (r.height > 0 && r.height < limit && r.bottom > bottom) bottom = r.bottom;
          }
          if (bottom > 0 && Math.abs(bottom - last) > 1) {
            last = bottom;
            FbHeight.postMessage(String(bottom + 4));
          }
        } catch (e) {}
      }
      frame.addEventListener('load', function () {
        measure();
        var n = 0, timer = setInterval(function () {
          measure();
          if (++n >= 12) clearInterval(timer);
        }, 500);
      });
    })();
  </script>
</body>
</html>
''';
    controller.loadHtmlString(html, baseUrl: 'https://www.facebook.com/');
    _controller = controller;
    _slowTimer = Timer(const Duration(seconds: 10), () {
      if (mounted && !_loaded && !_failed) {
        setState(() => _slow = true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_supportsWebView) {
      return FacebookEmbedFallbackCard(
        embedType: widget.embedType,
        sourceUrl: widget.sourceUrl,
        message: 'Tap Open on Facebook to view the full post.',
        onOpenExternal: widget.onOpenExternal,
      );
    }
    if (_failed) {
      return FacebookEmbedFallbackCard(
        embedType: widget.embedType,
        sourceUrl: widget.sourceUrl,
        message:
            'Facebook preview is currently unavailable (offline or restricted). You can still open the original post.',
        onOpenExternal: widget.onOpenExternal,
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : 380.0;
        if (_controller == null) {
          _loadEmbed(width);
        }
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
              SizedBox(
                height: _contentHeight ?? widget.height,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (_controller != null)
                      WebViewWidget(controller: _controller!),
                    if (!_loaded)
                      Container(
                        color: Colors.white,
                        alignment: Alignment.center,
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CircularProgressIndicator(strokeWidth: 2),
                            const SizedBox(height: 10),
                            Text(
                              _slow
                                  ? 'Still loading Facebook preview…'
                                  : 'Loading Facebook post…',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                            if (_slow && widget.onOpenExternal != null) ...[
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: widget.onOpenExternal,
                                icon: const Icon(Icons.open_in_new, size: 16),
                                label: const Text('Open on Facebook'),
                              ),
                            ],
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
