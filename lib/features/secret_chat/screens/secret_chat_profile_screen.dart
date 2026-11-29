import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image/image.dart' as image_lib;
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../../models/secret_chat_profile.dart';
import '../../../models/secret_chat_model.dart';
import '../../../providers/secret_chat_provider.dart';
import '../widgets/secret_chat_avatar.dart';
import '../widgets/secret_chat_background.dart';
import '../widgets/secret_chat_post_card.dart'
    show secretChatCount, secretChatTimeAgo;

class SecretChatProfileScreen extends StatefulWidget {
  const SecretChatProfileScreen({super.key});

  @override
  State<SecretChatProfileScreen> createState() =>
      _SecretChatProfileScreenState();
}

class _SecretChatProfileScreenState extends State<SecretChatProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _aliasController = TextEditingController();
  String? _confirmedAlias;
  bool _aliasDirty = false;
  bool _showSaved = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<SecretChatProvider>().loadProfile();
    });
  }

  @override
  void dispose() {
    _aliasController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SecretChatProvider>();
    final profile = provider.profile;
    if (profile != null && (!_aliasDirty || _confirmedAlias == null)) {
      _syncConfirmedAlias(profile.alias);
    }
    final saved = provider.posts.where((post) => post.isSaved).toList();
    return Scaffold(
      backgroundColor: SecretChatPalette.background,
      appBar: AppBar(
        title: const Text('Forum Profile'),
        backgroundColor: SecretChatPalette.sun,
        foregroundColor: SecretChatPalette.text,
        elevation: 0,
      ),
      body: RefreshIndicator(
        onRefresh: provider.loadProfile,
        child: provider.isProfileLoading && profile == null
            ? ListView(
                children: [
                  SizedBox(height: 280),
                  Center(child: CircularProgressIndicator()),
                ],
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
                children: [
                  _ProfileHeader(
                    profile: profile,
                    stats: provider.isProfileStatsLoading
                        ? null
                        : provider.profileStats,
                    isSavingPhoto: provider.isProfileSaving,
                    onPhoto: _choosePhoto,
                    onEdit: _openEditSheet,
                  ),
                  const SizedBox(height: 14),
                  _ForumNotificationCard(
                    enabled: provider.forumNotificationsEnabled,
                    isUpdating: provider.isUpdatingNotificationPref,
                    onChanged: _toggleForumNotifications,
                  ),
                  if (provider.profileError != null) ...[
                    const SizedBox(height: 14),
                    _ErrorMessage(
                      message: provider.profileError!,
                      onRetry: provider.loadProfile,
                    ),
                  ],
                  if (provider.profileStatsError != null) ...[
                    const SizedBox(height: 12),
                    _ErrorMessage(
                      message: 'Post statistics could not be refreshed.',
                      onRetry: provider.loadProfileStats,
                    ),
                  ],
                  const SizedBox(height: 18),
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: [
                      const ButtonSegment(
                        value: false,
                        label: Text('Your posts'),
                        icon: Icon(Icons.forum_outlined),
                      ),
                      ButtonSegment(
                        value: true,
                        label: Text('Saved (${saved.length})'),
                        icon: const Icon(Icons.bookmark_border_rounded),
                      ),
                    ],
                    selected: {_showSaved},
                    onSelectionChanged: (value) =>
                        setState(() => _showSaved = value.first),
                    style: SegmentedButton.styleFrom(
                      selectedBackgroundColor: SecretChatPalette.sun,
                      selectedForegroundColor: SecretChatPalette.text,
                      backgroundColor: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_showSaved)
                    if (saved.isEmpty)
                      const _EmptyList(
                        icon: Icons.bookmark_border_rounded,
                        title: 'Nothing saved yet',
                        message:
                            'Tap the bookmark on a post in the feed to keep it here.',
                      )
                    else
                      for (final post in saved) _ProfilePostTile(post: post)
                  else ...[
                    if (!provider.isProfileStatsLoading &&
                        provider.profileStatsError == null &&
                        !provider.isRecentPostsLoading &&
                        provider.recentPostsError == null &&
                        provider.recentPosts.isNotEmpty &&
                        provider.profileStats.reads == 0 &&
                        provider.profileStats.reactions == 0 &&
                        provider.profileStats.comments == 0)
                      const _EmptyList(
                        icon: Icons.insights_outlined,
                        title: 'No engagement yet',
                        message:
                            'Reads, reactions, and comments will appear here when other people engage with your posts.',
                      ),
                    if (provider.isRecentPostsLoading)
                      const Padding(
                        padding: EdgeInsets.all(20),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (provider.recentPostsError != null)
                      _ErrorMessage(
                        message: 'Recent posts could not be refreshed.',
                        onRetry: provider.loadRecentPosts,
                      )
                    else if (provider.recentPosts.isEmpty)
                      const _EmptyList(
                        icon: Icons.forum_outlined,
                        title: 'No recent posts yet',
                        message:
                            'Your active Forum posts will appear here after you share one.',
                      )
                    else
                      for (final post in provider.recentPosts)
                        _ProfilePostTile(post: post),
                  ],
                  const SizedBox(height: 24),
                  const _PrivacyNote(),
                ],
              ),
      ),
    );
  }

  Future<void> _openEditSheet() async {
    // The sheet is a new route; hand it this screen's provider directly.
    final provider = context.read<SecretChatProvider>();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(sheetContext).bottom,
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
            child: ListenableBuilder(
              listenable: provider,
              builder: (_, _) => Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Edit profile',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 12),
                  _AliasCard(
                    formKey: _formKey,
                    controller: _aliasController,
                    saving: provider.isProfileSaving,
                    onChanged: _onAliasChanged,
                    onSave: () => _saveAlias(
                      onSaved: () => Navigator.of(sheetContext).pop(),
                    ),
                  ),
                  if (provider.profileSaveError != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      provider.profileSaveError!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.redAccent),
                    ),
                  ],
                  const SizedBox(height: 6),
                  Wrap(
                    alignment: WrapAlignment.center,
                    children: [
                      TextButton.icon(
                        onPressed: provider.isProfileSaving
                            ? null
                            : _choosePhoto,
                        icon: const Icon(Icons.photo_camera_outlined),
                        label: const Text('Change photo'),
                      ),
                      if (provider.profile?.photoUrl != null)
                        TextButton.icon(
                          onPressed: provider.isProfileSaving
                              ? null
                              : _removePhoto,
                          icon: const Icon(Icons.delete_outline_rounded),
                          label: const Text('Remove profile photo'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _saveAlias({VoidCallback? onSaved}) async {
    if (!_formKey.currentState!.validate()) return;
    try {
      await context.read<SecretChatProvider>().saveProfile(
        _aliasController.text,
      );
      if (mounted) {
        final profile = context.read<SecretChatProvider>().profile;
        if (profile != null) {
          _aliasDirty = false;
          _syncConfirmedAlias(profile.alias);
        }
        onSaved?.call();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Forum Profile updated.')),
        );
      }
    } catch (error) {
      if (mounted) {
        final provider = context.read<SecretChatProvider>();
        _showError(provider.profileSaveError ?? error.toString());
      }
    }
  }

  Future<void> _toggleForumNotifications(bool enabled) async {
    try {
      await context.read<SecretChatProvider>().setForumNotificationsEnabled(
        enabled,
      );
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                enabled
                    ? 'Forum notifications turned on.'
                    : 'Forum notifications muted.',
              ),
            ),
          );
      }
    } catch (error) {
      if (mounted) {
        _showError(error.toString());
      }
    }
  }

  Future<void> _choosePhoto() async {
    final provider = context.read<SecretChatProvider>();
    if (provider.profile?.photoUrl == null) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Protect your privacy'),
          content: const Text(
            'A face or identifying image can reveal who you are in this pseudonymous community. Continue only with a photo you are comfortable sharing.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('I understand'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    final picked = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (picked == null || !mounted) return;
    final type = picked.mimeType?.toLowerCase() ?? '';
    final name = picked.name.toLowerCase();
    if (!(type == 'image/jpeg' ||
        type == 'image/png' ||
        name.endsWith('.jpg') ||
        name.endsWith('.jpeg') ||
        name.endsWith('.png'))) {
      _showError('Choose a JPEG or PNG image.');
      return;
    }
    final bytes = await picked.readAsBytes();
    if (bytes.length > 5 * 1024 * 1024) {
      _showError('Choose an image smaller than 5 MB.');
      return;
    }
    final decoded = image_lib.decodeImage(bytes);
    if (decoded == null) {
      _showError('That image could not be opened.');
      return;
    }
    final square = image_lib.copyResizeCropSquare(decoded, size: 512);
    final normalized = Uint8List.fromList(
      image_lib.encodeJpg(square, quality: 84),
    );
    try {
      await provider.uploadProfilePhoto(normalized, 'image/jpeg');
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Profile photo updated.')));
      }
    } catch (error) {
      if (mounted) {
        _showError(provider.profileSaveError ?? error.toString());
      }
    }
  }

  Future<void> _removePhoto() async {
    try {
      await context.read<SecretChatProvider>().removeProfilePhoto();
    } catch (error) {
      if (mounted) {
        final provider = context.read<SecretChatProvider>();
        _showError(provider.profileSaveError ?? error.toString());
      }
    }
  }

  void _onAliasChanged(String value) {
    final normalized = SecretChatProfile.normalizeAlias(value);
    final dirty = normalized != (_confirmedAlias ?? '');
    if (_aliasDirty != dirty) setState(() => _aliasDirty = dirty);
  }

  void _syncConfirmedAlias(String alias) {
    if (_confirmedAlias == alias && _aliasController.text == alias) return;
    _confirmedAlias = alias;
    _aliasController.value = TextEditingValue(
      text: alias,
      selection: TextSelection.collapsed(offset: alias.length),
    );
  }

  void _showError(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({
    required this.profile,
    required this.stats,
    required this.isSavingPhoto,
    required this.onPhoto,
    required this.onEdit,
  });

  final SecretChatProfile? profile;
  final SecretChatProfileStats? stats;
  final bool isSavingPhoto;
  final VoidCallback onPhoto;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final stats = this.stats;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    profile?.alias ?? 'Anonymous',
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                      color: SecretChatPalette.text,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Your public pseudonym in Forum',
                    style: TextStyle(color: SecretChatPalette.muted),
                  ),
                ],
              ),
            ),
            Stack(
              alignment: Alignment.center,
              children: [
                SecretChatAvatar(
                  alias: profile?.alias ?? 'Anonymous',
                  photoUrl: profile?.photoUrl,
                  radius: 36,
                ),
                if (isSavingPhoto)
                  Container(
                    width: 72,
                    height: 72,
                    decoration: const BoxDecoration(
                      color: Color(0x88000000),
                      shape: BoxShape.circle,
                    ),
                    child: const Center(
                      child: SizedBox.square(
                        dimension: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                Positioned(
                  right: -6,
                  bottom: -6,
                  child: IconButton.filled(
                    tooltip: 'Change profile photo',
                    iconSize: 16,
                    onPressed: isSavingPhoto ? null : onPhoto,
                    icon: const Icon(Icons.camera_alt_rounded),
                    style: IconButton.styleFrom(
                      backgroundColor: SecretChatPalette.sun,
                      foregroundColor: SecretChatPalette.text,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (stats == null)
          const SizedBox(
            height: 20,
            child: Align(
              alignment: Alignment.centerLeft,
              child: SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          )
        else
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _InlineStat(value: stats.reads, label: 'reads'),
              const _Dot(),
              _InlineStat(value: stats.reactions, label: 'reactions'),
              const _Dot(),
              _InlineStat(value: stats.comments, label: 'replies'),
            ],
          ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: onEdit,
            style: OutlinedButton.styleFrom(
              foregroundColor: SecretChatPalette.text,
              side: const BorderSide(color: SecretChatPalette.divider),
              backgroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text(
              'Edit profile',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ),
      ],
    );
  }
}

class _InlineStat extends StatelessWidget {
  const _InlineStat({required this.value, required this.label});

  final int value;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        secretChatCount(value),
        style: const TextStyle(
          fontWeight: FontWeight.w900,
          color: SecretChatPalette.text,
        ),
      ),
      Text(' $label', style: const TextStyle(color: SecretChatPalette.muted)),
    ],
  );
}

class _Dot extends StatelessWidget {
  const _Dot();

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(horizontal: 8),
    child: Text('·', style: TextStyle(color: SecretChatPalette.muted)),
  );
}

class _AliasCard extends StatelessWidget {
  const _AliasCard({
    required this.formKey,
    required this.controller,
    required this.saving,
    required this.onChanged,
    required this.onSave,
  });
  final GlobalKey<FormState> formKey;
  final TextEditingController controller;
  final bool saving;
  final ValueChanged<String> onChanged;
  final VoidCallback onSave;
  @override
  Widget build(BuildContext context) => Card(
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: const BorderSide(color: Color(0xFFE9DFAF)),
    ),
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Form(
        key: formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Public name',
              style: TextStyle(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 6),
            const Text(
              'Letters, numbers, and single spaces · 30 characters max',
              style: TextStyle(fontSize: 12, color: SecretChatPalette.muted),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: controller,
              onChanged: onChanged,
              maxLength: 30,
              validator: SecretChatProfile.validateAlias,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.alternate_email_rounded),
                hintText: 'Choose a pseudonym',
                border: OutlineInputBorder(),
              ),
            ),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: saving ? null : onSave,
                style: FilledButton.styleFrom(
                  backgroundColor: SecretChatPalette.sun,
                  foregroundColor: SecretChatPalette.text,
                ),
                child: saving
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Save profile'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ErrorMessage extends StatelessWidget {
  const _ErrorMessage({required this.message, required this.onRetry});

  final String message;
  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: const Color(0xFFFFEBEE),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      children: [
        const Icon(Icons.error_outline_rounded, color: Colors.redAccent),
        const SizedBox(width: 10),
        Expanded(child: Text(message)),
        TextButton(onPressed: onRetry, child: const Text('Retry')),
      ],
    ),
  );
}

