import 'package:flutter/material.dart';
import 'package:cloud_functions/cloud_functions.dart';

import '../../../core/utils/student_identity_formatter.dart';
import '../../../models/profile_roles.dart';
import '../../../models/user_model.dart';
import '../../../repositories/admin_portal_repository.dart';
import '../domain/admin_management_models.dart';
import '../theme/admin_theme.dart';
import '../widgets/college_assignment_dialog.dart';
import '../widgets/app_user_directory_table.dart';

enum UserManagementCategory { students, employees, staff, admin }

class UserManagementPage extends StatefulWidget {
  const UserManagementPage({
    super.key,
    required this.repository,
    this.onOpenAcademicStructure,
    this.onOpenCreateAccount,
  });
  final AdminPortalRepository repository;
  final VoidCallback? onOpenAcademicStructure;
  final VoidCallback? onOpenCreateAccount;

  @override
  State<UserManagementPage> createState() => _UserManagementPageState();
}

class _UserManagementPageState extends State<UserManagementPage> {
  UserManagementCategory category = UserManagementCategory.students;
  String query = '';
  String staffRoleFilter = 'All roles';
  String staffStatusFilter = 'All account statuses';
  final Set<String> _updatingStaff = <String>{};
  final Set<String> _selectedStaffIds = <String>{};
  bool _bulkUpdatingStaff = false;
  String? _bulkActionInProgress;
  final searchController = TextEditingController();
  late Stream<List<UserModel>> _usersStream;

  @override
  void initState() {
    super.initState();
    _usersStream = widget.repository.watchUsers();
    _syncStaffAuthMetadata();
  }

