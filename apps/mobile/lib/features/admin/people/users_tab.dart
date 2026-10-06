import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/widgets/design_system.dart';
import '../../../core/widgets/state_widgets.dart';
import '../../../models/enums.dart';
import '../../profile/profile_providers.dart';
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

StatusTone roleTone(AppRole role) => switch (role) {
      AppRole.patient => StatusTone.neutral,
      AppRole.admin || AppRole.superAdmin => StatusTone.danger,
      AppRole.support => StatusTone.warning,
      _ => StatusTone.info,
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
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            controller: _searchController,
            onChanged: _onSearchChanged,
            textInputAction: TextInputAction.search,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              labelText: 'Search by name, phone or email',
            ),
          ),
        ),
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: ChoiceChip(
                  label: const Text('All'),
                  selected: _role == null,
                  onSelected: (_) {
                    if (_role == null) return;
                    _role = null;
                    _reload();
                  },
                ),
              ),
              for (final role in AppRole.values)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                  child: ChoiceChip(
                    label: Text(roleLabel(role)),
                    selected: _role == role,
                    onSelected: (_) {
                      if (_role == role) return;
                      _role = role;
                      _reload();
                    },
                  ),
                ),
            ],
          ),
        ),
        Expanded(child: _buildList()),
      ],
    );
  }

  Widget _buildList() {
    if (_loading) {
      return const Padding(padding: EdgeInsets.all(16), child: SkeletonList(count: 5));
    }
    if (_error != null) {
      return ErrorState(message: friendlyError(_error!), onRetry: _reload);
    }
    if (_users.isEmpty) {
      return const EmptyState(
        icon: Icons.people_outline,
        title: 'No users found',
        subtitle: 'Try a different search or role filter.',
      );
    }
    final footer = _hasMore || _loadMoreError != null ? 1 : 0;
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      itemCount: _users.length + footer,
      itemBuilder: (context, index) {
        if (index >= _users.length) {
          if (_loadMoreError != null) {
            return Padding(
              padding: const EdgeInsets.all(8),
              child: Column(
                children: [
                  Text(_loadMoreError!, textAlign: TextAlign.center),
                  TextButton(onPressed: _loadMore, child: const Text('Retry')),
                ],
              ),
            );
          }
          return const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          );
        }
        final person = _users[index];
        return Card(
          child: ListTile(
            onTap: () => _openUser(person),
            leading: CircleAvatar(
              child: Text(person.displayName.characters.first.toUpperCase()),
            ),
            title: Text(person.displayName, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(
              [
                if (person.contactLine.isNotEmpty) person.contactLine,
                if (person.createdAt != null) 'Joined ${_dateFormat.format(person.createdAt!.toLocal())}',
              ].join('\n'),
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            isThreeLine: true,
            trailing: StatusChip(label: roleLabel(person.role), tone: roleTone(person.role)),
          ),
        );
      },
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
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Change role?'),
        content: Text(
          'Change ${person.displayName} from ${roleLabel(_current)} to ${roleLabel(_selected)}? '
          'Their access changes immediately.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Change role'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return false;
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
        ? 'Loading your profile…'
        : isSelf
            ? 'You cannot change your own role. Ask another admin.'
            : lockedSuper
                ? 'Only a super admin can change a super admin.'
                : null;

    Widget detail(String label, String? value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 84, child: Text(label, style: theme.textTheme.bodySmall)),
              Expanded(
                child: SelectableText(
                  (value == null || value.isEmpty) ? '-' : value,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ],
          ),
        );

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 20,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(person.displayName, style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            detail('Phone', person.phone),
            detail('Email', person.email),
            detail('Role', roleLabel(_current)),
            detail(
              'Joined',
              person.createdAt == null ? null : _dateFormat.format(person.createdAt!.toLocal()),
            ),
            detail('User ID', person.id),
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
        ),
      ),
    );
  }
}