class _ForumNotificationCard extends StatelessWidget {
  const _ForumNotificationCard({
    required this.enabled,
    required this.isUpdating,
    required this.onChanged,
  });

  final bool enabled;
  final bool isUpdating;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: const BorderSide(color: SecretChatPalette.divider),
    ),
    clipBehavior: Clip.antiAlias,
    child: SwitchListTile(
      key: const Key('forum_notifications_toggle'),
      value: enabled,
      onChanged: isUpdating ? null : onChanged,
      activeThumbColor: SecretChatPalette.text,
      activeTrackColor: SecretChatPalette.sun,
      secondary: isUpdating
          ? const SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(
              Icons.notifications_active_outlined,
              color: SecretChatPalette.text,
            ),
      title: const Text(
        'Forum notifications',
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w800,
          color: SecretChatPalette.text,
        ),
      ),
      subtitle: const Text(
        'Notify me for reactions, replies, and new Forum posts',
        style: TextStyle(fontSize: 12, color: SecretChatPalette.muted),
      ),
    ),
  );
}

class _PrivacyNote extends StatelessWidget {
  const _PrivacyNote();
  @override
  Widget build(BuildContext context) => const Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(Icons.shield_outlined, size: 20),
      SizedBox(width: 9),
      Expanded(
        child: Text(
          'Your school ID, real name, email, and account identity are never shown on Forum posts or replies.',
          style: TextStyle(fontSize: 12, height: 1.4),
        ),
      ),
    ],
  );
}