  @override
  void didUpdateWidget(covariant UserManagementPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(widget.repository, oldWidget.repository)) {
      _usersStream = widget.repository.watchUsers();
    }
  }

  Future<void> _syncStaffAuthMetadata() async {
    if (!widget.repository.isSuperAdmin) return;
    try {
      await widget.repository.backfillStaffAccountAuthMetadata();
    } catch (_) {
      // The Firestore records still render if a metadata refresh is delayed.
    }
  }

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.repository.isSuperAdmin) {
      return const Center(
        child: Text('Super-administrator access is required.'),
      );
    }
    return Material(
      color: Colors.transparent,
      child: StreamBuilder<List<UserModel>>(
        stream: _usersStream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Unable to load user management.'));
          }
          final all = snapshot.data ?? const <UserModel>[];
          final staff = all
              .where(
                (user) =>
                    user.staffAccountStatus != null &&
                    user.accessRole != AccessRole.admin,
              )
              .toList();
          final admins = all
              .where((user) => user.accessRole == AccessRole.admin)
              .toList();
          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              MediaQuery.sizeOf(context).width < 600 ? 16 : 28,
              28,
              MediaQuery.sizeOf(context).width < 600 ? 16 : 28,
              40,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LayoutBuilder(
                  builder: (context, box) {
                    final heading = Text(
                      'Manage application accounts, staff access, and system roles.',
                      style: Theme.of(context).textTheme.bodyMedium,
                    );
                    final actions = Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        if (widget.onOpenCreateAccount != null)
                          FilledButton.icon(
                            onPressed: widget.onOpenCreateAccount,
                            icon: const Icon(Icons.person_add_alt_1_outlined),
                            label: const Text('Create Account'),
                          ),
                        OutlinedButton.icon(
                          onPressed:
                              widget.onOpenAcademicStructure ??
                              _showOrganizationDirectory,
                          icon: const Icon(Icons.account_tree_outlined),
                          label: const Text('Academic structure'),
                        ),
                      ],
                    );
                    if (box.maxWidth < 620) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          heading,
                          const SizedBox(height: 16),
                          actions,
                        ],
                      );
                    }
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: heading),
                        const SizedBox(width: 20),
                        actions,
                      ],
                    );
                  },
                ),
                const SizedBox(height: 24),
                _categoryNavigation(staff.length, admins.length),
                const SizedBox(height: 14),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: TextField(
                    controller: searchController,
                    onChanged: (value) =>
                        setState(() => query = value.trim().toLowerCase()),
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search, size: 20),
                      hintText: category == UserManagementCategory.students
                          ? 'Search student ID or name'
                          : category == UserManagementCategory.employees
                          ? 'Search employee ID or name'
                          : 'Search name, email, or employee ID',
                      suffixIcon: query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear search',
                              onPressed: () {
                                searchController.clear();
                                setState(() => query = '');
                              },
                              icon: const Icon(Icons.close, size: 18),
                            ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                if (category == UserManagementCategory.staff) ...[
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      _userFilter(
                        value: staffRoleFilter,
                        values: const [
                          'All roles',
                          'Portal Staff',
                          'Counselor',
                        ],
                        onChanged: (value) =>
                            setState(() => staffRoleFilter = value!),
                      ),
                      _userFilter(
                        value: staffStatusFilter,
                        values: const [
                          'All account statuses',
                          'Active',
                          'Inactive',
                          'Pending review',
                          'More information required',
                        ],
                        onChanged: (value) =>
                            setState(() => staffStatusFilter = value!),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],
                if (category == UserManagementCategory.staff) ...[
                  _staffTable(staff, all),
                  const SizedBox(height: 24),
                  _CollegeCounselorAssignmentsSection(
                    users: all,
                    repository: widget.repository,
                  ),
                ] else
                  Card(
                    child: Padding(
                      padding: EdgeInsets.all(
                        MediaQuery.sizeOf(context).width < 600 ? 12 : 20,
                      ),
                      child:
                          category == UserManagementCategory.students ||
                              category == UserManagementCategory.employees
                          ? _appUsersTable(all)
                          : _adminProfiles(admins),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  // A single connected navigation surface, not a row of unrelated chips.
  // Wide layouts distribute tabs evenly; narrow layouts scroll horizontally.
  Widget _categoryNavigation(int staffCount, int adminCount) {
    final tabs = <(UserManagementCategory, String)>[
      (UserManagementCategory.students, 'Students'),
      (UserManagementCategory.employees, 'Employees'),
      (UserManagementCategory.staff, 'Staff / Counselors ($staffCount)'),
      (UserManagementCategory.admin, 'Admin $adminCount'),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 720;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Container(
            key: const Key('user-category-segmented-nav'),
            width: wide ? constraints.maxWidth : null,
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AdminColors.surfaceMuted,
              border: Border.all(color: AdminColors.border),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisSize: wide ? MainAxisSize.max : MainAxisSize.min,
              children: [
                for (final tab in tabs)
                  if (wide)
                    Expanded(child: _categorySegment(tab.$1, tab.$2))
                  else
                    SizedBox(
                      width: tab.$1 == UserManagementCategory.staff ? 190 : 132,
                      child: _categorySegment(tab.$1, tab.$2),
                    ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _categorySegment(UserManagementCategory value, String label) {
    final selected = category == value;
    return Semantics(
      button: true,
      selected: selected,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 2),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: Key('user-tab-${value.name}'),
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() {
              category = value;
              query = '';
              searchController.clear();
            }),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 8),
              decoration: BoxDecoration(
                color: selected ? AdminColors.accentSoft : Colors.transparent,
                borderRadius: BorderRadius.circular(10),
                border: selected
                    ? Border.all(color: AdminColors.border)
                    : Border.all(color: Colors.transparent),
              ),
              child: Center(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    color: AdminColors.ink,
                    fontSize: 13,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _userFilter({
    required String value,
    required List<String> values,
    required ValueChanged<String?> onChanged,
  }) => SizedBox(
    width: 210,
    child: DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Filter'),
      items: values
          .map((item) => DropdownMenuItem(value: item, child: Text(item)))
          .toList(),
      onChanged: onChanged,
    ),
  );

  Widget _appUsersTable(List<UserModel> profiles) => AppUserDirectoryTable(
    repository: widget.repository,
    profiles: profiles,
    group: category == UserManagementCategory.employees
        ? AppDirectoryGroup.employees
        : AppDirectoryGroup.students,
    query: query,
  );

  Widget _staffTable(List<UserModel> values, List<UserModel> allUsers) {
    final staff = values
        .where(
          (user) =>
              query.isEmpty ||
              user.displayName.toLowerCase().contains(query) ||
              user.email.toLowerCase().contains(query) ||
              (user.employeeId ?? '').toLowerCase().contains(query),
        )
        .where((user) {
          final role = user.accessRole == AccessRole.counselor
              ? 'Counselor'
              : 'Portal Staff';
          final accountStatus = _accountStatus(user);
          return (staffRoleFilter == 'All roles' || role == staffRoleFilter) &&
              (staffStatusFilter == 'All account statuses' ||
                  accountStatus == staffStatusFilter);
        })
        .toList();
    if (staff.isEmpty) return const Text('No staff accounts found.');
    _selectedStaffIds.removeWhere((id) => !staff.any((user) => user.id == id));
    final activeSelected = staff
        .where(
          (user) =>
              _selectedStaffIds.contains(user.id) &&
              user.staffAccountStatus == StaffAccountStatus.approved,
        )
        .length;
    final suspendedSelected = staff
        .where(
          (user) =>
              _selectedStaffIds.contains(user.id) &&
              user.staffAccountStatus == StaffAccountStatus.disabled,
        )
        .length;
    final allSelected =
        staff.isNotEmpty && _selectedStaffIds.length == staff.length;
    final cards = staff
        .map(
          (user) => _StaffRecordCard(
            user: user,
            selected: _selectedStaffIds.contains(user.id),
            onSelected: (value) => setState(() {
              if (value) {
                _selectedStaffIds.add(user.id);
              } else {
                _selectedStaffIds.remove(user.id);
              }
            }),
            actions: _staffActions(user, allUsers),
          ),
        )
        .toList();
    final toolbar = Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Checkbox(
                value: allSelected,
                tristate: _selectedStaffIds.isNotEmpty && !allSelected,
                onChanged: (value) => setState(() {
                  if (allSelected || value == false) {
                    _selectedStaffIds.clear();
                  } else {
                    _selectedStaffIds.addAll(staff.map((user) => user.id));
                  }
                }),
              ),
              Text('Select all (${staff.length})'),
            ],
          ),
          if (_selectedStaffIds.isNotEmpty) ...[
            if (activeSelected > 0)
              OutlinedButton.icon(
                onPressed: _bulkUpdatingStaff
                    ? null
                    : () => _bulkStaffAction(staff, 'suspend'),
                icon: _bulkUpdatingStaff
                    ? const SizedBox(
                        width: 17,
                        height: 17,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.pause_circle_outline, size: 17),
                label: Text(
                  _bulkActionInProgress == 'suspend'
                      ? 'Setting accounts inactive…'
                      : 'Inactive account ($activeSelected)',
                ),
              ),
            if (suspendedSelected > 0)
              FilledButton.icon(
                onPressed: _bulkUpdatingStaff
                    ? null
                    : () => _bulkStaffAction(staff, 'reactivate'),
                icon: _bulkUpdatingStaff
                    ? const SizedBox(
                        width: 17,
                        height: 17,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.play_circle_outline, size: 17),
                label: Text(
                  _bulkActionInProgress == 'reactivate'
                      ? 'Reactivating accounts…'
                      : 'Reactivate selected ($suspendedSelected)',
                ),
              ),
            TextButton(
              onPressed: _bulkUpdatingStaff
                  ? null
                  : () => setState(() => _selectedStaffIds.clear()),
              child: const Text('Clear selection'),
            ),
          ],
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [toolbar, ...cards],
    );
  }

  Future<void> _bulkStaffAction(List<UserModel> staff, String action) async {
    if (_bulkUpdatingStaff) return;
    final selected = staff
        .where(
          (user) =>
              _selectedStaffIds.contains(user.id) &&
              (action == 'suspend'
                  ? user.staffAccountStatus == StaffAccountStatus.approved
                  : user.staffAccountStatus == StaffAccountStatus.disabled),
        )
        .toList();
    if (selected.isEmpty) return;
    final reason = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          '${action == 'suspend' ? 'Set inactive' : 'Reactivate'} ${selected.length} staff account${selected.length == 1 ? '' : 's'}?',
        ),
        content: TextField(
          controller: reason,
          minLines: 2,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: 'Reason',
            helperText: 'This reason will be recorded in the audit history.',
          ),
        ),
        actions: _confirmActions(
          dialogContext,
          action == 'suspend' ? 'Inactive accounts' : 'Reactivate accounts',
        ),
      ),
    );
    if (confirmed != true || reason.text.trim().length < 3) {
      reason.dispose();
      return;
    }
    setState(() {
      _bulkUpdatingStaff = true;
      _bulkActionInProgress = action;
      _updatingStaff.addAll(selected.map((user) => user.id));
    });
    try {
      final affected = await widget.repository.bulkManageStaffAccounts(
        userIds: selected.map((user) => user.id).toList(),
        action: action,
        reason: reason.text,
      );
      if (mounted) {
        setState(
          () => _selectedStaffIds.removeAll(selected.map((user) => user.id)),
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '$affected account${affected == 1 ? '' : 's'} updated successfully.',
            ),
          ),
        );
      }
    } on FirebaseFunctionsException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(_friendlyAdminError(error))));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'The selected accounts could not be updated. Please try again.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _updatingStaff.removeAll(selected.map((user) => user.id));
          _bulkUpdatingStaff = false;
          _bulkActionInProgress = null;
        });
      }
    }
    reason.dispose();
  }

  List<Widget> _staffActions(UserModel user, List<UserModel> allUsers) {
    final status = user.staffAccountStatus;
    return [
      OutlinedButton.icon(
        onPressed: _updatingStaff.contains(user.id)
            ? null
            : () => _openManageDrawer(user),
        icon: _updatingStaff.contains(user.id)
            ? const SizedBox(
                width: 17,
                height: 17,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.tune_outlined, size: 17),
        label: const Text('Manage'),
      ),
      PopupMenuButton<String>(
        tooltip: 'More staff actions',
        onSelected: _updatingStaff.contains(user.id)
            ? null
            : (action) => _handleStaffAction(user, action, allUsers),
        itemBuilder: (_) => [
          if (status == StaffAccountStatus.pending)
            const PopupMenuItem(
              value: 'verify',
              child: Text('Review invitation'),
            ),
          if (status == StaffAccountStatus.pending)
            const PopupMenuItem(
              value: 'reject',
              child: Text('Remove invitation'),
            ),
          if (status == StaffAccountStatus.approved)
            const PopupMenuItem(
              value: 'suspend',
              child: Text('Inactive account'),
            ),
          if (status == StaffAccountStatus.disabled)
            const PopupMenuItem(
              value: 'enable',
              child: Text('Reactivate account'),
            ),
          if (widget.repository.isSuperAdmin &&
              user.accessRole == AccessRole.counselor)
            const PopupMenuItem(
              value: 'colleges',
              child: Text('College assignments'),
            ),
          if (widget.repository.isSuperAdmin &&
              user.accessRole == AccessRole.portalStaff &&
              user.assignedCollegeIds.isNotEmpty)
            const PopupMenuItem(
              value: 'clear_legacy_colleges',
              child: Text('Clear legacy college assignments'),
            ),
          const PopupMenuItem(value: 'history', child: Text('Activity Log')),
        ],
      ),
    ];
  }

  Future<void> _handleStaffAction(
    UserModel user,
    String action,
    List<UserModel> allUsers,
  ) async {
    switch (action) {
      case 'verify':
        await _verify(user);
      case 'reject':
        await _reject(user);
      case 'suspend':
        await _setEnabled(user, false);
      case 'enable':
        await _setEnabled(user, true);
      case 'colleges':
        await showCollegeAssignmentDialog(
          context,
          repository: widget.repository,
          user: user,
          allUsers: allUsers,
        );
      case 'clear_legacy_colleges':
        await _clearLegacyStaffColleges(user);
      case 'history':
        await _openManageDrawer(user, historyOnly: true);
    }
  }

  Future<void> _clearLegacyStaffColleges(UserModel user) async {
    final cleaned = await showDialog<bool>(
      context: context,
      builder: (_) =>
          _LegacyStaffCleanupDialog(user: user, repository: widget.repository),
    );
    if (cleaned == true && mounted && Scaffold.maybeOf(context) != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Legacy portal staff college assignments cleared.'),
        ),
      );
    }
  }

  Widget _adminProfiles(List<UserModel> admins) {
    if (admins.isEmpty) {
      return const Text('The configured administrator profile was not found.');
    }
    return Column(
      children: admins
          .map(
            (user) => Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const CircleAvatar(
                    backgroundColor: AdminColors.accentSoft,
                    child: Icon(Icons.admin_panel_settings_outlined),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user.displayName,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          formatStudentIdentifier(
                            studentNumber: user.schoolId,
                            email: user.email,
                            fallback: user.employeeId ?? '',
                          ),
                          style: const TextStyle(
                            color: AdminColors.muted,
                            fontSize: 12,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            const _UserBadge(
                              label: 'Protected administrator',
                              highlighted: true,
                            ),
                            if ((user.employeeId ?? '').isNotEmpty)
                              _UserBadge(label: user.employeeId!),
                            if ((user.position ?? '').isNotEmpty)
                              _UserBadge(label: user.position!),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          )
          .toList(),
    );
  }

  Future<void> _verify(UserModel user) async {
    try {
      await widget.repository.recordAuditEvent(
        action: 'STAFF_ACCESS_REQUEST_VIEWED',
        category: 'USER_MANAGEMENT',
        targetType: 'staff',
        targetId: user.id,
      );
    } catch (_) {
      // Reviewing a request remains available if audit delivery is temporarily unavailable.
    }
    if (!mounted) return;
    var role = user.requestedRole == AccessRole.counselor
        ? AccessRole.counselor
        : AccessRole.portalStaff;
    final emailVerified =
        user.verificationStatus == VerificationStatus.verified &&
        user.registrationStatus != 'email_verification_required';
    final reason = TextEditingController();
    final decision = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (_, setDialogState) => AlertDialog(
          title: Text('Review access request — ${user.displayName}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '${formatStudentIdentifier(studentNumber: user.schoolId, email: user.email, fallback: user.employeeId ?? '')}\nEmployee ID: ${user.employeeId ?? 'Not provided'}\nPosition: ${user.position ?? 'Not provided'}',
                  style: const TextStyle(
                    color: AdminColors.muted,
                    height: 1.45,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: Row(
                  children: [
                    Icon(
                      emailVerified
                          ? Icons.verified_outlined
                          : Icons.mark_email_unread_outlined,
                      size: 18,
                      color: emailVerified
                          ? AdminColors.accentStrong
                          : AdminColors.muted,
                    ),
                    const SizedBox(width: 7),
                    Text(
                      emailVerified
                          ? 'Email verified — ready for review'
                          : 'Waiting for email verification',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: emailVerified ? null : AdminColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Requested role: ${_accessRoleLabel(user.requestedRole == AccessRole.counselor ? AccessRole.counselor : AccessRole.portalStaff)}',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(height: 6),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'PACC Staff: appointments, schedules, inquiries, and limited administrative information.\nCounselor: authorized counseling profiles, assessment summaries, and counseling workflows.',
                  style: TextStyle(
                    color: AdminColors.muted,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              DropdownButtonFormField<AccessRole>(
                initialValue: role,
                decoration: const InputDecoration(labelText: 'New role'),
                items: const [
                  DropdownMenuItem(
                    value: AccessRole.portalStaff,
                    child: Text('Portal Staff'),
                  ),
                  DropdownMenuItem(
                    value: AccessRole.counselor,
                    child: Text('Counselor'),
                  ),
                ],
                onChanged: emailVerified
                    ? (value) {
                        if (value != null) setDialogState(() => role = value);
                      }
                    : null,
              ),
              const SizedBox(height: 10),
              TextField(
                controller: reason,
                decoration: const InputDecoration(labelText: 'Approval reason'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: emailVerified
                  ? () => Navigator.pop(dialogContext, 'more_information')
                  : null,
              child: const Text('Request more information'),
            ),
            FilledButton(
              onPressed: emailVerified
                  ? () => Navigator.pop(dialogContext, 'approve')
                  : null,
              child: const Text('Approve access'),
            ),
          ],
        ),
      ),
    );
    if (decision != null && reason.text.trim().length < 3) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Enter at least 3 characters in the review reason.'),
          ),
        );
      }
    } else if (decision != null) {
      setState(() => _updatingStaff.add(user.id));
      try {
        await widget.repository.reviewStaffRegistration(
          userId: user.id,
          approve: decision == 'approve',
          accessRole: role,
          reason: reason.text,
          decision: decision,
        );
        if (mounted) {
          await showDialog<void>(
            context: context,
            builder: (dialogContext) => AlertDialog(
              title: Text(
                decision == 'approve'
                    ? 'Access approved'
                    : 'More information requested',
              ),
              content: Text(
                decision == 'approve'
                    ? '${user.displayName} can now sign in with ${_accessRoleLabel(role)} access.'
                    : '${user.displayName} remains pending until the requested information is provided.',
              ),
              actions: [
                FilledButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Done'),
                ),
              ],
            ),
          );
        }
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(_friendlyAdminError(error))));
        }
      } finally {
        if (mounted) setState(() => _updatingStaff.remove(user.id));
      }
    }
    reason.dispose();
  }

  String _friendlyAdminError(Object error) {
    if (error is FirebaseFunctionsException) {
      return switch (error.code) {
        'failed-precondition' =>
          'This request is no longer pending. Refresh the list and try again.',
        'permission-denied' =>
          'You do not have permission to review this request.',
        'invalid-argument' =>
          'Check the selected role and review reason, then try again.',
        'not-found' => 'The staff request could not be found.',
        _ => 'The request could not be updated. Please try again.',
      };
    }
    return 'The request could not be updated. Please try again.';
  }

  Future<void> _reject(UserModel user) async {
    final reason = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Reject ${user.displayName}'),
        content: TextField(
          controller: reason,
          decoration: const InputDecoration(labelText: 'Rejection reason'),
        ),
        actions: _confirmActions(dialogContext, 'Reject'),
      ),
    );
    if (confirmed == true && reason.text.trim().length >= 3) {
      if (_updatingStaff.contains(user.id)) return;
      setState(() => _updatingStaff.add(user.id));
      try {
        await widget.repository.reviewStaffRegistration(
          userId: user.id,
          approve: false,
          accessRole: AccessRole.portalStaff,
          reason: reason.text,
        );
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(_friendlyAdminError(error))));
        }
      } finally {
        if (mounted) setState(() => _updatingStaff.remove(user.id));
      }
    }
    reason.dispose();
  }

  // Kept as a compatibility entry point for callers from older admin builds.
  // ignore: unused_element
  Future<void> _review(UserModel user) {
    final auditStream = widget.repository.watchAdminAudit(user.id);
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Staff registration — ${user.displayName}'),
        content: SizedBox(
          width: 620,
          child: ListView(
            shrinkWrap: true,
            children: [
              _detail(
                'Account ID / Email',
                formatStudentIdentifier(
                  studentNumber: user.schoolId,
                  email: user.email,
                  fallback: user.employeeId ?? '',
                ),
              ),
              _detail('Employee ID', user.employeeId),
              _detail('Position', user.position),
              _detail('Department', user.department),
              if (user.accessRole == AccessRole.counselor ||
                  user.assignedCollegeIds.isNotEmpty)
                _detail(
                  user.accessRole == AccessRole.counselor
                      ? 'Assigned colleges'
                      : 'Legacy college assignments',
                  user.assignedCollegeIds.isEmpty
                      ? 'Unassigned'
                      : '${user.assignedCollegeIds.length} assigned',
                ),
              _detail('Course', user.course),
              _detail('Account status', user.staffAccountStatus?.label),
              _detail('Portal role', user.accessRole.storedValue),
              _detail('Registered', _date(user.createdAt)),
              _detail('Verified', _date(user.verifiedAt)),
              const Divider(),
              const Text(
                'Audit history',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              StreamBuilder<List<AdminAuditEvent>>(
                stream: auditStream,
                builder: (_, snapshot) => Column(
                  children: (snapshot.data ?? const [])
                      .map(
                        (event) => ListTile(
                          dense: true,
                          title: Text(event.action),
                          subtitle: Text(event.reason),
                          trailing: Text(_date(event.createdAt)),
                        ),
                      )
                      .toList(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _openManageDrawer(
    UserModel user, {
    bool historyOnly = false,
  }) => showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close manage access',
    pageBuilder: (context, animation, secondaryAnimation) => Align(
      alignment: Alignment.centerRight,
      child: Material(
        color: Theme.of(context).colorScheme.surface,
        child: SizedBox(
          width: MediaQuery.sizeOf(context).width < 560
              ? MediaQuery.sizeOf(context).width
              : 500,
          height: double.infinity,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 22, 24, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          historyOnly ? 'Activity Log' : 'Manage access',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AdminColors.accentSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user.displayName,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          formatStudentIdentifier(
                            studentNumber: user.schoolId,
                            email: user.email,
                            fallback: user.employeeId ?? '',
                          ),
                          style: const TextStyle(color: AdminColors.muted),
                        ),
                        const SizedBox(height: 9),
                        Wrap(
                          spacing: 8,
                          children: [
                            _UserBadge(
                              label: _accessRoleLabel(user.accessRole),
                              highlighted: true,
                            ),
                            _UserBadge(label: _accountStatus(user)),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (!historyOnly) ...[
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final roleDetail = _detail(
                          'Role',
                          _accessRoleLabel(user.accessRole),
                        );
                        final statusDetail = _detail(
                          'Account status',
                          _accountStatus(user),
                        );
                        if (constraints.maxWidth < 420) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [roleDetail, statusDetail],
                          );
                        }
                        return Row(
                          children: [
                            Expanded(child: roleDetail),
                            Expanded(child: statusDetail),
                          ],
                        );
                      },
                    ),
                    _detail('Last sign-in', _date(user.lastSignInAt)),
                    _detail('Last active', _date(user.lastActiveAt)),
                    _detail('Account created', _date(user.createdAt)),
                    _detail('Department', user.department ?? user.departmentId),
                    const SizedBox(height: 10),
                    const Text(
                      'Available permissions',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    ..._rolePermissions(
                      user.accessRole == AccessRole.counselor
                          ? AccessRole.counselor
                          : AccessRole.portalStaff,
                    ).map(
                      (item) => Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.check,
                              size: 16,
                              color: AdminColors.success,
                            ),
                            const SizedBox(width: 8),
                            Expanded(child: Text(item)),
                          ],
                        ),
                      ),
                    ),
                    const Divider(height: 26),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (user.staffAccountStatus ==
                            StaffAccountStatus.approved)
                          OutlinedButton.icon(
                            onPressed: () async {
                              Navigator.pop(context);
                              await _changeRole(user);
                            },
                            icon: const Icon(Icons.manage_accounts_outlined),
                            label: const Text('Change role'),
                          ),
                        if (user.staffAccountStatus ==
                            StaffAccountStatus.approved)
                          OutlinedButton.icon(
                            onPressed: () async {
                              Navigator.pop(context);
                              await _setEnabled(user, false);
                            },
                            icon: const Icon(Icons.block_outlined),
                            label: const Text('Inactive account'),
                          ),
                        if (user.staffAccountStatus ==
                            StaffAccountStatus.disabled)
                          FilledButton.icon(
                            onPressed: () async {
                              Navigator.pop(context);
                              await _setEnabled(user, true);
                            },
                            icon: const Icon(Icons.play_circle_outline),
                            label: const Text('Reactivate account'),
                          ),
                        if (user.staffAccountStatus ==
                            StaffAccountStatus.pending)
                          FilledButton.icon(
                            onPressed: () async {
                              Navigator.pop(context);
                              await _verify(user);
                            },
                            icon: const Icon(Icons.verified_user_outlined),
                            label: const Text('Review invitation'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    const Text(
                      'Access and activity history',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Expanded(
                    child: _ActivityLogView(
                      repository: widget.repository,
                      user: user,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );

  Widget _detail(String label, String? value) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 13, color: AdminColors.muted),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            (value ?? '').isEmpty ? '—' : value!,
            textAlign: TextAlign.end,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    ),
  );

  Future<void> _changeRole(UserModel user) async {
    var role = user.accessRole == AccessRole.counselor
        ? AccessRole.counselor
        : AccessRole.portalStaff;
    final reason = TextEditingController();
    String? reasonError;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (_, setDialogState) => AlertDialog(
          title: Text('Change account role — ${user.displayName}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Current role: ${user.accessRole == AccessRole.counselor ? 'Counselor' : 'Portal Staff'}',
                style: const TextStyle(color: AdminColors.muted),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<AccessRole>(
                initialValue: role,
                decoration: const InputDecoration(labelText: 'New role'),
                items: const [
                  DropdownMenuItem(
                    value: AccessRole.portalStaff,
                    child: Text('Portal Staff'),
                  ),
                  DropdownMenuItem(
                    value: AccessRole.counselor,
                    child: Text('Counselor'),
                  ),
                ],
                onChanged: (v) {
                  if (v != null) setDialogState(() => role = v);
                },
              ),
              const SizedBox(height: 14),
              const Text(
                'This role will allow the user to:',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              ..._rolePermissions(role).map(
                (permission) => Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('•  '),
                      Expanded(child: Text(permission)),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: reason,
                decoration: InputDecoration(
                  labelText: 'Reason for change',
                  helperText: 'This reason is recorded in the audit log.',
                  errorText: reasonError,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (reason.text.trim().length < 3) {
                  setDialogState(
                    () => reasonError = 'Enter at least 3 characters.',
                  );
                  return;
                }
                Navigator.pop(dialogContext, true);
              },
              child: const Text('Change role'),
            ),
          ],
        ),
      ),
    );
    if (confirmed == true && reason.text.trim().length >= 3) {
      if (_updatingStaff.contains(user.id)) return;
      setState(() => _updatingStaff.add(user.id));
      try {
        await widget.repository.assignAccessRole(
          userId: user.id,
          accessRole: role,
          reason: reason.text,
        );
      } catch (error) {
        if (mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(_friendlyAdminError(error))));
        }
      } finally {
        if (mounted) setState(() => _updatingStaff.remove(user.id));
      }
    }
    reason.dispose();
  }

  List<String> _rolePermissions(AccessRole role) => role == AccessRole.counselor
      ? const [
          'Access counseling appointments',
          'Manage assigned schedules',
          'View authorized counseling profiles',
          'Respond to inquiries',
        ]
      : const [
          'Access appointments and scheduling',
          'View limited staff operations',
          'No access to counseling reports or profiles',
        ];

  Future<void> _setEnabled(UserModel user, bool enabled) async {
    final reason = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          '${enabled ? 'Reactivate account' : 'Inactive account'} — ${user.displayName}',
        ),
        content: TextField(
          controller: reason,
          decoration: const InputDecoration(labelText: 'Reason'),
        ),
        actions: _confirmActions(
          dialogContext,
          enabled ? 'Reactivate account' : 'Inactive account',
        ),
      ),
    );
    if (confirmed == true && reason.text.trim().length >= 3) {
      setState(() => _updatingStaff.add(user.id));
      try {
        await widget.repository.setStaffAccountEnabled(
          userId: user.id,
          enabled: enabled,
          reason: reason.text,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                '${user.displayName} is now ${enabled ? 'active' : 'inactive'}.',
              ),
            ),
          );
        }
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'The account status could not be updated. Please try again.',
              ),
            ),
          );
        }
      } finally {
        if (mounted) setState(() => _updatingStaff.remove(user.id));
      }
    }
    reason.dispose();
  }

  List<Widget> _confirmActions(BuildContext context, String action) => [
    TextButton(
      onPressed: () => Navigator.pop(context, false),
      child: const Text('Cancel'),
    ),
    FilledButton(
      onPressed: () => Navigator.pop(context, true),
      child: Text(action),
    ),
  ];

  Future<void> _showOrganizationDirectory() {
    final collegesStream = widget.repository.watchColleges();
    final departmentsStream = widget.repository.watchDepartments();
    final coursesStream = widget.repository.watchCourses();
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Organization Directory'),
        content: SizedBox(
          width: 650,
          child: SingleChildScrollView(
            child: Column(
              children: [
                _organizationList<College>(
                  'college',
                  'Colleges',
                  collegesStream,
                ),
                _organizationList<Department>(
                  'department',
                  'Departments',
                  departmentsStream,
                ),
                _organizationList<Course>('course', 'Courses', coursesStream),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _organizationList<T extends OrganizationRecord>(
    String kind,
    String title,
    Stream<List<T>> stream,
  ) => StreamBuilder<List<T>>(
    stream: stream,
    builder: (_, snapshot) => ExpansionTile(
      title: Text('$title (${snapshot.data?.length ?? 0})'),
      trailing: IconButton(
        tooltip: 'Add $title',
        onPressed: () => _editOrganization(kind),
        icon: const Icon(Icons.add),
      ),
      children: (snapshot.data ?? <T>[])
          .map(
            (record) => ListTile(
              title: Text(record.name),
              subtitle: Text(record.code),
              trailing: Icon(
                record.active ? Icons.check_circle : Icons.pause_circle,
              ),
              onTap: () => _editOrganization(kind, record: record),
            ),
          )
          .toList(),
    ),
  );

  Future<void> _editOrganization(
    String kind, {
    OrganizationRecord? record,
  }) async {
    final name = TextEditingController(text: record?.name);
    final code = TextEditingController(text: record?.code);
    final colleges = kind == 'course'
        ? await widget.repository.watchColleges().first
        : const <College>[];
    String? collegeId = record is Course ? record.collegeId : null;
    var active = record?.active ?? true;
    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (_, setDialogState) => AlertDialog(
          title: Text('${record == null ? 'Add' : 'Edit'} $kind'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              TextField(
                controller: code,
                decoration: const InputDecoration(labelText: 'Code'),
              ),
              if (kind == 'course')
                DropdownButtonFormField<String>(
                  initialValue: collegeId,
                  decoration: const InputDecoration(labelText: 'College'),
                  items: colleges
                      .where((college) => college.active)
                      .map(
                        (college) => DropdownMenuItem(
                          value: college.id,
                          child: Text(college.name),
                        ),
                      )
                      .toList(),
                  onChanged: (value) => setDialogState(() => collegeId = value),
                ),
              SwitchListTile(
                value: active,
                title: const Text('Active'),
                onChanged: (value) => setDialogState(() => active = value),
              ),
            ],
          ),
          actions: _confirmActions(dialogContext, 'Save'),
        ),
      ),
    );
    if (confirmed == true &&
        name.text.trim().length >= 2 &&
        code.text.trim().isNotEmpty &&
        (kind != 'course' || collegeId != null)) {
      await widget.repository.saveOrganizationRecord(
        kind: kind,
        id: record?.id,
        name: name.text,
        code: code.text,
        active: active,
        collegeId: collegeId ?? '',
      );
    }
    name.dispose();
    code.dispose();
  }
}

class _StaffRecordCard extends StatelessWidget {
  const _StaffRecordCard({
    required this.user,
    required this.actions,
    required this.selected,
    required this.onSelected,
  });

  final UserModel user;
  final List<Widget> actions;
  final bool selected;
  final ValueChanged<bool> onSelected;

  @override
  Widget build(BuildContext context) {
    final role = switch (user.accessRole) {
      AccessRole.portalStaff => 'Portal Staff',
      AccessRole.counselor => 'Counselor',
      AccessRole.admin => 'Administrator',
      AccessRole.appUser => 'App user',
    };
    final displayRole = user.staffAccountStatus == StaffAccountStatus.pending
        ? 'Requested: ${_accessRoleLabel(user.requestedRole == AccessRole.counselor ? AccessRole.counselor : AccessRole.portalStaff)}'
        : role;
    final status = _accountStatus(user);
    final position = [
      user.position,
      user.department ?? user.departmentId,
    ].whereType<String>().where((value) => value.trim().isNotEmpty).join(' • ');

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AdminColors.surface,
        border: Border.all(color: AdminColors.border),
        borderRadius: BorderRadius.circular(10),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final identity = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(
                value: selected,
                onChanged: (value) => onSelected(value ?? false),
              ),
              CircleAvatar(
                radius: 20,
                backgroundColor: AdminColors.accentSoft,
                child: Text(
                  user.displayName.trim().isEmpty
                      ? '?'
                      : user.displayName.trim()[0].toUpperCase(),
                  style: const TextStyle(
                    color: AdminColors.ink,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      user.displayName,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formatStudentIdentifier(
                        studentNumber: user.schoolId,
                        email: user.email,
                        fallback: user.employeeId ?? '',
                      ),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AdminColors.muted,
                        fontSize: 12,
                      ),
                    ),
                    if (position.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text(position, style: const TextStyle(fontSize: 13)),
                    ],
                    if ((user.employeeId ?? '').isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        'Employee ID ${user.employeeId}',
                        style: const TextStyle(
                          color: AdminColors.muted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                    const SizedBox(height: 3),
                    Text(
                      'Last active: ${_date(user.lastActiveAt)}',
                      style: const TextStyle(
                        color: AdminColors.muted,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
          final metadata = Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _UserBadge(label: displayRole, highlighted: true),
              _UserBadge(
                label: user.staffAccountStatus == StaffAccountStatus.pending
                    ? 'Pending review'
                    : status,
              ),
              ...actions,
            ],
          );
          if (box.maxWidth < 720) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [identity, const SizedBox(height: 14), metadata],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: identity),
              const SizedBox(width: 20),
              Expanded(
                child: Align(alignment: Alignment.centerRight, child: metadata),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _ActivityLogView extends StatefulWidget {
  const _ActivityLogView({required this.repository, required this.user});
  final AdminPortalRepository repository;
  final UserModel user;

  @override
  State<_ActivityLogView> createState() => _ActivityLogViewState();
}

class _ActivityLogViewState extends State<_ActivityLogView> {
  String category = 'All modules';
  String period = 'Last 30 days';
  String actionFilter = 'All actions';
  List<AdminAuditEvent> events = const [];
  DateTime? cursor;
  bool loading = true;
  bool loadingMore = false;
  bool hasMore = false;
  String? error;

  static const categories = [
    'All modules',
    'Authentication',
    'User Management',
    'Profiling',
    'Appointments',
    'Schedule',
    'Inquiries',
    'Reports',
    'System',
  ];
  static const actions = [
    'All actions',
    'Role changed',
    'Access revoked',
    'Account set inactive',
    'Account reactivated',
    'Registration approved',
    'Signed in',
    'Signed out',
    'Appointment confirmed',
    'Appointment rescheduled',
    'Appointment completed',
    'Schedule adjustment requested',
    'Student information viewed',
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool more = false}) async {
    if (more) {
      setState(() => loadingMore = true);
    } else {
      setState(() {
        loading = true;
        error = null;
        events = const [];
        cursor = null;
      });
    }
    try {
      final result = await widget.repository.fetchAuditLogPage(
        targetUserId: widget.user.id,
        category: category == 'All modules'
            ? ''
            : category.toUpperCase().replaceAll(' ', '_'),
        action: _actionValue(),
        before: cursor,
        after: _periodStart(),
      );
      if (!mounted) return;
      setState(() {
        events = [...events, ...result.events];
        hasMore = result.hasMore;
        if (result.events.isNotEmpty) cursor = result.events.last.createdAt;
        loading = false;
        loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        loading = false;
        loadingMore = false;
        error = _actionValue() == 'STUDENT_PERSONAL_INFO_VIEWED'
            ? 'Activity log unavailable: a required database index is not deployed.'
            : "We couldn't load this activity log.";
      });
    }
  }

  DateTime? _periodStart() {
    final now = DateTime.now();
    return switch (period) {
      'Today' => DateTime(now.year, now.month, now.day),
      'Last 7 days' => now.subtract(const Duration(days: 7)),
      'This month' => DateTime(now.year, now.month),
      'Last 30 days' => now.subtract(const Duration(days: 30)),
      _ => null,
    };
  }

  String _actionValue() => switch (actionFilter) {
    'Role changed' => 'STAFF_ROLE_CHANGED',
    'Access revoked' => 'STAFF_ACCESS_REVOKED',
    'Account set inactive' => 'STAFF_ACCOUNT_SUSPENDED',
    'Account reactivated' => 'STAFF_ACCOUNT_REACTIVATED',
    'Registration approved' => 'STAFF_REGISTRATION_APPROVED',
    'Signed in' => 'STAFF_SIGNED_IN',
    'Signed out' => 'STAFF_SIGNED_OUT',
    'Appointment confirmed' => 'APPOINTMENT_CONFIRMED',
    'Appointment rescheduled' => 'APPOINTMENT_RESCHEDULED',
    'Appointment completed' => 'APPOINTMENT_COMPLETED',
    'Schedule adjustment requested' => 'APPOINTMENT_ADJUSTMENT_REQUESTED',
    'Student information viewed' => 'STUDENT_PERSONAL_INFO_VIEWED',
    _ => '',
  };

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    if (error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(error!),
            const SizedBox(height: 10),
            FilledButton(onPressed: _load, child: const Text('Try Again')),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _filter(category, categories, (value) {
              category = value!;
              _load();
            }),
            _filter(actionFilter, actions, (value) {
              actionFilter = value!;
              _load();
            }),
            _filter(
              period,
              const [
                'Today',
                'Last 7 days',
                'Last 30 days',
                'This month',
                'All time',
              ],
              (value) {
                period = value!;
                _load();
              },
            ),
          ],
        ),
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text(
            'Student information views appear under their own filter.',
            style: TextStyle(fontSize: 12, color: AdminColors.muted),
          ),
        ),
        if (events.isEmpty)
          const Expanded(
            child: Center(child: Text('No activity matches these filters.')),
          )
        else
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.only(top: 12),
              itemCount: events.length + (hasMore ? 1 : 0),
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (_, index) {
                if (index == events.length) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: OutlinedButton(
                        onPressed: loadingMore ? null : () => _load(more: true),
                        child: Text(loadingMore ? 'Loading…' : 'Load more'),
                      ),
                    ),
                  );
                }
                final event = events[index];
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.history),
                  title: Text(_auditActionLabel(event.action)),
                  subtitle: Text(
                    [
                      _auditCategoryLabel(event.category),
                      if ((event.targetId ?? '').isNotEmpty)
                        '${event.targetType ?? 'Record'} • ${event.targetId}',
                      if (event.reason.isNotEmpty) event.reason,
                    ].join('\n'),
                  ),
                  trailing: Text(_date(event.createdAt)),
                  onTap: () => _showDetails(event),
                );
              },
            ),
          ),
      ],
    );
  }

  Widget _filter(
    String value,
    List<String> values,
    ValueChanged<String?> onChanged,
  ) => SizedBox(
    width: 180,
    child: DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'Filter'),
      items: values
          .map((item) => DropdownMenuItem(value: item, child: Text(item)))
          .toList(),
      onChanged: onChanged,
    ),
  );

  void _showDetails(AdminAuditEvent event) => showDialog<void>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text(_auditActionLabel(event.action)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Performed by: ${event.actorNameSnapshot.isEmpty ? 'Administrator' : event.actorNameSnapshot}',
          ),
          Text(
            'Role at the time: ${_accessRoleLabel(AccessRole.parse(event.actorRoleSnapshot))}',
          ),
          Text('Module: ${_auditCategoryLabel(event.category)}'),
          if ((event.targetId ?? '').isNotEmpty)
            Text('Target: ${event.targetId}'),
          if (event.reason.isNotEmpty) Text('Reason: ${event.reason}'),
          Text('Timestamp: ${_date(event.createdAt)}'),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}

