import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/supabase/supabase_client.dart';
import '../../../core/widgets/design_system.dart';
import '../../../core/widgets/state_widgets.dart';
import 'people_models.dart';
import 'people_providers.dart';
import 'people_service.dart';
import 'users_tab.dart' show roleLabel;

final _dateFormat = DateFormat('d MMM y');

class ProvidersTab extends ConsumerStatefulWidget {
  const ProvidersTab({super.key});

  @override
  ConsumerState<ProvidersTab> createState() => _ProvidersTabState();
}

class _ProvidersTabState extends ConsumerState<ProvidersTab> {
  VerificationFilter _filter = VerificationFilter.pending;

  void _refresh() => ref.invalidate(providerCredentialsProvider);

  Future<void> _openDetail(ProviderCredential credential) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _CredentialSheet(credential: credential),
    );
    if (changed == true) _refresh();
  }

  Future<void> _openAdd() async {
    final added = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => const _AddProviderSheet(),
    );
    if (added == true) _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(providerCredentialsProvider(_filter));
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openAdd,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Add provider'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<VerificationFilter>(
                segments: const [
                  ButtonSegment(value: VerificationFilter.pending, label: Text('Pending')),
                  ButtonSegment(value: VerificationFilter.verified, label: Text('Verified')),
                  ButtonSegment(value: VerificationFilter.all, label: Text('All')),
                ],
                selected: {_filter},
                onSelectionChanged: (s) => setState(() => _filter = s.first),
              ),
            ),
          ),
          Expanded(
            child: async.when(
              loading: () =>
                  const Padding(padding: EdgeInsets.all(16), child: SkeletonList(count: 4)),
              error: (e, _) => ErrorState(
                message: friendlyError(e),
                onRetry: () => ref.invalidate(providerCredentialsProvider(_filter)),
              ),
              data: (items) {
                if (items.isEmpty) {
                  return EmptyState(
                    icon: Icons.verified_user_outlined,
                    title: switch (_filter) {
                      VerificationFilter.pending => 'No pending submissions',
                      VerificationFilter.verified => 'No verified providers yet',
                      VerificationFilter.all => 'No provider submissions yet',
                    },
                  );
                }
                return ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final c = items[index];
                    return Card(
                      child: ListTile(
                        onTap: () => _openDetail(c),
                        leading: const CircleAvatar(child: Icon(Icons.medical_services_outlined)),
                        title: Text(c.displayName, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                          [
                            if (c.profile != null) roleLabel(c.profile!.role),
                            if (c.specialty != null && c.specialty!.isNotEmpty) c.specialty!,
                            'Reg. ${c.registrationNumber}',
                          ].join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: StatusChip(
                          label: c.verified ? 'Verified' : 'Pending',
                          tone: c.verified ? StatusTone.success : StatusTone.warning,
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _CredentialSheet extends ConsumerStatefulWidget {
  final ProviderCredential credential;
  const _CredentialSheet({required this.credential});

  @override
  ConsumerState<_CredentialSheet> createState() => _CredentialSheetState();
}

class _CredentialSheetState extends ConsumerState<_CredentialSheet> {
  bool _busy = false;

  Future<bool> _confirm(String title, String body, String action) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(action),
          ),
        ],
      ),
    );
    return ok == true && mounted;
  }

  /// Runs [action]; closes the sheet (reporting a change) on success, SnackBar on failure.
  Future<void> _run(Future<void> Function() action, String success) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _busy = true);
    try {
      await action();
      messenger.showSnackBar(SnackBar(content: Text(success)));
      if (mounted) navigator.pop(true);
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _approve() async {
    final adminId = ref.read(supabaseClientProvider).auth.currentUser?.id;
    if (adminId == null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('You are signed out. Please sign in again.')));
      return;
    }
    final c = widget.credential;
    await _run(
      () => ref.read(adminPeopleServiceProvider).approve(c.profileId, adminId),
      '${c.displayName} verified.',
    );
  }

  Future<void> _revoke() async {
    final c = widget.credential;
    if (!await _confirm(
      'Revoke verification?',
      '${c.displayName} will be removed from the patient-facing provider directory '
          'and can no longer be booked.',
      'Revoke',
    )) {
      return;
    }
    await _run(
      () => ref.read(adminPeopleServiceProvider).revoke(c.profileId),
      'Verification revoked.',
    );
  }

  Future<void> _remove() async {
    final c = widget.credential;
    if (!await _confirm(
      'Remove submission?',
      'The credential record for ${c.displayName} will be permanently deleted. '
          'This cannot be undone.',
      'Remove',
    )) {
      return;
    }
    await _run(
      () => ref.read(adminPeopleServiceProvider).remove(c.profileId),
      'Submission removed.',
    );
  }

  Future<void> _openDocument(Uri uri) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!opened) {
        messenger.showSnackBar(const SnackBar(content: Text('Could not open the document.')));
      }
    } catch (_) {
      messenger.showSnackBar(const SnackBar(content: Text('Could not open the document.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.credential;
    final theme = Theme.of(context);

    Widget row(String label, String? value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 120, child: Text(label, style: theme.textTheme.bodySmall)),
              Expanded(
                child: SelectableText(
                  (value == null || value.isEmpty) ? '-' : value,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ],
          ),
        );

    final docUri = c.documentUri;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(child: Text(c.displayName, style: theme.textTheme.titleLarge)),
                StatusChip(
                  label: c.verified ? 'Verified' : 'Pending',
                  tone: c.verified ? StatusTone.success : StatusTone.warning,
                ),
              ],
            ),
            const SizedBox(height: 8),
            row('Role', c.profile == null ? null : roleLabel(c.profile!.role)),
            row('Phone', c.profile?.phone),
            row('Email', c.profile?.email),
            const Divider(height: 24),
            row('Registration no.', c.registrationNumber),
            row('Council', c.registrationCouncil),
            row('Specialty', c.specialty),
            row('Experience', c.yearsExperience == null ? null : '${c.yearsExperience} years'),
            if (c.verified && c.verifiedAt != null)
              row('Verified on', _dateFormat.format(c.verifiedAt!.toLocal())),
            const SizedBox(height: 8),
            Text('Document', style: theme.textTheme.bodySmall),
            if (docUri != null)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => _openDocument(docUri),
                  icon: const Icon(Icons.open_in_new),
                  label: const Text('Open registration document'),
                ),
              )
            else
              SelectableText(
                (c.documentUrl == null || c.documentUrl!.trim().isEmpty)
                    ? 'No document attached'
                    : 'Storage path: ${c.documentUrl}',
                style: theme.textTheme.bodyMedium,
              ),
            if (c.profile != null && !c.profile!.hasName)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  'This provider has no name on their profile and would show to patients '
                  'with no name.',
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
                ),
              ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (!c.verified)
                  FilledButton.icon(
                    onPressed: _busy ? null : _approve,
                    icon: const Icon(Icons.verified_outlined),
                    label: const Text('Approve'),
                  ),
                if (c.verified)
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _revoke,
                    icon: const Icon(Icons.remove_moderator_outlined),
                    label: const Text('Revoke'),
                  ),
                OutlinedButton.icon(
                  onPressed: _busy ? null : _remove,
                  style: OutlinedButton.styleFrom(foregroundColor: theme.colorScheme.error),
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Remove submission'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AddProviderSheet extends ConsumerStatefulWidget {
  const _AddProviderSheet();

  @override
  ConsumerState<_AddProviderSheet> createState() => _AddProviderSheetState();
}

