import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/service_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/state_widgets.dart';
import '../../models/consent_record.dart';
import '../profile/profile_providers.dart';

/// Implements docs/consent-flow-draft.md Screens 2 and 3 exactly: essential consent blocks
/// proceeding, optional consent never does (DPDP's "unconditional" requirement — BLUEPRINT.md
/// §3.1). Keep this screen's copy in sync with that doc if either changes.
class ConsentScreen extends ConsumerStatefulWidget {
  const ConsentScreen({super.key});

  @override
  ConsumerState<ConsentScreen> createState() => _ConsentScreenState();
}

class _ConsentScreenState extends ConsumerState<ConsentScreen> {
  bool _acceptedTerms = false;
  bool _acceptedRoleDisclaimer = false;
  bool _shareWithProviders = false;
  bool _reminderComms = false;
  bool _marketingComms = false;
  bool _isSubmitting = false;

  bool get _canProceed => _acceptedTerms && _acceptedRoleDisclaimer;

  Future<void> _finish() async {
    setState(() => _isSubmitting = true);
    final consentService = ref.read(consentServiceProvider);
    try {
      await consentService.grant(ConsentType.termsOfService);
      await consentService.grant(ConsentType.platformRoleDisclaimer);
      if (_shareWithProviders) {
        await consentService.grant(ConsentType.healthDataSharingWithProvider);
      }
      if (_reminderComms) await consentService.grant(ConsentType.reminderComms);
      if (_marketingComms) await consentService.grant(ConsentType.marketingComms);

      // The router's consent gate reads this provider; awaiting the refresh releases the gate
      // (the router rebuilds and lands on /home itself, so this screen may already be gone).
      ref.invalidate(essentialConsentProvider);
      await ref.read(essentialConsentProvider.future);
      if (!mounted) return;
      context.go('/home');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save your choices. ${humanizeError(e)}')),
      );
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    return Scaffold(
      body: SafeArea(
        child: ResponsiveContent(
          maxWidth: 640,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
            children: [
              const PageHeader(
                overline: 'Before you start',
                title: 'Your data and this app',
                subtitle: 'Two things need your agreement. The rest is your choice and you can change it later in Profile.',
                padding: EdgeInsets.fromLTRB(0, 28, 0, 8),
              ),
              const SizedBox(height: 16),
              const SectionHeader(title: 'Required'),
              _ConsentRow(
                value: _acceptedTerms,
                onChanged: (v) => setState(() => _acceptedTerms = v),
                title: 'I have read and agree to the Terms of Service and Privacy Notice.',
              ),
              _ConsentRow(
                value: _acceptedRoleDisclaimer,
                onChanged: (v) => setState(() => _acceptedRoleDisclaimer = v),
                title: 'I understand this app connects me with independent, licensed healthcare '
                    'professionals. It does not diagnose or treat any condition itself.',
              ),
              const SizedBox(height: 28),
              const SectionHeader(title: 'Optional'),
              _ConsentRow(
                value: _shareWithProviders,
                onChanged: (v) => setState(() => _shareWithProviders = v),
                title: 'Share my health data with a doctor or coach, only when I book a consultation '
                    'with them.',
                note: 'Without this, you cannot book calls.',
              ),
              _ConsentRow(
                value: _reminderComms,
                onChanged: (v) => setState(() => _reminderComms = v),
                title: 'Send me appointment reminders and health tips by SMS or WhatsApp.',
              ),
              _ConsentRow(
                value: _marketingComms,
                onChanged: (v) => setState(() => _marketingComms = v),
                title: 'Send me occasional product updates and offers by email.',
              ),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _canProceed && !_isSubmitting ? _finish : null,
                  child: _isSubmitting
                      ? SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: p.onPine),
                        )
                      : const Text('Finish setup'),
                ),
              ),
              if (!_canProceed) ...[
                const SizedBox(height: 10),
                Text(
                  'Agree to both required items to continue.',
                  style: theme.textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// One statement with a checkbox. The whole row is the tap target, with a hairline beneath.
class _ConsentRow extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  final String title;
  final String? note;
  const _ConsentRow({required this.value, required this.onChanged, required this.title, this.note});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    return MergeSemantics(
      child: InkWell(
        onTap: () => onChanged(!value),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.hairline))),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(value: value, onChanged: (v) => onChanged(v ?? false)),
              const SizedBox(width: 4),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.textTheme.bodyLarge),
                      if (note != null) ...[
                        const SizedBox(height: 4),
                        Text(note!, style: theme.textTheme.bodySmall),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