class _UserBadge extends StatelessWidget {
  const _UserBadge({required this.label, this.highlighted = false});

  final String label;
  final bool highlighted;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    decoration: BoxDecoration(
      color: highlighted ? AdminColors.accentSoft : AdminColors.surfaceMuted,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      label,
      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
    ),
  );
}

String _accountStatus(UserModel user) => switch (user.staffAccountStatus) {
  StaffAccountStatus.approved => 'Active',
  StaffAccountStatus.pending =>
    user.registrationStatus == 'more_information_required'
        ? 'More information required'
        : user.registrationStatus == 'email_verification_required'
        ? 'Waiting for email'
        : 'Pending review',
  StaffAccountStatus.disabled => 'Inactive',
  StaffAccountStatus.rejected => 'Closed',
  null => 'Unknown',
};

String _accessRoleLabel(AccessRole role) => switch (role) {
  AccessRole.portalStaff => 'Portal Staff',
  AccessRole.counselor => 'Counselor',
  AccessRole.admin => 'Administrator',
  AccessRole.appUser => 'App user',
};

String _auditActionLabel(String action) => switch (action) {
  'STAFF_ROLE_CHANGED' => 'Role changed',
  'STAFF_ACCESS_REVOKED' => 'Portal access revoked',
  'STAFF_ACCOUNT_SUSPENDED' => 'Account set inactive',
  'STAFF_ACCOUNT_REACTIVATED' => 'Account reactivated',
  'STAFF_ACCOUNT_ACTIVATED' => 'Account activated',
  'STAFF_COLLEGE_ASSIGNMENTS_UPDATED' =>
    'Counselor college assignments updated',
  'COLLEGE_COUNSELOR_TRANSFERRED' => 'College counselor transferred',
  'STAFF_REGISTRATION_APPROVED' => 'Staff registration approved',
  'STAFF_REGISTRATION_REJECTED' => 'Staff registration removed',
  'STUDENT_PERSONAL_INFO_VIEWED' => 'Student information viewed',
  'accessRoleAssigned' => 'Role changed',
  'staffAccountEnabled' => 'Account reactivated',
  'staffAccountDisabled' => 'Account set inactive',
  'staffRegistrationApproved' => 'Invitation accepted',
  'staffRegistrationRejected' => 'Invitation removed',
  _ => action.isEmpty ? 'Access updated' : action,
};

