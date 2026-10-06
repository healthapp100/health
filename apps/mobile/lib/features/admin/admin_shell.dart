import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/providers/service_providers.dart';
import '../../core/widgets/responsive.dart';
import '../profile/profile_providers.dart';
import 'admin_sections.dart';

/// Root of the admin/staff-facing side of the app — reached automatically after login when
/// `profiles.role` is 'admin'/'super_admin' (see app_router.dart's redirect). Deliberately the
/// *same* Flutter app/binary as the patient experience rather than a separate project: it reuses
/// the existing auth, Supabase client, and theme wiring, and the real security boundary is
/// Supabase RLS (is_admin()), not which app happens to render the button — a second app would add
/// deployment overhead without adding any access control that isn't already enforced server-side.
///
/// Sections beyond the dashboard land here as later phases (Learn CMS, Blogs, Seminars, Services)
/// are built — this phase establishes the shell, the redirect, and sign-out.
class AdminShell extends ConsumerWidget {
  final Widget child;
  const AdminShell({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final role = ref.watch(ownProfileProvider).valueOrNull?.role;
    if (role == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    final sections = adminSectionsFor(role);
    final title = isProviderConsole(role) ? 'Provider console' : 'Admin';
    final location = GoRouterState.of(context).matchedLocation;
    final selectedIndex = sections.indexWhere((s) => s.path == location).clamp(0, sections.length - 1);

    if (isCompact(context)) {
      return Scaffold(
        appBar: AppBar(
          title: Text(title),
          actions: [
            IconButton(
              icon: const Icon(Icons.logout),
              tooltip: 'Sign out',
              onPressed: () => _signOut(context, ref),
            ),
          ],
        ),
        drawer: Drawer(
          child: ListView(
            children: [
              DrawerHeader(child: Text(title)),
              for (final section in sections)
                ListTile(
                  leading: Icon(section.path == location ? section.selectedIcon : section.icon),
                  title: Text(section.label),
                  selected: section.path == location,
                  onTap: () {
                    Navigator.of(context).pop();
                    context.go(section.path);
                  },
                ),
            ],
          ),
        ),
        body: child,
      );
    }

    return Scaffold(
      body: Row(
        children: [
          // Scrollable rail: with up to nine sections it would overflow a short browser window.
          LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: constraints.maxHeight),
                child: IntrinsicHeight(
                  child: NavigationRail(
                    selectedIndex: selectedIndex,
                    labelType: NavigationRailLabelType.all,
                    onDestinationSelected: (i) => context.go(sections[i].path),
                    destinations: [
                      for (final section in sections)
                        NavigationRailDestination(
                          icon: Icon(section.icon),
                          selectedIcon: Icon(section.selectedIcon),
                          label: Text(section.label),
                        ),
                    ],
                    trailing: Expanded(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: IconButton(
                            icon: const Icon(Icons.logout),
                            tooltip: 'Sign out',
                            onPressed: () => _signOut(context, ref),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          const VerticalDivider(width: 1),
          Expanded(child: child),
        ],
      ),
    );
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    await ref.read(authServiceProvider).signOut();
    if (context.mounted) context.go('/auth/phone');
  }
}
