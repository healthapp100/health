import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import '../../core/widgets/state_widgets.dart';
import '../../services/emergency_service.dart';
import 'emergency_contacts_screen.dart';
import 'medical_id_screen.dart';

/// Quiet outlined entry point for the Home header. Opens [showEmergencySheet].
class EmergencyButton extends ConsumerWidget {
  const EmergencyButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = Palette.of(context);
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        foregroundColor: p.brick,
        side: BorderSide(color: p.brick),
        minimumSize: const Size(48, 48),
      ),
      onPressed: () => showEmergencySheet(context),
      child: const Text('Emergency'),
    );
  }
}

Future<void> showEmergencySheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => const _EmergencySheet(),
  );
}

Future<void> _dial(BuildContext context, Uri? uri) async {
  final messenger = ScaffoldMessenger.of(context);
  var opened = false;
  if (uri != null) {
    try {
      opened = await launchUrl(uri);
    } catch (_) {
      opened = false;
    }
  }
  if (!opened) {
    messenger.showSnackBar(
      const SnackBar(content: Text('This device could not open the dialler.')),
    );
  }
}

class _EmergencySheet extends ConsumerWidget {
  const _EmergencySheet();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    final contacts = ref.watch(emergencyContactsProvider);
    final medicalId = ref.watch(medicalIdProvider);
    // The sheet closes before another screen opens, so keep the navigator from this context.
    final navigator = Navigator.of(context);

    void open(Widget screen) {
      navigator.pop();
      navigator.push(MaterialPageRoute<void>(builder: (_) => screen));
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Emergency', style: theme.textTheme.titleLarge),
          const SizedBox(height: 12),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: p.brick,
              foregroundColor: p.onPine,
              minimumSize: const Size(48, 64),
            ),
            onPressed: () => _dial(context, Uri(scheme: 'tel', path: '112')),
            child: const Text('Call 112'),
          ),
          const SizedBox(height: 8),
          Text(
            'This opens your phone\'s dialler. The app does not contact emergency services '
            'for you.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 24),
          const SectionHeader(title: 'Your contacts'),
          contacts.when(
            loading: () => const SkeletonList(count: 1),
            error: (e, _) => Text(humanizeError(e), style: theme.textTheme.bodyMedium),
            data: (list) {
              if (list.isEmpty) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'No emergency contacts saved. Add someone so they are one tap away.',
                      style: theme.textTheme.bodyMedium?.copyWith(color: p.inkMuted),
                    ),
                    TextButton(
                      onPressed: () => open(const EmergencyContactsScreen()),
                      child: const Text('Add emergency contacts'),
                    ),
                  ],
                );
              }
              return RuledList(
                children: [
                  for (final c in list)
                    Semantics(
                      button: true,
                      label: 'Call ${c.name}',
                      excludeSemantics: true,
                      child: RuledRow(
                        title: c.name,
                        subtitle: [if (c.relationship != null) c.relationship!, c.phone].join(', '),
                        trailing: Icon(Icons.call_outlined, size: 20, color: p.pine),
                        onTap: () => _dial(context, telUri(c.phone)),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 24),
          const SectionHeader(title: 'Medical ID'),
          medicalId.when(
            loading: () => const SkeletonList(count: 1),
            error: (e, _) => Text(humanizeError(e), style: theme.textTheme.bodyMedium),
            data: (id) {
              if (id == null || id.isEmpty) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'No medical ID saved. Add your blood group, allergies and medicines so a '
                      'helper can read them here.',
                      style: theme.textTheme.bodyMedium?.copyWith(color: p.inkMuted),
                    ),
                    TextButton(
                      onPressed: () => open(const MedicalIdScreen()),
                      child: const Text('Add your medical ID'),
                    ),
                  ],
                );
              }
              return _MedicalIdSummary(id: id);
            },
          ),
        ],
      ),
    );
  }
}

class _MedicalIdSummary extends StatelessWidget {
  final MedicalId id;
  const _MedicalIdSummary({required this.id});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    final rows = <(String, String)>[
      if (id.bloodGroup != null) ('Blood group', id.bloodGroup!),
      if (id.allergies != null) ('Allergies', id.allergies!),
      if (id.conditions != null) ('Conditions', id.conditions!),
      if (id.currentMedicines != null) ('Current medicines', id.currentMedicines!),
      if (id.notes != null) ('Notes', id.notes!),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final r in rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Semantics(
              container: true,
              label: '${r.$1}: ${r.$2}',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.$1, style: theme.textTheme.labelMedium?.copyWith(color: p.inkMuted)),
                  const SizedBox(height: 2),
                  Text(
                    r.$2,
                    style: r.$1 == 'Blood group' ? theme.textTheme.headlineMedium : theme.textTheme.bodyLarge,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
