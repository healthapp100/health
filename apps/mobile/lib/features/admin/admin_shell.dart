import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/brand.dart';
import '../../core/providers/service_providers.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import '../../core/widgets/responsive.dart';
import '../../core/widgets/state_widgets.dart';
import '../profile/profile_providers.dart';
import 'admin_sections.dart';
import 'people/users_tab.dart' show roleLabel;

/// Root of the staff side of the app, reached after sign-in when `profiles.role` is a staff
/// role (see app_router.dart's redirect). It is the same binary as the patient app: it reuses
/// auth, the Supabase client and the theme, and the real security boundary is Supabase RLS, not
/// which screen happens to render a button.
///
/// Wide windows get a fixed sidebar that echoes the patient one; phones get a themed app bar and
/// a drawer with the same items. Both read [adminSectionsFor], so they cannot drift apart.
class AdminShell extends ConsumerWidget {
  final Widget child;
  const AdminShell({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(ownProfileProvider).valueOrNull;
    final role = profile?.role;
    if (role == null) {
      return const Scaffold(body: LoadingState(message: 'Opening the console'));
    }
    final sections = adminSectionsFor(role);
    final location = GoRouterState.of(context).matchedLocation;
    // Exact match first; a nested page (an editor under Blogs) keeps its section highlighted.
    var selectedIndex = sections.indexWhere((s) => s.path == location);
    if (selectedIndex < 0) {
      selectedIndex =
          sections.indexWhere((s) => s.path != '/admin' && location.startsWith('${s.path}/'));
    }
    final who = (profile?.fullName?.trim().isNotEmpty ?? false)
        ? profile!.fullName!.trim()
        : (profile?.email ?? 'Signed in');

    Future<void> signOut() async {
      await ref.read(authServiceProvider).signOut();
      if (context.mounted) context.go('/auth/phone');
    }

    if (isCompact(context)) {
      final current = selectedIndex < 0 ? sections.first : sections[selectedIndex];
      return Scaffold(
        appBar: AppBar(
          title: Text(current.label),
          shape: Border(bottom: BorderSide(color: Palette.of(context).hairline)),
        ),
        drawer: Drawer(
          child: _NavPanel(
            sections: sections,
            selectedIndex: selectedIndex,
            who: who,
            roleText: roleLabel(role),
            onSignOut: signOut,
            onSelect: (i) {
              Navigator.of(context).pop();
              context.go(sections[i].path);
            },
          ),
        ),
        body: child,
      );
    }

    return Scaffold(
      body: Row(
        children: [
          SizedBox(
            width: 244,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Palette.of(context).paper,
                border: Border(right: BorderSide(color: Palette.of(context).hairline)),
              ),
              child: _NavPanel(
                sections: sections,
                selectedIndex: selectedIndex,
                who: who,
                roleText: roleLabel(role),
                onSignOut: signOut,
                onSelect: (i) => context.go(sections[i].path),
              ),
            ),
          ),
          Expanded(child: child),
        ],
      ),
    );
  }
}

class _NavPanel extends StatelessWidget {
  final List<AdminSection> sections;
  final int selectedIndex;
  final String who;
  final String roleText;
  final VoidCallback onSignOut;
  final ValueChanged<int> onSelect;
  const _NavPanel({
    required this.sections,
    required this.selectedIndex,
    required this.who,
    required this.roleText,
    required this.onSignOut,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final theme = Theme.of(context);
    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 28, 24, 8),
            child: Wordmark(),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 24),
            child: PulseLine(height: 14),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(24, 20, 24, 8),
            child: Overline('Staff'),
          ),
          // Up to nine sections: scrolls on a short window so sign-out is never pushed away.
          Expanded(
            child: ListView(
              padding: EdgeInsets.zero,
              children: [
                for (var i = 0; i < sections.length; i++)
                  _NavItem(
                    section: sections[i],
                    selected: i == selectedIndex,
                    onTap: () => onSelect(i),
                  ),
              ],
            ),
          ),
          Divider(height: 1, color: p.hairline),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 14, 12, 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        who,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                      Text(roleText, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.logout, size: 20),
                  tooltip: 'Sign out',
                  color: p.inkMuted,
                  onPressed: onSignOut,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatefulWidget {
  final AdminSection section;
  final bool selected;
  final VoidCallback onTap;
  const _NavItem({required this.section, required this.selected, required this.onTap});

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
  bool _hovered = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final theme = Theme.of(context);
    final selected = widget.selected;
    final section = widget.section;
    return Semantics(
      button: true,
      selected: selected,
      label: section.label,
      excludeSemantics: true,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (v) => setState(() => _hovered = v),
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: Motion.fast,
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 1),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              color: selected
                  ? p.pineSoft
                  : _hovered
                      ? p.pine.withValues(alpha: 0.06)
                      : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _focused ? p.turmeric : Colors.transparent, width: 2),
            ),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: Motion.base,
                  curve: Motion.curve,
                  width: 3,
                  height: selected ? 18 : 0,
                  margin: const EdgeInsets.only(right: 10),
                  decoration:
                      BoxDecoration(color: p.turmeric, borderRadius: BorderRadius.circular(2)),
                ),
                Icon(
                  selected ? section.selectedIcon : section.icon,
                  size: 20,
                  color: selected ? p.pine : p.inkMuted,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    section.label,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: selected ? p.ink : p.inkMuted,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
