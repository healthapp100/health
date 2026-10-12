import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/design_system.dart';
import '../../../core/widgets/state_widgets.dart';
import '../../../models/enums.dart';
import '../../profile/profile_providers.dart';
import '../shared/admin_widgets.dart';
import 'people_models.dart';
import 'people_providers.dart';
import 'people_service.dart';

const _pageSize = 25;

String roleLabel(AppRole role) => switch (role) {
      AppRole.patient => 'Patient',
      AppRole.doctor => 'Doctor',
      AppRole.nutritionist => 'Nutritionist',
      AppRole.labStaff => 'Lab staff',
      AppRole.support => 'Support',
      AppRole.admin => 'Admin',
      AppRole.superAdmin => 'Super admin',
    };

final _dateFormat = DateFormat('d MMM y');

class UsersTab extends ConsumerStatefulWidget {
  const UsersTab({super.key});

  @override
  ConsumerState<UsersTab> createState() => _UsersTabState();
}

class _UsersTabState extends ConsumerState<UsersTab> {
  final _searchController = TextEditingController();
  final _scrollController = ScrollController();
  Timer? _debounce;
  AppRole? _role;
  String _query = '';
  List<PersonSummary> _users = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  Object? _error;
  String? _loadMoreError;

  /// Bumped whenever the query/filter changes so a slow, superseded response is discarded.
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _reload();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.extentAfter < 300) _loadMore();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      final next = sanitizeSearch(value);
      if (next == _query) return;
      _query = next;
      _reload();
    });
  }

  Future<void> _reload() async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
      _loadMoreError = null;
      _hasMore = true;
      _loadingMore = false;
    });
    try {
      final page = await ref
          .read(adminPeopleServiceProvider)
          .listUsers(query: _query, role: _role, offset: 0, limit: _pageSize);
      if (!mounted || generation != _generation) return;
      setState(() {
        _users = page;
        _hasMore = page.length == _pageSize;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || !_hasMore || _error != null) return;
    final generation = _generation;
    setState(() {
      _loadingMore = true;
      _loadMoreError = null;
    });
    try {
      final page = await ref
          .read(adminPeopleServiceProvider)
          .listUsers(query: _query, role: _role, offset: _users.length, limit: _pageSize);
      if (!mounted || generation != _generation) return;
      final known = _users.map((u) => u.id).toSet();
      setState(() {
        _users = [..._users, ...page.where((u) => !known.contains(u.id))];
        _hasMore = page.length == _pageSize;
        _loadingMore = false;
      });
    } catch (e) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _loadMoreError = friendlyError(e);
        _loadingMore = false;
      });
    }
  }

  void _onRoleChanged(PersonSummary person, AppRole role) {
    final index = _users.indexWhere((u) => u.id == person.id);
    if (index < 0) return;
    setState(() {
      final updated = PersonSummary(
        id: person.id,
        role: role,
        fullName: person.fullName,
        phone: person.phone,
        email: person.email,
        createdAt: person.createdAt,
      );
      _users = [..._users]..[index] = updated;
      // A filtered list should no longer show someone who left the filtered role.
      if (_role != null && role != _role) _users.removeAt(index);
    });
  }

  Future<void> _openUser(PersonSummary person) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _UserSheet(
        person: person,
        onChanged: (role) => _onRoleChanged(person, role),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
          child: SearchField(controller: _searchController, onChanged: _onSearchChanged),
        ),
        FilterBar(
          children: [
            FilterPill(
              label: 'All',
              selected: _role == null,
              onTap: () {
                if (_role == null) return;
                _role = null;
                _reload();
              },
            ),
            for (final role in AppRole.values)
              FilterPill(
                label: roleLabel(role),
                selected: _role == role,
                onTap: () {
                  if (_role == role) return;
                  _role = role;
                  _reload();
                },
              ),
          ],
        ),
        Expanded(child: _buildList()),
      ],
    );
  }

  Widget _buildList() {
    if (_loading) {
      return const Padding(padding: EdgeInsets.all(20), child: SkeletonList(count: 5));
    }
    if (_error != null) {
      return ErrorState(message: friendlyError(_error!), onRetry: _reload);
    }
    if (_users.isEmpty) {
      return const EmptyState(
        icon: Icons.people_outline,
        title: 'No one matches',
        subtitle: 'Try a different search or role.',
      );
    }
    final p = Palette.of(context);
    final footer = _hasMore || _loadMoreError != null ? 1 : 0;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: p.raised,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
          border: Border.all(color: p.hairline),
        ),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(11)),
          child: ListView.builder(
            controller: _scrollController,
            padding: const EdgeInsets.only(bottom: 24),
            itemCount: _users.length + footer,
            itemBuilder: (context, index) {
              if (index >= _users.length) {
                return PagingFooter(
                  loading: _loadMoreError == null,
                  error: _loadMoreError,
                  onRetry: _loadMore,
                );
              }
              final person = _users[index];
              final detail = [
                if (person.contactLine.isNotEmpty) person.contactLine,
                if (person.createdAt != null)
                  'Joined ${_dateFormat.format(person.createdAt!.toLocal())}',
              ].join('  ·  ');
              return DecoratedBox(
                decoration: BoxDecoration(
                  border: index == 0 ? null : Border(top: BorderSide(color: p.hairline)),
                ),
                child: RuledRow(
                  title: person.displayName,
                  subtitle: detail.isEmpty ? null : detail,
                  trailing: RoleTag(role: person.role),
                  onTap: () => _openUser(person),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// A role as a small quiet tag. Staff roles are set a shade darker than patients so they stand
/// out when scanning a long list.
class RoleTag extends StatelessWidget {
  final AppRole role;
  const RoleTag({super.key, required this.role});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final staff = role != AppRole.patient;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: staff ? p.pineSoft : p.sunken,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        roleLabel(role),
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: staff ? p.pineDeep : p.inkMuted,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}

class _UserSheet extends ConsumerStatefulWidget {
  final PersonSummary person;
  final ValueChanged<AppRole> onChanged;
  const _UserSheet({required this.person, required this.onChanged});

  @override
  ConsumerState<_UserSheet> createState() => _UserSheetState();
}

class _UserSheetState extends ConsumerState<_UserSheet> {
  late AppRole _current = widget.person.role;
  late AppRole _selected = widget.person.role;

  Future<bool> _save() async {
    final person = widget.person;
    final confirmed = await confirmAction(
      context,
      title: 'Change role?',
      body: '${person.displayName} will go from ${roleLabel(_current)} to ${roleLabel(_selected)}. '
          'Their access changes straight away.',
      action: 'Change role',
    );
    if (!confirmed || !mounted) return false;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref.read(adminPeopleServiceProvider).updateRole(person.id, _selected);
      if (!mounted) return false;
      setState(() => _current = _selected);
      widget.onChanged(_selected);
      messenger.showSnackBar(
        SnackBar(content: Text('${person.displayName} is now ${roleLabel(_selected)}.')),
      );
      return true;
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final person = widget.person;
    final theme = Theme.of(context);
    final own = ref.watch(ownProfileProvider).value;
    final viewerIsSuper = own?.role == AppRole.superAdmin;
    final isSelf = own != null && own.id == person.id;
    final lockedSuper = person.role == AppRole.superAdmin && !viewerIsSuper;
    final canEdit = own != null && !isSelf && !lockedSuper;
    final options = AppRole.values
        .where((r) => r != AppRole.superAdmin || viewerIsSuper || _current == AppRole.superAdmin)
        .toList();
    final hint = own == null
        ? 'Loading your profile.'
        : isSelf
            ? 'You cannot change your own role. Ask another admin.'
            : lockedSuper
                ? 'Only a super admin can change a super admin.'
                : null;

    return SheetFrame(
      title: person.displayName,
      trailing: RoleTag(role: _current),
      children: [
        RuledList(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Column(
                children: [
                  DetailRow('Phone', person.phone, labelWidth: 84),
                  DetailRow('Email', person.email, labelWidth: 84),
                  DetailRow(
                    'Joined',
                    person.createdAt == null
                        ? null
                        : _dateFormat.format(person.createdAt!.toLocal()),
                    labelWidth: 84,
                  ),
                  DetailRow('User ID', person.id, labelWidth: 84),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<AppRole>(
          initialValue: _selected,
          decoration: const InputDecoration(labelText: 'Role'),
          items: [
            for (final r in options) DropdownMenuItem(value: r, child: Text(roleLabel(r))),
          ],
          onChanged: canEdit ? (r) => setState(() => _selected = r ?? _selected) : null,
        ),
        if (hint != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(hint, style: theme.textTheme.bodySmall),
          ),
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: AnimatedConfirmButton(
            label: 'Save role',
            successLabel: 'Saved',
            enabled: canEdit && _selected != _current,
            onPressed: _save,
            onSuccessComplete: () {
              if (mounted) Navigator.of(context).pop();
            },
          ),
        ),
      ],
    );
  }
}