class _EmptyList extends StatelessWidget {
  const _EmptyList({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(14),
    child: Column(
      children: [
        Icon(icon, size: 34, color: SecretChatPalette.muted),
        const SizedBox(height: 8),
        Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(color: SecretChatPalette.muted),
        ),
      ],
    ),
  );
}

/// A post in the thread style used by the feed, with its engagement counts.
class _ProfilePostTile extends StatelessWidget {
  const _ProfilePostTile({required this.post});

  final SecretChatModel post;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: SecretChatPalette.divider),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SecretChatAvatar(
            alias: post.authorAlias,
            photoUrl: post.authorPhotoUrl,
            radius: 16,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${post.categoryList.join(' · ')}  ·  ${secretChatTimeAgo(post.createdAt)}',
                  style: const TextStyle(
                    color: SecretChatPalette.muted,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  post.message,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(height: 1.35),
                ),
                const SizedBox(height: 8),
                DefaultTextStyle.merge(
                  style: const TextStyle(
                    color: SecretChatPalette.muted,
                    fontSize: 12,
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.visibility_outlined,
                        size: 15,
                        color: SecretChatPalette.muted,
                      ),
                      Text(' ${secretChatCount(post.readCount)}'),
                      const SizedBox(width: 14),
                      const Icon(
                        Icons.favorite_border_rounded,
                        size: 15,
                        color: SecretChatPalette.muted,
                      ),
                      Text(' ${secretChatCount(post.likeCount)}'),
                      const SizedBox(width: 14),
                      const Icon(
                        Icons.mode_comment_outlined,
                        size: 15,
                        color: SecretChatPalette.muted,
                      ),
                      Text(' ${secretChatCount(post.commentCount)}'),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