String _auditCategoryLabel(String category) => switch (category) {
  'AUTHENTICATION' => 'Authentication',
  'USER_MANAGEMENT' => 'User Management',
  'PROFILING' => 'Profiling',
  'APPOINTMENTS' => 'Appointments',
  'SCHEDULE' => 'Schedule',
  'INQUIRIES' => 'Inquiries',
  'REPORTS' => 'Reports',
  'SYSTEM' => 'System',
  'SECURITY' => 'Security',
  _ => category.isEmpty ? 'User Management' : category,
};

String _date(DateTime? value) => value == null
    ? '—'
    : '${value.year}-${value.month.toString().padLeft(2, '0')}-${value.day.toString().padLeft(2, '0')}';

class _LegacyStaffCleanupDialog extends StatefulWidget {
  const _LegacyStaffCleanupDialog({
    required this.user,
    required this.repository,
  });

  final UserModel user;
  final AdminPortalRepository repository;

  @override
  State<_LegacyStaffCleanupDialog> createState() =>
      _LegacyStaffCleanupDialogState();
}

class _LegacyStaffCleanupDialogState extends State<_LegacyStaffCleanupDialog> {
  final _reason = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repository.setStaffCollegeAssignments(
        userId: widget.user.id,
        collegeIds: const [],
        expectedRevision: widget.user.collegeAssignmentRevision,
        reason: _reason.text.trim(),
      );
      if (mounted) Navigator.of(context).pop(true);
    } on FirebaseFunctionsException catch (error) {
      if (!mounted) return;
      setState(
        () => _error = error.message?.trim().isNotEmpty == true
            ? error.message!
            : 'Unable to clear legacy assignments (${error.code}).',
      );
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Unable to clear legacy assignments.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      'Clear legacy college assignments · ${widget.user.displayName}',
    ),
    content: SizedBox(
      width: 460,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Portal staff accounts can no longer hold college assignments. '
              'Removing ${widget.user.assignedCollegeIds.length} legacy assignment'
              '${widget.user.assignedCollegeIds.length == 1 ? '' : 's'}.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _reason,
              enabled: !_saving,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Reason for cleanup',
                helperText: 'Minimum 3 characters; recorded in audit history.',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 10),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: _saving ? null : () => Navigator.of(context).pop(false),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: !_saving && _reason.text.trim().length >= 3 ? _submit : null,
        child: const Text('Clear assignments'),
      ),
    ],
  );
}

