import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/state_widgets.dart';
import '../../services/emergency_service.dart';

/// Blood group, allergies, conditions and medicines, shown read-only in the Emergency sheet.
class MedicalIdScreen extends ConsumerWidget {
  const MedicalIdScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = ref.watch(medicalIdProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Medical ID')),
      body: SafeArea(
        child: ResponsiveContent(
          maxWidth: 640,
          child: id.when(
            loading: () => const LoadingState(),
            error: (e, _) => ErrorState(
              message: humanizeError(e),
              onRetry: () => ref.invalidate(medicalIdProvider),
            ),
            data: (value) => _MedicalIdForm(initial: value ?? const MedicalId()),
          ),
        ),
      ),
    );
  }
}

class _MedicalIdForm extends ConsumerStatefulWidget {
  final MedicalId initial;
  const _MedicalIdForm({required this.initial});

  @override
  ConsumerState<_MedicalIdForm> createState() => _MedicalIdFormState();
}

class _MedicalIdFormState extends ConsumerState<_MedicalIdForm> {
  late String? _group = widget.initial.bloodGroup;
  late final _allergies = TextEditingController(text: widget.initial.allergies);
  late final _conditions = TextEditingController(text: widget.initial.conditions);
  late final _medicines = TextEditingController(text: widget.initial.currentMedicines);
  late final _notes = TextEditingController(text: widget.initial.notes);
  bool _saving = false;

  @override
  void dispose() {
    _allergies.dispose();
    _conditions.dispose();
    _medicines.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    try {
      final parsed = MedicalId.fromJson({
        'blood_group': _group,
        'allergies': _allergies.text,
        'conditions': _conditions.text,
        'current_medicines': _medicines.text,
        'notes': _notes.text,
      });
      await ref.read(emergencyServiceProvider).saveMedicalId(parsed);
      ref.invalidate(medicalIdProvider);
      messenger.showSnackBar(const SnackBar(content: Text('Medical ID saved.')));
      navigator.pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      messenger.showSnackBar(
        SnackBar(
          content: Text(e is EmergencyException
              ? e.message
              : 'Could not save your Medical ID. ${humanizeError(e)}',
          ),
        ),
      );
    }
  }

  Widget _field(TextEditingController c, String label) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: c,
          maxLength: medicalIdTextLimit,
          maxLines: 3,
          minLines: 2,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: label, alignLabelWithHint: true),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        Text(
          'This appears in the Emergency screen so someone helping you can read it. '
          'Keep it short and accurate. Only you and your care team can see it in the app.',
          style: theme.textTheme.bodyMedium?.copyWith(color: p.inkMuted),
        ),
        const SizedBox(height: 20),
        DropdownButtonFormField<String?>(
          initialValue: _group,
          decoration: const InputDecoration(labelText: 'Blood group'),
          items: [
            const DropdownMenuItem<String?>(value: null, child: Text('Not set')),
            for (final g in bloodGroups) DropdownMenuItem<String?>(value: g, child: Text(g)),
          ],
          onChanged: (v) => setState(() => _group = v),
        ),
        const SizedBox(height: 12),
        _field(_allergies, 'Allergies'),
        _field(_conditions, 'Medical conditions'),
        _field(_medicines, 'Current medicines'),
        _field(_notes, 'Notes for a helper'),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Saving' : 'Save Medical ID'),
        ),
      ],
    );
  }
}