class _AddProviderSheetState extends ConsumerState<_AddProviderSheet> {
  final _formKey = GlobalKey<FormState>();
  final _searchController = TextEditingController();
  final _regNo = TextEditingController();
  final _council = TextEditingController();
  final _specialty = TextEditingController();
  final _years = TextEditingController();
  final _document = TextEditingController();
  Timer? _debounce;
  PersonSummary? _picked;
  List<PersonSummary> _results = const [];
  bool _searching = true;
  Object? _searchError;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _search('');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    for (final c in [_searchController, _regNo, _council, _specialty, _years, _document]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _search(String query) async {
    final id = ++_requestId;
    setState(() {
      _searching = true;
      _searchError = null;
    });
    try {
      final results = await ref.read(adminPeopleServiceProvider).searchProviderProfiles(query);
      if (!mounted || id != _requestId) return;
      setState(() {
        _results = results;
        _searching = false;
      });
    } catch (e) {
      if (!mounted || id != _requestId) return;
      setState(() {
        _searchError = e;
        _searching = false;
      });
    }
  }

  Future<bool> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return false;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final doc = _document.text.trim();
      final specialty = _specialty.text.trim();
      await ref.read(adminPeopleServiceProvider).addCredential(
            profileId: _picked!.id,
            registrationNumber: _regNo.text.trim(),
            registrationCouncil: _council.text.trim(),
            specialty: specialty.isEmpty ? null : specialty,
            yearsExperience: int.tryParse(_years.text.trim()),
            documentUrl: doc.isEmpty ? null : doc,
          );
      if (!mounted) return false;
      messenger.showSnackBar(
        const SnackBar(content: Text('Provider added. Approve it to make it bookable.')),
      );
      return true;
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyError(e))));
      return false;
    }
  }

  String? _required(String? v) => (v == null || v.trim().isEmpty) ? 'Required' : null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final picked = _picked;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
      child: picked == null ? _buildPicker(theme) : _buildForm(theme, picked),
    );
  }

  Widget _buildPicker(ThemeData theme) {
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.6,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Choose a provider profile', style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            'Doctors, nutritionists and lab staff. Change someone\'s role under Users first '
            'if they are not listed.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _searchController,
            autofocus: true,
            onChanged: (v) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 300), () => _search(v));
            },
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              labelText: 'Search by name, phone or email',
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _searching
                ? const Center(child: CircularProgressIndicator())
                : _searchError != null
                    ? ErrorState(
                        message: friendlyError(_searchError!),
                        onRetry: () => _search(_searchController.text),
                      )
                    : _results.isEmpty
                        ? const EmptyState(
                            icon: Icons.person_search_outlined,
                            title: 'No matching provider profiles',
                          )
                        : ListView.builder(
                            itemCount: _results.length,
                            itemBuilder: (context, index) {
                              final p = _results[index];
                              return ListTile(
                                leading: const CircleAvatar(child: Icon(Icons.person_outline)),
                                title: Text(p.displayName),
                                subtitle: Text(
                                  [roleLabel(p.role), if (p.contactLine.isNotEmpty) p.contactLine]
                                      .join(' · '),
                                ),
                                onTap: () => setState(() => _picked = p),
                              );
                            },
                          ),
          ),
        ],
      ),
    );
  }

  Widget _buildForm(ThemeData theme, PersonSummary picked) {
    return SingleChildScrollView(
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Add provider', style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const CircleAvatar(child: Icon(Icons.person_outline)),
              title: Text(picked.displayName),
              subtitle: Text(roleLabel(picked.role)),
              trailing: TextButton(
                onPressed: () => setState(() => _picked = null),
                child: const Text('Change'),
              ),
            ),
            if (!picked.hasName)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Warning: this profile has no name. Once verified, the provider will show to '
                  'patients with no name. Ask them to complete their profile first.',
                  style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error),
                ),
              ),
            TextFormField(
              controller: _regNo,
              validator: _required,
              decoration: const InputDecoration(labelText: 'Registration number'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _council,
              validator: _required,
              decoration: const InputDecoration(labelText: 'Registration council'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _specialty,
              decoration: const InputDecoration(labelText: 'Specialty (optional)'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _years,
              keyboardType: TextInputType.number,
              validator: (v) {
                final t = v?.trim() ?? '';
                if (t.isEmpty) return null;
                final n = int.tryParse(t);
                return (n == null || n < 0 || n > 70) ? 'Enter 0-70' : null;
              },
              decoration: const InputDecoration(labelText: 'Years of experience (optional)'),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _document,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'Document URL or storage path (optional)',
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: AnimatedConfirmButton(
                label: 'Add provider',
                successLabel: 'Added',
                onPressed: _submit,
                onSuccessComplete: () {
                  if (mounted) Navigator.of(context).pop(true);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
