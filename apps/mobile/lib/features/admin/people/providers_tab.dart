import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/supabase/supabase_client.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/design_system.dart';
import '../../../core/widgets/state_widgets.dart';
import '../shared/admin_widgets.dart';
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
    final p = Palette.of(context);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentedButton<VerificationFilter>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: VerificationFilter.pending, label: Text('Pending')),
                  ButtonSegment(value: VerificationFilter.verified, label: Text('Verified')),
                  ButtonSegment(value: VerificationFilter.all, label: Text('All')),
                ],
                selected: {_filter},
                onSelectionChanged: (s) => setState(() => _filter = s.first),
              ),
              OutlinedButton.icon(
                onPressed: _openAdd,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add provider'),
              ),
            ],
          ),
        ),
        Expanded(
          child: async.when(
            loading: () =>
                const Padding(padding: EdgeInsets.all(20), child: SkeletonList(count: 4)),
            error: (e, _) => ErrorState(
              message: friendlyError(e),
              onRetry: () => ref.invalidate(providerCredentialsProvider(_filter)),
            ),
            data: (items) {
              if (items.isEmpty) {
                return EmptyState(
                  icon: Icons.verified_user_outlined,
                  title: switch (_filter) {
                    VerificationFilter.pending => 'No submissions to review',
                    VerificationFilter.verified => 'No verified providers yet',
                    VerificationFilter.all => 'No provider submissions yet',
                  },
                  subtitle: _filter == VerificationFilter.pending
                      ? 'New credential submissions will queue here.'
                      : null,
                );
              }
              return ListView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      '${items.length} ${items.length == 1 ? 'provider' : 'providers'}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  RuledList(
                    children: [
                      for (final c in items)
                        RuledRow(
                          title: c.displayName,
                          subtitle: [
                            if (c.profile != null) roleLabel(c.profile!.role),
                            if (c.specialty != null && c.specialty!.isNotEmpty) c.specialty!,
                            'Reg. ${c.registrationNumber}',
                          ].join('  ·  '),
                          trailing: c.verified
                              ? const StatusChip(label: 'Verified', tone: StatusTone.success)
                              : const StatusChip(label: 'Pending', tone: StatusTone.warning),
                          onTap: () => _openDetail(c),
                        ),
                    ],
                  ),
                  if (_filter != VerificationFilter.verified)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(
                        'Open a submission to check the document, then approve it.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: p.inkMuted),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ],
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
    final ok = await confirmAction(
      context,
      title: 'Revoke verification?',
      body: '${c.displayName} will leave the provider directory and can no longer be booked.',
      action: 'Revoke',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await _run(
      () => ref.read(adminPeopleServiceProvider).revoke(c.profileId),
      'Verification revoked.',
    );
  }

  Future<void> _remove() async {
    final c = widget.credential;
    final ok = await confirmAction(
      context,
      title: 'Remove submission?',
      body: 'The credential record for ${c.displayName} will be deleted for good. '
          'This cannot be undone.',
      action: 'Remove',
      destructive: true,
    );
    if (!ok || !mounted) return;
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
    final p = Palette.of(context);
    final docUri = c.documentUri;
    final noDoc = c.documentUrl == null || c.documentUrl!.trim().isEmpty;

    return SheetFrame(
      title: c.displayName,
      trailing: c.verified
          ? const StatusChip(label: 'Verified', tone: StatusTone.success)
          : const StatusChip(label: 'Pending', tone: StatusTone.warning),
      children: [
        // The document comes first: it is what the reviewer must look at before approving.
        const Overline('Registration document'),
        const SizedBox(height: 8),
        if (docUri != null)
          AppCard(
            onTap: () => _openDocument(docUri),
            semanticLabel: 'Open registration document',
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Expanded(
                    child: Text('Open registration document', style: theme.textTheme.titleSmall),
                ),
                Icon(Icons.open_in_new, size: 18, color: p.pine),
              ],
            ),
          )
        else
          Text(
            noDoc ? 'No document attached.' : 'Stored at ${c.documentUrl}',
            style: theme.textTheme.bodyMedium?.copyWith(color: p.inkMuted),
          ),
        const SizedBox(height: 16),
        RuledList(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Column(
                children: [
                  DetailRow('Role', c.profile == null ? null : roleLabel(c.profile!.role)),
                  DetailRow('Phone', c.profile?.phone),
                  DetailRow('Email', c.profile?.email),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Column(
                children: [
                  DetailRow('Registration no.', c.registrationNumber),
                  DetailRow('Council', c.registrationCouncil),
                  DetailRow('Specialty', c.specialty),
                  DetailRow(
                    'Experience',
                    c.yearsExperience == null ? null : '${c.yearsExperience} years',
                  ),
                  if (c.verified && c.verifiedAt != null)
                    DetailRow('Verified on', _dateFormat.format(c.verifiedAt!.toLocal())),
                ],
              ),
            ),
          ],
        ),
        if (c.profile != null && !c.profile!.hasName)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              'This profile has no name, so patients would see this provider with no name. '
              'Ask them to complete their profile first.',
              style: theme.textTheme.bodyMedium?.copyWith(color: p.brick),
            ),
          ),
        const SizedBox(height: 20),
        if (!c.verified)
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _busy ? null : _approve,
              child: const Text('Approve provider'),
            ),
          )
        else
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: _busy ? null : _revoke,
              style: OutlinedButton.styleFrom(
                foregroundColor: p.brick,
                side: BorderSide(color: p.brick.withValues(alpha: 0.6)),
              ),
              child: const Text('Revoke verification'),
            ),
          ),
        const SizedBox(height: 4),
        Center(
          child: TextButton(
            onPressed: _busy ? null : _remove,
            style: TextButton.styleFrom(foregroundColor: p.brick),
            child: const Text('Remove submission'),
          ),
        ),
      ],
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
            'Doctors, nutritionists and lab staff. If someone is missing, change their role '
            'under Users first.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          SearchField(
            controller: _searchController,
            autofocus: true,
            onChanged: (v) {
              _debounce?.cancel();
              _debounce = Timer(const Duration(milliseconds: 300), () => _search(v));
            },
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _searching
                ? const LoadingState()
                : _searchError != null
                    ? ErrorState(
                        message: friendlyError(_searchError!),
                        onRetry: () => _search(_searchController.text),
                      )
                    : _results.isEmpty
                        ? const EmptyState(
                            icon: Icons.person_search_outlined,
                            title: 'No matching profiles',
                            subtitle: 'Try a different name, phone or email.',
                          )
                        : SingleChildScrollView(
                            child: RuledList(
                              children: [
                                for (final person in _results)
                                  RuledRow(
                                    title: person.displayName,
                                    subtitle: [
                                      roleLabel(person.role),
                                      if (person.contactLine.isNotEmpty) person.contactLine,
                                    ].join('  ·  '),
                                    onTap: () => setState(() => _picked = person),
                                  ),
                              ],
                            ),
                          ),
          ),
        ],
      ),
    );
  }

  Widget _buildForm(ThemeData theme, PersonSummary picked) {
    final p = Palette.of(context);
    return SingleChildScrollView(
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Add provider', style: theme.textTheme.titleLarge),
            const SizedBox(height: 12),
            RuledList(
              children: [
                RuledRow(
                  title: picked.displayName,
                  subtitle: roleLabel(picked.role),
                  trailing: TextButton(
                    onPressed: () => setState(() => _picked = null),
                    child: const Text('Change'),
                  ),
                ),
              ],
            ),
            if (!picked.hasName)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  'This profile has no name. Once verified, patients would see the provider with '
                  'no name. Ask them to complete their profile first.',
                  style: theme.textTheme.bodyMedium?.copyWith(color: p.brick),
                ),
              ),
            const SizedBox(height: 16),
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
                labelText: 'Document link or storage path (optional)',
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
