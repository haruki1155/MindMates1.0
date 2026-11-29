import 'package:flutter/material.dart';

import '../../../models/secret_chat_model.dart';
import 'secret_chat_avatar.dart';
import 'secret_chat_background.dart';

class SecretChatHeaderDelegate extends SliverPersistentHeaderDelegate {
  SecretChatHeaderDelegate({
    required this.selectedFilter,
    required this.savedCount,
    required this.searchQuery,
    required this.onSearchChanged,
    required this.onFilterChanged,
    this.selectedSpace = ForumSpace.general,
    this.onSpaceChanged,
    this.onProfile,
    this.profileAlias = 'Anonymous',
    this.profilePhotoUrl,
  });

  final SecretChatFilter selectedFilter;
  final ForumSpace selectedSpace;
  final int savedCount;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<SecretChatFilter> onFilterChanged;
  final ValueChanged<ForumSpace>? onSpaceChanged;
  final VoidCallback? onProfile;
  final String profileAlias;
  final String? profilePhotoUrl;

  @override
  double get minExtent => 144;

  @override
  double get maxExtent => 144;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final isOpenForum = selectedSpace == ForumSpace.openForum;
    return Material(
      elevation: overlapsContent || shrinkOffset > 0 ? 8 : 4,
      shadowColor: const Color(0x33000000),
      color: SecretChatPalette.sun,
      borderRadius: const BorderRadius.vertical(bottom: Radius.circular(4)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _SearchField(
                    initialValue: searchQuery,
                    onChanged: onSearchChanged,
                  ),
                ),
                const SizedBox(width: 14),
                _ProfileHeaderButton(
                  alias: profileAlias,
                  photoUrl: profilePhotoUrl,
                  onTap: onProfile,
                ),
              ],
            ),
            const SizedBox(height: 18),
            // Scrolls sideways on narrow phones instead of overflowing.
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _FilterChipButton(
                    label: 'Popular',
                    isSelected:
                        !isOpenForum &&
                        selectedFilter == SecretChatFilter.popular,
                    onTap: () => onFilterChanged(SecretChatFilter.popular),
                  ),
                  const SizedBox(width: 10),
                  _FilterChipButton(
                    key: const Key('forum_open_forum_tab'),
                    icon: Icons.groups_rounded,
                    label: 'Open Forum',
                    isSelected: isOpenForum,
                    onTap: () => onSpaceChanged?.call(ForumSpace.openForum),
                  ),
                  const SizedBox(width: 10),
                  _FilterChipButton(
                    label: 'My post',
                    isSelected:
                        !isOpenForum && selectedFilter == SecretChatFilter.mine,
                    onTap: () => onFilterChanged(SecretChatFilter.mine),
                  ),
                  const SizedBox(width: 10),
                  _FilterChipButton(
                    label: 'Saved ($savedCount)',
                    isSelected:
                        !isOpenForum &&
                        selectedFilter == SecretChatFilter.saved,
                    onTap: () => onFilterChanged(SecretChatFilter.saved),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant SecretChatHeaderDelegate oldDelegate) {
    return oldDelegate.selectedFilter != selectedFilter ||
        oldDelegate.selectedSpace != selectedSpace ||
        oldDelegate.savedCount != savedCount ||
        oldDelegate.searchQuery != searchQuery ||
        oldDelegate.profileAlias != profileAlias ||
        oldDelegate.profilePhotoUrl != profilePhotoUrl ||
        oldDelegate.onProfile != onProfile;
  }
}

class _SearchField extends StatefulWidget {
  const _SearchField({required this.initialValue, required this.onChanged});

  final String initialValue;
  final ValueChanged<String> onChanged;

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialValue);
  }

  @override
  void didUpdateWidget(covariant _SearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialValue != _controller.text) {
      _controller.text = widget.initialValue;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 42,
      child: TextField(
        controller: _controller,
        onChanged: widget.onChanged,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: 'Search Forum posts...',
          hintStyle: const TextStyle(
            color: SecretChatPalette.muted,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
          prefixIcon: const Icon(Icons.search_rounded, size: 20),
          filled: true,
          fillColor: Colors.white,
          contentPadding: EdgeInsets.zero,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(24),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(24),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(24),
            borderSide: const BorderSide(color: Colors.white, width: 1.5),
          ),
        ),
      ),
    );
  }
}

class _ProfileHeaderButton extends StatelessWidget {
  const _ProfileHeaderButton({
    required this.alias,
    required this.photoUrl,
    required this.onTap,
  });

  final String alias;
  final String? photoUrl;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final hasPhoto = photoUrl != null && photoUrl!.trim().isNotEmpty;
    return Tooltip(
      message: 'Forum Profile',
      child: Semantics(
        button: true,
        label: 'Forum Profile',
        child: Material(
          key: const Key('forum_profile_header_button'),
          color: Colors.white,
          shape: const CircleBorder(),
          elevation: 4,
          shadowColor: const Color(0x33000000),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: 46,
              height: 46,
              child: hasPhoto
                  ? Padding(
                      padding: const EdgeInsets.all(2),
                      child: SecretChatAvatar(
                        alias: alias,
                        photoUrl: photoUrl,
                        radius: 21,
                      ),
                    )
                  : const Icon(
                      Icons.person_outline_rounded,
                      color: SecretChatPalette.text,
                      size: 24,
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterChipButton extends StatelessWidget {
  const _FilterChipButton({
    super.key,
    required this.label,
    required this.isSelected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      duration: const Duration(milliseconds: 170),
      scale: isSelected ? 1.04 : 1,
      child: Material(
        color: isSelected ? SecretChatPalette.text : Colors.white,
        borderRadius: BorderRadius.circular(18),
        elevation: 3,
        shadowColor: const Color(0x22000000),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(
                    icon,
                    size: 14,
                    color: isSelected ? Colors.white : SecretChatPalette.text,
                  ),
                  const SizedBox(width: 5),
                ],
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: isSelected ? Colors.white : SecretChatPalette.text,
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
