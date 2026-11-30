import 'package:flutter/material.dart';
import '../data/announcement_feed_controller.dart';
import '../data/announcement_repository.dart';
import '../models/announcement.dart';
import '../../../models/profile_roles.dart';
import '../services/announcement_link_launcher.dart';
import '../widgets/announcement_card.dart';
import '../widgets/announcement_presentation.dart';
import 'announcement_viewer_screen.dart';

class AnnouncementsScreen extends StatefulWidget {
  const AnnouncementsScreen({
    super.key,
    this.populationRole,
    this.repository,
    this.launcher,
  });

  /// Signed-in user's audience; null means no role-targeted feed is queried.
  final PopulationRole? populationRole;
  final AnnouncementRepository? repository;
  final AnnouncementSourceLauncher? launcher;
  @override
  State<AnnouncementsScreen> createState() => _AnnouncementsScreenState();
}

class _AnnouncementsScreenState extends State<AnnouncementsScreen>
    with WidgetsBindingObserver {
  static const _maxAutoLoadEmbedsInFeed = 3;

  late final _feed = AnnouncementFeedController(
    widget.repository ?? AnnouncementRepository(),
    audienceRole: widget.populationRole,
  );
  final _scroll = ScrollController();
  bool _external = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _feed.load();
  }

  @override
  void didUpdateWidget(AnnouncementsScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.populationRole != widget.populationRole) {
      _feed.setAudienceRole(widget.populationRole);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _external) {
      _external = false;
      _feed.load();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _feed.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _openSource(
    BuildContext sourceContext,
    Announcement post,
  ) async {
    final uri = post.sourceUri;
    if (uri == null) return;
    _external = true;
    var opened = false;
    try {
      opened = await (widget.launcher ?? openAnnouncementSource)(uri);
    } catch (_) {
      opened = false;
    }
    if (!mounted) return;
    if (!opened) {
      _external = false;
      if (sourceContext.mounted) {
        ScaffoldMessenger.of(sourceContext).showSnackBar(
          SnackBar(
            content: const Text('Unable to open the original post.'),
            action: SnackBarAction(
              label: 'Retry',
              onPressed: () => _openSource(sourceContext, post),
            ),
          ),
        );
      }
    } else {
      await _feed.load();
    }
  }

  void _view(int index) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AnnouncementViewerScreen(
          feed: _feed,
          initialIndex: index,
          onOpenSource: _openSource,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: announcementMobileTheme(Theme.of(context)),
    child: Builder(builder: (context) => _buildFeed(context)),
  );

  Widget _buildFeed(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Announcements'),
      actions: [
        IconButton(
          tooltip: 'Refresh announcements',
          onPressed: () => _feed.load(),
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
    body: SafeArea(
      child: AnimatedBuilder(
        animation: _feed,
        builder: (context, _) {
          var embedCount = 0;
          return RefreshIndicator(
            onRefresh: () => _feed.load(),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: ListView(
                  controller: _scroll,
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(22),
                      decoration: BoxDecoration(
                        color: Theme.of(
                          context,
                        ).colorScheme.primaryContainer.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 8,
                            children: [
                              Icon(Icons.auto_awesome_outlined, size: 18),
                              SizedBox(width: 8),
                              Text(
                                'FROM YOUR PACC TEAM',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 1.2,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'Updates from PACC',
                            style: Theme.of(context).textTheme.headlineSmall
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 6),
                          const Text(
                            'Announcements and information shared with you.',
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    if (widget.populationRole == null)
                      const AnnouncementStatusPanel(
                        icon: Icons.lock_outline,
                        title: 'Updates unavailable for this account',
                        message:
                            'Announcements are shared with students, teaching and non-teaching personnel. Complete your profile role to see updates for you.',
                      )
                    else ...[
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ChoiceChip(
                            label: const Text('All'),
                            selected: _feed.postType == null,
                            onSelected: (_) => _feed.selectPostType(null),
                          ),
                          for (final type in AnnouncementPostType.values)
                            ChoiceChip(
                              label: Text(type.label),
                              selected: _feed.postType == type,
                              onSelected: (_) => _feed.selectPostType(type),
                            ),
                        ],
                      ),
                      const SizedBox(height: 20),
                    ],
                    if (_feed.error != null)
                      AnnouncementStatusPanel(
                        icon: Icons.cloud_off_outlined,
                        title: 'No announcements yet',
                        message:
                            'You will be notified when there is an announcement.',
                        actionLabel: 'Retry',
                        onAction: _feed.retry,
                      ),
                    if (widget.populationRole != null &&
                        !_feed.loading &&
                        _feed.error == null &&
                        _feed.posts.isEmpty)
                      const AnnouncementStatusPanel(
                        icon: Icons.campaign_outlined,
                        title: 'No announcements yet',
                        message:
                            'You will be notified when there is an announcement.',
                      ),
                    for (var i = 0; i < _feed.posts.length; i++)
                      Builder(
                        builder: (context) {
                          final item = _feed.posts[i];
                          final autoLoadEmbed = item.hasFacebookEmbed
                              ? (embedCount++ < _maxAutoLoadEmbedsInFeed)
                              : true;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: AnnouncementCard(
                              key: ValueKey(item.id),
                              announcement: item,
                              autoLoadEmbed: autoLoadEmbed,
                              onOpenContent: _feed.loading
                                  ? null
                                  : item.sourceUri != null
                                  ? () => _openSource(context, item)
                                  : () => _view(i),
                              onOpenExternal: _feed.loading
                                  ? null
                                  : item.sourceUri != null
                                  ? () => _openSource(context, item)
                                  : null,
                              onOpenViewer: _feed.loading
                                  ? null
                                  : () => _view(i),
                            ),
                          );
                        },
                      ),
                    if (_feed.loading)
                      const Center(
                        child: Padding(
                          padding: EdgeInsets.all(24),
                          child: Column(
                            children: [
                              CircularProgressIndicator(
                                semanticsLabel: "Loading announcements",
                              ),
                              SizedBox(height: 12),
                              Text('Loading announcements…'),
                            ],
                          ),
                        ),
                      ),
                    if (!_feed.loading && _feed.cursor != null)
                      OutlinedButton(
                        onPressed: () => _feed.load(more: true),
                        child: const Text('Load more announcements'),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    ),
  );
}
