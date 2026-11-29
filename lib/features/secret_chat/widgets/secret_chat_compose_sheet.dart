import 'package:flutter/material.dart';

import '../../../models/secret_chat_model.dart';
import '../domain/forum_live_check.dart';
import '../domain/secret_chat_safety_validator.dart';
import '../screens/secret_chat_screen.dart';
import 'secret_chat_background.dart';

class SecretChatComposeSheet extends StatefulWidget {
  const SecretChatComposeSheet({
    super.key,
    required this.categories,
    required this.onSubmit,
    this.onCheckText,
    this.initialSpace = ForumSpace.general,
    this.initialOpenForumTopic,
  });

  final List<SecretChatCategory> categories;
  final CreateSecretPost onSubmit;
  final CheckForumText? onCheckText;
  final ForumSpace initialSpace;
  final OpenForumTopic? initialOpenForumTopic;

  @override
  State<SecretChatComposeSheet> createState() => _SecretChatComposeSheetState();
}

class _SecretChatComposeSheetState extends State<SecretChatComposeSheet> {
  final _controller = TextEditingController();
  final _validator = const SecretChatSafetyValidator();
  final List<String> _selectedCategories = [];
  late ForumSpace _space = widget.initialSpace;
  late OpenForumTopic? _selectedTopic = widget.initialOpenForumTopic;
  bool _isSubmitting = false;
  SecretChatValidationResult? _validation;
  late final _liveCheck = ForumLiveCheck(widget.onCheckText, (result) {
    if (mounted) setState(() => _validation = result);
  });

  @override
  void initState() {
    super.initState();
    if (_space == ForumSpace.openForum && _selectedTopic != null) {
      _selectedCategories.add(_selectedTopic!.defaultCategory);
    }
  }

