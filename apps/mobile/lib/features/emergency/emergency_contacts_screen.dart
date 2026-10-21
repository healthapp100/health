import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/state_widgets.dart';
import '../../services/emergency_service.dart';

/// Up to three people to call in an emergency. Visible only to the signed-in patient.
class EmergencyContactsScreen extends ConsumerWidget {
  const EmergencyContactsScreen({super.key});

  Future<void> _delete(BuildContext context, WidgetRef ref, EmergencyContact c) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Remove ${c.name}?'),
        content: const Text('This person will no longer appear in your emergency list.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Keep')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: Palette.of(ctx).brick),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(emergencyServiceProvider).deleteContact(c.id);
      ref.invalidate(emergencyContactsProvider);
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not remove the contact. ${humanizeError(e)}')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final contacts = ref.watch(emergencyContactsProvider);
    final theme = Theme.of(context);
    final p = Palette.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Emergency contacts')),
      body: SafeArea(
        child: ResponsiveContent(
          maxWidth: 640,
          child: contacts.when(
            loading: () => const Padding(padding: EdgeInsets.all(20), child: SkeletonList(count: 2)),
            error: (e, _) => ErrorState(
              message: humanizeError(e),
              onRetry: () => ref.invalidate(emergencyContactsProvider),
            ),
            data: (list) => ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
              children: [
                Text(
                  'Save up to three people. They appear in the Emergency screen on Home so you or '
                  'someone helping you can call them quickly. Only you can see this list.',
                  style: theme.textTheme.bodyMedium?.copyWith(color: p.inkMuted),
                ),
                const SizedBox(height: 20),
                if (list.isEmpty)
                  Text('No contacts saved yet.', style: theme.textTheme.titleSmall)
                else
                  RuledList(
                    children: [
                      for (final c in list)
                        RuledRow(
                          title: c.name,
                          subtitle: [
                            if (c.relationship != null) c.relationship!,
                            c.phone,
                          ].join(', '),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Edit ${c.name}',
                                icon: const Icon(Icons.edit_outlined, size: 20),
                                onPressed: () => showContactSheet(context, ref, existing: c),
                              ),
                              IconButton(
                                tooltip: 'Remove ${c.name}',
                                icon: Icon(Icons.delete_outline, size: 20, color: p.brick),
                                onPressed: () => _delete(context, ref, c),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                const SizedBox(height: 16),
                if (list.length < maxEmergencyContacts)
                  OutlinedButton(
                    onPressed: () => showContactSheet(context, ref),
                    child: const Text('Add a contact'),
                  )
                else
                  Text(
                    'You have saved three contacts. Remove one to add another.',
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> showContactSheet(BuildContext context, WidgetRef ref, {EmergencyContact? existing}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _ContactSheet(existing: existing),
  );
}

class _ContactSheet extends ConsumerStatefulWidget {
  final EmergencyContact? existing;
  const _ContactSheet({this.existing});

  @override
  ConsumerState<_ContactSheet> createState() => _ContactSheetState();
}

class _ContactSheetState extends ConsumerState<_ContactSheet> {
  late final _name = TextEditingController(text: widget.existing?.name);
  late final _phone = TextEditingController(text: widget.existing?.phone);
  late final _relationship = TextEditingController(text: widget.existing?.relationship);
  final _formKey = GlobalKey<FormState>();
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _relationship.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final service = ref.read(emergencyServiceProvider);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final existing = widget.existing;
      if (existing == null) {
        await service.addContact(
          name: _name.text,
          phone: _phone.text,
          relationship: _relationship.text,
        );
      } else {
        await service.updateContact(
          existing.id,
          name: _name.text,
          phone: _phone.text,
          relationship: _relationship.text,
        );
      }
      ref.invalidate(emergencyContactsProvider);
      navigator.pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      messenger.showSnackBar(
        SnackBar(
          content: Text(e is EmergencyException
              ? e.message
              : 'Could not save the contact. ${humanizeError(e)}',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.existing == null ? 'Add a contact' : 'Edit contact',
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _name,
                maxLength: 80,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'Name'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter a name.' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                maxLength: 20,
                decoration: const InputDecoration(labelText: 'Phone number'),
                validator: (v) => (v != null && isValidEmergencyPhone(v))
                    ? null
                    : 'Enter a phone number of 6 to 20 digits. You can use +, spaces and brackets.',
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _relationship,
                maxLength: 40,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Relationship (optional)'),
              ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'Saving' : 'Save contact'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
