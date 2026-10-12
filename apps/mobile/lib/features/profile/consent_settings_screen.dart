import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/service_providers.dart';
import '../../core/widgets/design_system.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/state_widgets.dart';
import '../../models/consent_record.dart';
import 'profile_providers.dart';

/// Withdrawal path from docs/consent-flow-draft.md §Withdrawal: essential consents prompt a
/// deactivation confirmation instead of silently doing nothing (DPDP requires withdrawal be as
/// easy as granting, but an accidental toggle shouldn't silently disable the account either).
class ConsentSettingsScreen extends ConsumerWidget {
  const ConsentSettingsScreen({super.key});

  static const _labels = {
    ConsentType.termsOfService: 'Terms of Service and Privacy Notice',
    ConsentType.platformRoleDisclaimer: 'Platform role disclaimer',
    ConsentType.healthDataSharingWithProvider: 'Share health data with providers I consult',
    ConsentType.reminderComms: 'Appointment and health reminders (SMS or WhatsApp)',
    ConsentType.marketingComms: 'Product updates and offers (email)',
  };

  Future<void> _handleToggle(
    BuildContext context,
    WidgetRef ref,
    String consentType,
    bool newValue,
  ) async {
    final isEssential = ConsentType.essential.contains(consentType);
    if (isEssential && !newValue) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Withdrawing will deactivate your account'),
          content: Text(
            'You cannot use the app without agreeing to "${_labels[consentType]}". '
            'If you withdraw, we will deactivate your account and sign you out.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('Withdraw and deactivate'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }

    final consentService = ref.read(consentServiceProvider);
    try {
      if (newValue) {
        await consentService.grant(consentType);
      } else {
        await consentService.revoke(consentType);
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update your preference. ${humanizeError(e)}')),
        );
      }
      return;
    }
    ref.invalidate(consentStateProvider);

    // Withdrawing an essential consent signs the user out; the router's consent gate then holds
    // them on the consent screen at their next sign-in until they agree again.
    if (isEssential && !newValue) {
      await ref.read(authServiceProvider).signOut();
    }
  }

  Widget _group(WidgetRef ref, BuildContext context, Map<String, bool> state, List<String> types) {
    return RuledList(
      children: [
        for (final type in types)
          RuledRow(
            title: _labels[type] ?? type,
            trailing: Switch(
              value: state[type] ?? false,
              onChanged: (v) => _handleToggle(context, ref, type, v),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final consentStateAsync = ref.watch(consentStateProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Privacy and consent')),
      body: consentStateAsync.when(
        data: (state) => ResponsiveContent(
          maxWidth: 640,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
            children: [
              const SectionHeader(
                title: 'Required',
                subtitle: 'The app cannot run without these. Withdrawing one deactivates your account.',
              ),
              _group(ref, context, state, [
                ConsentType.termsOfService,
                ConsentType.platformRoleDisclaimer,
              ]),
              const SizedBox(height: 24),
              const SectionHeader(
                title: 'Optional',
                subtitle: 'You can change these at any time.',
              ),
              _group(ref, context, state, [
                ConsentType.healthDataSharingWithProvider,
                ConsentType.reminderComms,
                ConsentType.marketingComms,
              ]),
              const SizedBox(height: 24),
              Text(
                'The full Privacy Notice explains what we collect, why, and how to ask for '
                'access, correction or erasure of your data.',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
        loading: () => const LoadingState(),
        error: (e, _) => ErrorState(message: humanizeError(e)),
      ),
    );
  }
}