  @override
  void dispose() {
    _liveCheck.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.85;
    return PopScope(
      canPop: !_isSubmitting,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_isSubmitting)
                    const ClipRRect(
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(28),
                      ),
                      child: LinearProgressIndicator(
                        key: Key('forum_compose_loading_bar'),
                        minHeight: 3,
                        color: SecretChatPalette.gold,
                        backgroundColor: SecretChatPalette.background,
                      ),
                    ),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 18),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Center(
                            child: Container(
                              width: 44,
                              height: 5,
                              decoration: BoxDecoration(
                                color: const Color(0xFFE4D9B8),
                                borderRadius: BorderRadius.circular(99),
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _space == ForumSpace.openForum
                                      ? 'Post in Open Forum'
                                      : 'Share anonymously',
                                  style: const TextStyle(
                                    color: SecretChatPalette.text,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                              IconButton(
                                tooltip: 'Community language guidelines',
                                icon: const Icon(Icons.info_outline),
                                onPressed: _isSubmitting
                                    ? null
                                    : () => showDialog<void>(
                                        context: context,
                                        builder: (dialogContext) => AlertDialog(
                                          title: const Text(
                                            'Community language',
                                          ),
                                          content: const Text(
                                            forumLanguageGuideline,
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(dialogContext),
                                              child: const Text('OK'),
                                            ),
                                          ],
                                        ),
                                      ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Your post appears under your Forum Profile pseudonym and is filtered for mental health and wellbeing.',
                            style: TextStyle(
                              color: SecretChatPalette.muted,
                              fontSize: 12,
                              height: 1.3,
                            ),
                          ),
                          const SizedBox(height: 12),
                          SegmentedButton<ForumSpace>(
                            showSelectedIcon: false,
                            segments: const [
                              ButtonSegment(
                                value: ForumSpace.general,
                                label: Text('Forum'),
                                icon: Icon(Icons.forum_outlined, size: 16),
                              ),
                              ButtonSegment(
                                value: ForumSpace.openForum,
                                label: Text('Open Forum'),
                                icon: Icon(Icons.groups_outlined, size: 16),
                              ),
                            ],
                            selected: {_space},
                            onSelectionChanged: _isSubmitting
                                ? null
                                : (selection) {
                                    final next = selection.first;
                                    setState(() {
                                      _space = next;
                                      if (next == ForumSpace.openForum) {
                                        _selectedTopic ??=
                                            OpenForumTopic.values.first;
                                        if (_selectedCategories.isEmpty &&
                                            _selectedTopic != null) {
                                          _selectedCategories.add(
                                            _selectedTopic!.defaultCategory,
                                          );
                                        }
                                      }
                                      _validation = null;
                                    });
                                  },
                            style: SegmentedButton.styleFrom(
                              selectedBackgroundColor: SecretChatPalette.sun,
                              selectedForegroundColor: SecretChatPalette.text,
                              backgroundColor: SecretChatPalette.background,
                            ),
                          ),
                          if (_space == ForumSpace.openForum) ...[
                            const SizedBox(height: 12),
                            const Text(
                              'Choose an Open Forum topic (3 categories)',
                              style: TextStyle(
                                color: SecretChatPalette.text,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final topic in OpenForumTopic.values)
                                  ChoiceChip(
                                    avatar: Icon(topic.icon, size: 16),
                                    label: Text(topic.label),
                                    selected: _selectedTopic == topic,
                                    selectedColor: topic.color.withAlpha(115),
                                    onSelected: _isSubmitting
                                        ? null
                                        : (_) => setState(() {
                                            _selectedTopic = topic;
                                            if (_selectedCategories.isEmpty) {
                                              _selectedCategories.add(
                                                topic.defaultCategory,
                                              );
                                            }
                                          }),
                                  ),
                              ],
                            ),
                          ],
                          const SizedBox(height: 12),
                          Text(
                            _space == ForumSpace.openForum
                                ? 'Tags (up to 3)'
                                : 'Categories (choose 1 to 3)',
                            style: const TextStyle(
                              color: SecretChatPalette.text,
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final category in widget.categories)
                                FilterChip(
                                  label: Text(category.label),
                                  selected: _selectedCategories.contains(
                                    category.label,
                                  ),
                                  selectedColor: category.color.withAlpha(115),
                                  onSelected: _isSubmitting
                                      ? null
                                      : (selected) {
                                          if (selected &&
                                              _selectedCategories.length == 3) {
                                            ScaffoldMessenger.of(
                                              context,
                                            ).showSnackBar(
                                              const SnackBar(
                                                content: Text(
                                                  'You can choose up to 3 categories.',
                                                ),
                                              ),
                                            );
                                            return;
                                          }
                                          setState(() {
                                            if (selected) {
                                              _selectedCategories.add(
                                                category.label,
                                              );
                                            } else {
                                              _selectedCategories.remove(
                                                category.label,
                                              );
                                            }
                                          });
                                        },
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _controller,
                            enabled: !_isSubmitting,
                            minLines: 3,
                            maxLines: 5,
                            maxLength: SecretChatSafetyValidator.postMaxLength,
                            onChanged: (value) {
                              if (value.trim().isEmpty) {
                                setState(() => _validation = null);
                                return;
                              }
                              final local = _validator.validatePost(value);
                              setState(() => _validation = local);
                              if (local.isAllowed) _liveCheck.schedule(value);
                            },
                            decoration: InputDecoration(
                              hintText: _space == ForumSpace.openForum
                                  ? 'Start a discussion in ${_selectedTopic?.label ?? 'Open Forum'}...'
                                  : 'What would you like to share?',
                              filled: true,
                              fillColor: SecretChatPalette.background,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(18),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                          if (_validation != null)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Text(
                                _validation!.message,
                                style: TextStyle(
                                  color: _validation!.isAllowed
                                      ? const Color(0xFF167A56)
                                      : const Color(0xFFB45309),
                                  fontSize: 12,
                                  height: 1.25,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          const SizedBox(height: 10),
                          SizedBox(
                            width: double.infinity,
                            height: 48,
                            child: FilledButton.icon(
                              onPressed:
                                  _isSubmitting || blocksPublishing(_validation)
                                  ? null
                                  : _submit,
                              icon: _isSubmitting
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.send_rounded),
                              label: Text(
                                _isSubmitting
                                    ? 'Posting...'
                                    : _space == ForumSpace.openForum
                                    ? 'Post to Open Forum'
                                    : 'Post anonymously',
                              ),
                              style: FilledButton.styleFrom(
                                backgroundColor: SecretChatPalette.sun,
                                foregroundColor: SecretChatPalette.text,
                                textStyle: const TextStyle(
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _submit() async {
    final message = _controller.text.trim();
    if (message.isEmpty) return;
    if (_space == ForumSpace.openForum && _selectedTopic == null) {
      setState(
        () => _validation = const SecretChatValidationResult(
          code: SecretChatValidationCode.offTopic,
          message: 'Choose one of the 3 Open Forum topics.',
        ),
      );
      return;
    }
    final chosenCategories = _selectedCategories.isNotEmpty
        ? List<String>.unmodifiable(_selectedCategories)
        : (_space == ForumSpace.openForum && _selectedTopic != null
              ? <String>[_selectedTopic!.defaultCategory]
              : const <String>[]);
    if (chosenCategories.isEmpty) {
      setState(
        () => _validation = const SecretChatValidationResult(
          code: SecretChatValidationCode.offTopic,
          message: 'Choose at least one category.',
        ),
      );
      return;
    }
    final validation = _validator.validatePost(message);
    if (!validation.isAllowed) {
      setState(() => _validation = validation);
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      // Wait for the server so a moderation refusal keeps the draft here.
      await widget.onSubmit(
        message: message,
        categories: chosenCategories,
        forumSpace: _space,
        openForumTopic: _space == ForumSpace.openForum ? _selectedTopic : null,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on SecretChatValidationException catch (error) {
      if (mounted) setState(() => _validation = error.result);
    } catch (_) {
      if (mounted) {
        setState(
          () => _validation = const SecretChatValidationResult(
            code: SecretChatValidationCode.unsafe,
            message: 'Unable to post right now. Please try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }
}