enum _CollegeCounselorAssignmentFilter { all, assigned, unassigned, conflicts }

class _CollegeCounselorAssignmentsSection extends StatefulWidget {
  const _CollegeCounselorAssignmentsSection({
    required this.users,
    required this.repository,
  });

  final List<UserModel> users;
  final AdminPortalRepository repository;

  @override
  State<_CollegeCounselorAssignmentsSection> createState() =>
      _CollegeCounselorAssignmentsSectionState();
}

class _CollegeCounselorAssignmentsSectionState
    extends State<_CollegeCounselorAssignmentsSection> {
  _CollegeCounselorAssignmentFilter _filter =
      _CollegeCounselorAssignmentFilter.all;
  String _search = '';
  final _searchController = TextEditingController();
  late final Stream<List<College>> _collegesStream = widget.repository
      .watchColleges();

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _statusFor(College college, List<UserModel> owners) {
    if (owners.length > 1) return 'Conflict';
    if (owners.length == 1) return 'Assigned';
    return college.active ? 'Unassigned' : 'Inactive';
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.repository.isSuperAdmin) return const SizedBox.shrink();

    final eligibleCounselors =
        widget.users.where(isEligibleCounselorAccount).toList()
          ..sort((a, b) => a.displayName.compareTo(b.displayName));
    final ownersByCollege = <String, List<UserModel>>{};
    final legacyStaffByCollege = <String, List<UserModel>>{};
    for (final user in widget.users) {
      if (user.assignedCollegeIds.isEmpty) continue;
      if (user.accessRole == AccessRole.counselor) {
        for (final cid in user.assignedCollegeIds) {
          (ownersByCollege[cid] ??= []).add(user);
        }
      } else if (user.accessRole == AccessRole.portalStaff) {
        for (final cid in user.assignedCollegeIds) {
          (legacyStaffByCollege[cid] ??= []).add(user);
        }
      }
    }

    return Card(
      key: const Key('college-counselor-assignments-section'),
      child: Padding(
        padding: EdgeInsets.all(
          MediaQuery.sizeOf(context).width < 600 ? 14 : 22,
        ),
        child: StreamBuilder<List<College>>(
          stream: _collegesStream,
          builder: (context, snapshot) {
            final colleges = [...(snapshot.data ?? const <College>[])]
              ..sort((a, b) => a.name.compareTo(b.name));
            var assignedCount = 0;
            var unassignedCount = 0;
            var conflictCount = 0;
            for (final college in colleges) {
              final owners = ownersByCollege[college.id] ?? const [];
              if (owners.length > 1) {
                conflictCount += 1;
              } else if (owners.length == 1) {
                assignedCount += 1;
              } else if (college.active) {
                unassignedCount += 1;
              }
            }

            final filtered = colleges.where((college) {
              final owners = ownersByCollege[college.id] ?? const [];
              final status = _statusFor(college, owners);
              final matchesFilter = switch (_filter) {
                _CollegeCounselorAssignmentFilter.all => true,
                _CollegeCounselorAssignmentFilter.assigned =>
                  status == 'Assigned',
                _CollegeCounselorAssignmentFilter.unassigned =>
                  status == 'Unassigned',
                _CollegeCounselorAssignmentFilter.conflicts =>
                  status == 'Conflict',
              };
              if (!matchesFilter) return false;
              if (_search.isEmpty) return true;
              return college.name.toLowerCase().contains(_search) ||
                  college.code.toLowerCase().contains(_search);
            }).toList();

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'College Counselor Assignments',
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  'Each college may have at most one assigned counselor. One '
                  'counselor may serve multiple colleges.',
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(color: AdminColors.muted),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _UserBadge(
                      label: '$assignedCount Assigned',
                      highlighted: true,
                    ),
                    _UserBadge(label: '$unassignedCount Unassigned'),
                    if (conflictCount > 0)
                      _UserBadge(label: '$conflictCount Conflicts'),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 280,
                      child: TextField(
                        key: const Key('college-assignment-search'),
                        controller: _searchController,
                        onChanged: (value) => setState(
                          () => _search = value.trim().toLowerCase(),
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          prefixIcon: const Icon(Icons.search, size: 18),
                          hintText: 'Search college name or code',
                          suffixIcon: _search.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Clear college search',
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _search = '');
                                  },
                                  icon: const Icon(Icons.close, size: 16),
                                ),
                        ),
                      ),
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final option in const [
                          (
                            _CollegeCounselorAssignmentFilter.all,
                            'All Colleges',
                          ),
                          (
                            _CollegeCounselorAssignmentFilter.assigned,
                            'Assigned',
                          ),
                          (
                            _CollegeCounselorAssignmentFilter.unassigned,
                            'Unassigned',
                          ),
                          (
                            _CollegeCounselorAssignmentFilter.conflicts,
                            'Conflicts',
                          ),
                        ])
                          ChoiceChip(
                            label: Text(option.$2),
                            selected: _filter == option.$1,
                            onSelected: (_) =>
                                setState(() => _filter = option.$1),
                          ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (snapshot.hasError)
                  const Text('Unable to load college assignments.')
                else if (!snapshot.hasData)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (filtered.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text('No colleges match the selected filter.'),
                  )
                else
                  Column(
                    children: [
                      for (final college in filtered)
                        _CollegeAssignmentRow(
                          college: college,
                          owners: ownersByCollege[college.id] ?? const [],
                          legacyStaff:
                              legacyStaffByCollege[college.id] ?? const [],
                          status: _statusFor(
                            college,
                            ownersByCollege[college.id] ?? const [],
                          ),
                          eligibleCounselors: eligibleCounselors,
                          repository: widget.repository,
                        ),
                    ],
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _CollegeAssignmentRow extends StatelessWidget {
  const _CollegeAssignmentRow({
    required this.college,
    required this.owners,
    required this.legacyStaff,
    required this.status,
    required this.eligibleCounselors,
    required this.repository,
  });

  final College college;
  final List<UserModel> owners;
  final List<UserModel> legacyStaff;
  final String status;
  final List<UserModel> eligibleCounselors;
  final AdminPortalRepository repository;

  @override
  Widget build(BuildContext context) {
    final counselorText = owners.isEmpty
        ? 'Unassigned'
        : owners.map((u) => u.displayName).join(', ');
    final statusColor = switch (status) {
      'Assigned' => AdminColors.accentSoft,
      'Conflict' => Colors.red.withValues(alpha: 0.14),
      'Inactive' => AdminColors.surfaceMuted,
      _ => AdminColors.canvas,
    };

    Future<void> openTransfer({bool readOnly = false}) =>
        showCollegeCounselorTransferDialog(
          context,
          repository: repository,
          college: college,
          currentOwners: owners,
          eligibleCounselors: eligibleCounselors,
          readOnly: readOnly,
        );

    final actionButtons = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        if (status == 'Conflict')
          FilledButton(
            onPressed: () => openTransfer(),
            child: const Text('Resolve Conflict'),
          )
        else if (status == 'Assigned') ...[
          OutlinedButton(
            onPressed: () => openTransfer(readOnly: true),
            child: const Text('View'),
          ),
          FilledButton.tonal(
            onPressed: () => openTransfer(),
            child: const Text('Change'),
          ),
        ] else if (status == 'Unassigned')
          FilledButton.tonal(
            onPressed: () => openTransfer(),
            child: const Text('Assign'),
          )
        else
          OutlinedButton(
            onPressed: () => openTransfer(readOnly: true),
            child: const Text('View'),
          ),
      ],
    );

    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              college.name,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
            ),
            if (college.code.isNotEmpty)
              _UserBadge(label: 'Code ${college.code}'),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: statusColor,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: AdminColors.border),
              ),
              child: Text(
                status,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          'Assigned counselor: $counselorText',
          style: const TextStyle(fontSize: 13),
        ),
        if (!college.active && status == 'Assigned')
          const Padding(
            padding: EdgeInsets.only(top: 3),
            child: Text(
              'College archived — existing counselor may retain or release assignment.',
              style: TextStyle(color: AdminColors.muted, fontSize: 12),
            ),
          ),
        if (legacyStaff.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              'Legacy portal staff reference (${legacyStaff.length}) — clear from staff menu.',
              style: const TextStyle(color: AdminColors.muted, fontSize: 12),
            ),
          ),
      ],
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AdminColors.surface,
        border: Border.all(color: AdminColors.border),
        borderRadius: BorderRadius.circular(10),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 640) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [info, const SizedBox(height: 12), actionButtons],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(child: info),
              const SizedBox(width: 16),
              actionButtons,
            ],
          );
        },
      ),
    );
  }
}
