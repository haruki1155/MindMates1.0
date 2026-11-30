import 'package:flutter/material.dart';
import '../models/announcement.dart';
import 'facebook_embed_view.dart';

class AnnouncementCard extends StatelessWidget {
  const AnnouncementCard({
    super.key,
    required this.announcement,
    required this.onOpenContent,
    this.onOpenViewer,
    this.onOpenExternal,
    this.fullScreen = false,
    this.autoLoadEmbed = true,
  });
  final Announcement announcement;
  final VoidCallback? onOpenContent, onOpenViewer, onOpenExternal;
  final bool fullScreen;
  final bool autoLoadEmbed;

  @override
  Widget build(BuildContext context) {
    final post = announcement;
    final date = post.publishedAt?.toLocal();
    final dateLabel = date == null
        ? ''
        : '${date.month}/${date.day}/${date.year}';
    final externalHandler = onOpenExternal ?? onOpenContent;

    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 12, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CircleAvatar(
                  backgroundColor: Theme.of(
                    context,
                  ).colorScheme.primaryContainer,
                  child: Icon(
                    post.hasFacebookEmbed
                        ? Icons.public
                        : Icons.campaign_outlined,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'PACC · Official update',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        '${post.postType.label}'
                        '${post.hasFacebookEmbed ? ' · ${post.embedType?.label ?? 'Facebook'}' : ''}'
                        '${dateLabel.isEmpty ? '' : ' · $dateLabel'}',
                        style: Theme.of(
                          context,
                        ).textTheme.bodySmall?.copyWith(height: 1.6),
                      ),
                    ],
                  ),
                ),
                if (!fullScreen)
                  IconButton(
                    tooltip: 'View full screen',
                    onPressed: onOpenViewer,
                    icon: const Icon(Icons.open_in_full),
                  ),
              ],
            ),
          ),
          InkWell(
            onTap: post.hasFacebookEmbed ? onOpenViewer : onOpenContent,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        post.title,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (post.body.trim().isNotEmpty) ...[
                        const SizedBox(height: 10),
                        Text(
                          post.body,
                          maxLines: fullScreen ? null : 5,
                          overflow: fullScreen ? null : TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodyLarge,
                        ),
                      ],
                    ],
                  ),
                ),
                if (!post.hasFacebookEmbed && post.isVideo)
                  _VideoThumbnail(post: post)
                else if (post.imageUrl.isNotEmpty)
                  Image.network(
                    post.imageUrl,
                    height: fullScreen ? 240 : 200,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Padding(
                      padding: EdgeInsets.all(24),
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Icon(Icons.image_not_supported_outlined),
                          SizedBox(width: 8),
                          Text('Image unavailable'),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (post.hasFacebookEmbed)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: _FacebookEmbedSlot(
                post: post,
                fullScreen: fullScreen,
                autoLoad: autoLoadEmbed,
                onOpenExternal: externalHandler,
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (post.hasFacebookEmbed)
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: externalHandler,
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(48, 44),
                        ),
                        icon: const Icon(Icons.open_in_new, size: 18),
                        label: const Text('Open on Facebook'),
                      ),
                      if (!fullScreen && onOpenViewer != null)
                        TextButton.icon(
                          onPressed: onOpenViewer,
                          icon: const Icon(Icons.open_in_full, size: 16),
                          label: const Text('View full post'),
                        ),
                    ],
                  )
                else if (post.isVideo)
                  FilledButton.icon(
                    onPressed: onOpenContent,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Watch Video'),
                  )
                else if (post.sourceUri != null)
                  InkWell(
                    onTap: onOpenContent,
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          const Icon(Icons.open_in_new, size: 16),
                          Text(
                            'Open original post',
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.primary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            post.sourceUri!.host,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  )
                else if (!fullScreen)
                  InkWell(
                    onTap: onOpenContent,
                    child: const Text('Read announcement →'),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FacebookEmbedSlot extends StatefulWidget {
  const _FacebookEmbedSlot({
    required this.post,
    required this.fullScreen,
    required this.autoLoad,
    this.onOpenExternal,
  });

  final Announcement post;
  final bool fullScreen;
  final bool autoLoad;
  final VoidCallback? onOpenExternal;

  @override
  State<_FacebookEmbedSlot> createState() => _FacebookEmbedSlotState();
}

class _FacebookEmbedSlotState extends State<_FacebookEmbedSlot> {
  late bool _expanded = widget.fullScreen || widget.autoLoad;

  @override
  void didUpdateWidget(covariant _FacebookEmbedSlot oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ((widget.fullScreen || widget.autoLoad) && !_expanded) {
      _expanded = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    final embedType = widget.post.embedType ?? AnnouncementEmbedType.post;
    if (!_expanded) {
      final scheme = Theme.of(context).colorScheme;
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Row(
          children: [
            Icon(Icons.public, color: scheme.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    embedType.label,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Tap to load the embedded Facebook post here.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: () => setState(() => _expanded = true),
              child: const Text('Load post'),
            ),
          ],
        ),
      );
    }

    final height = widget.fullScreen
        ? 520.0
        : embedType == AnnouncementEmbedType.video
        ? 360.0
        : 420.0;
    return FacebookEmbedView(
      key: ValueKey('embed-${widget.post.id}-${widget.post.embedUrl}'),
      embedUrl: widget.post.embedUrl,
      sourceUrl: widget.post.content.sourceUrl,
      embedType: embedType,
      height: height,
      onOpenExternal: widget.onOpenExternal,
    );
  }
}

/// 16:9 thumbnail with a play treatment; a styled placeholder stands in when
/// the image is absent or fails to load.
class _VideoThumbnail extends StatelessWidget {
  const _VideoThumbnail({required this.post});
  final Announcement post;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final placeholder = Container(
      key: const ValueKey('announcement-video-placeholder'),
      color: scheme.primaryContainer,
      alignment: Alignment.bottomLeft,
      padding: const EdgeInsets.all(12),
      child: Text(
        post.sourceUri!.host,
        style: Theme.of(context).textTheme.bodySmall,
        overflow: TextOverflow.ellipsis,
      ),
    );
    return Semantics(
      label: 'Video from ${post.sourceUri!.host}',
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (post.imageUrl.isEmpty)
              placeholder
            else
              Image.network(
                post.imageUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => placeholder,
              ),
            Center(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  shape: BoxShape.circle,
                ),
                child: const Padding(
                  padding: EdgeInsets.all(12),
                  child: Icon(
                    Icons.play_arrow_rounded,
                    color: Colors.white,
                    size: 40,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
