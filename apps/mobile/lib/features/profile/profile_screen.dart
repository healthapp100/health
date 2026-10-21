import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/providers/service_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/state_widgets.dart';
import '../../models/enums.dart';
import '../../models/profile.dart';
import '../emergency/emergency_contacts_screen.dart';
import '../emergency/medical_id_screen.dart';
import 'consent_settings_screen.dart';
import 'dependents_screen.dart';
import 'edit_profile_screen.dart';
import 'privacy_policy_screen.dart';
import 'profile_providers.dart';

/// Language codes shown in the picker → display label. Persisted to `profiles.locale` now so
/// the preference is captured; actual UI translation (flutter_localizations + .arb string
/// tables for every screen) is a separate, much larger effort not yet built — this stores the
/// preference correctly rather than pretending the app already speaks these languages.
const _supportedLocales = {
  'en-IN': 'English',
  'hi-IN': 'हिन्दी (Hindi)',
  'ta-IN': 'தமிழ் (Tamil)',
  'te-IN': 'తెలుగు (Telugu)',
  'kn-IN': 'ಕನ್ನಡ (Kannada)',
  'bn-IN': 'বাংলা (Bengali)',
  'mr-IN': 'मराठी (Marathi)',
};

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(ownProfileProvider);
    final dependentsAsync = ref.watch(dependentsProvider);

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: profileAsync.when(
          data: (profile) => ResponsiveContent(
            maxWidth: 640,
            child: ListView(
              padding: const EdgeInsets.only(bottom: 40),
              children: [
                const PageHeader(title: 'Profile'),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _IdentityBlock(
                        profile: profile,
                        onEdit: () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => EditProfileScreen(profile: profile)),
                        ),
                      ),
                      const SizedBox(height: 28),
                      const SectionHeader(title: 'Account'),
                      RuledList(
                        children: [
                          RuledRow(
                            title: 'Family and dependents',
                            subtitle: dependentsAsync.when(
                              data: (deps) => deps.isEmpty ? 'None linked' : '${deps.length} linked',
                              loading: () => 'Loading',
                              error: (e, _) => 'Could not load',
                            ),
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const DependentsScreen()),
                            ),
                          ),
                          RuledRow(
                            title: 'Emergency contacts',
                            subtitle: 'Up to three people to call',
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const EmergencyContactsScreen()),
                            ),
                          ),
                          RuledRow(
                            title: 'Medical ID',
                            subtitle: 'Blood group, allergies and medicines',
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const MedicalIdScreen()),
                            ),
                          ),
                          RuledRow(
                            title: 'Language',
                            subtitle: _supportedLocales[profile.locale] ?? profile.locale,
                            onTap: () => _showLanguagePicker(context, ref, profile),
                          ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      const SectionHeader(title: 'Privacy and data'),
                      RuledList(
                        children: [
                          RuledRow(
                            title: 'Privacy and consent',
                            subtitle: 'Choose what you share and how we contact you',
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const ConsentSettingsScreen()),
                            ),
                          ),
                          RuledRow(
                            title: 'Privacy policy',
                            onTap: () => Navigator.of(context).push(
                              MaterialPageRoute(builder: (_) => const PrivacyPolicyScreen()),
                            ),
                          ),
                          RuledRow(
                            title: 'Download my data',
                            subtitle: 'A copy of everything we hold about you',
                            onTap: () => _downloadMyData(context, ref),
                          ),
                          if (profile.role == AppRole.patient)
                            RuledRow(
                              title: 'Delete my account',
                              subtitle: 'Permanently erase your account and health data',
                              destructive: true,
                              onTap: () => _deleteAccount(context, ref),
                            ),
                        ],
                      ),
                      const SizedBox(height: 24),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: () async {
                            await ref.read(authServiceProvider).signOut();
                            if (context.mounted) context.go('/auth/phone');
                          },
                          child: const Text('Sign out'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          loading: () => const Padding(
            padding: EdgeInsets.all(20),
            child: SkeletonList(count: 3),
          ),
          error: (e, _) => ErrorState(message: humanizeError(e)),
        ),
      ),
    );
  }

  void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _downloadMyData(BuildContext context, WidgetRef ref) async {
    _toast(context, 'Preparing your data.');
    try {
      final data = await ref.read(profileServiceProvider).exportMyData();
      final bytes = utf8.encode(const JsonEncoder.withIndent('  ').convert(data));
      await SharePlus.instance.share(
        ShareParams(
          subject: 'My Healthcare Platform data',
          files: [XFile.fromData(bytes, mimeType: 'application/json', name: 'my-health-data.json')],
          fileNameOverrides: const ['my-health-data.json'],
        ),
      );
    } catch (e) {
      if (context.mounted) _toast(context, 'Could not export your data. ${humanizeError(e)}');
    }
  }

  Future<void> _deleteAccount(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => const _DeleteAccountDialog(),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref.read(profileServiceProvider).deleteMyAccount();
    } catch (e) {
      if (context.mounted) _toast(context, 'Could not delete your account. ${humanizeError(e)}');
      return;
    }
    try {
      await ref.read(authServiceProvider).signOut();
    } catch (_) {
      // The account (and its session) is already gone server-side; local state is cleared next.
    }
    if (context.mounted) {
      _toast(context, 'Your account and data have been deleted.');
      context.go('/auth/phone');
    }
  }

  Future<void> _showLanguagePicker(BuildContext context, WidgetRef ref, Profile profile) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Preferred language', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 4),
              Text(
                'Your choice is saved. The app itself is still in English.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              RuledList(
                children: [
                  for (final entry in _supportedLocales.entries)
                    RuledRow(
                      title: entry.value,
                      trailing: entry.key == profile.locale
                          ? Icon(Icons.check, size: 20, color: Palette.of(context).pine)
                          : const SizedBox(width: 20),
                      onTap: () => Navigator.of(context).pop(entry.key),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (picked == null || picked == profile.locale || !context.mounted) return;
    try {
      await ref.read(profileServiceProvider).updateOwnProfile(
            Profile(
              id: profile.id,
              role: profile.role,
              fullName: profile.fullName,
              phone: profile.phone,
              email: profile.email,
              locale: picked,
              avatarUrl: profile.avatarUrl,
              createdAt: profile.createdAt,
              updatedAt: profile.updatedAt,
            ),
          );
      ref.invalidate(ownProfileProvider);
    } catch (e) {
      if (!context.mounted) return;
      _toast(context, 'Could not save your language. ${humanizeError(e)}');
    }
  }
}

class _IdentityBlock extends StatelessWidget {
  final Profile profile;
  final VoidCallback onEdit;
  const _IdentityBlock({required this.profile, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    final name = profile.fullName;
    final hasName = name != null && name.isNotEmpty;
    final contact = profile.phone ?? profile.email ?? '';
    return Row(
      children: [
        CircleAvatar(
          radius: 28,
          backgroundColor: p.sunken,
          foregroundColor: p.ink,
          backgroundImage: profile.avatarUrl != null ? NetworkImage(profile.avatarUrl!) : null,
          child: profile.avatarUrl == null
              ? Text(hasName ? name[0].toUpperCase() : '?', style: theme.textTheme.titleLarge)
              : null,
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(hasName ? name : 'Add your name', style: theme.textTheme.titleLarge),
              if (contact.isNotEmpty) Text(contact, style: theme.textTheme.bodySmall),
            ],
          ),
        ),
        TextButton(onPressed: onEdit, child: const Text('Edit')),
      ],
    );
  }
}

/// Typing the word keeps an irreversible erasure from happening on a stray tap.
class _DeleteAccountDialog extends StatefulWidget {
  const _DeleteAccountDialog();

  @override
  State<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<_DeleteAccountDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final matches = _controller.text.trim().toUpperCase() == 'DELETE';
    return AlertDialog(
      title: const Text('Delete your account?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'This permanently erases your profile, vitals, reminders, appointments, lab results '
            'and consent history. It cannot be undone. Download your data first if you want a copy.',
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Type DELETE to confirm'),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: p.brick,
            foregroundColor: p.onPine,
            disabledBackgroundColor: p.hairline,
            disabledForegroundColor: p.inkMuted,
          ),
          onPressed: matches ? () => Navigator.of(context).pop(true) : null,
          child: const Text('Delete everything'),
        ),
      ],
    );
  }
}
