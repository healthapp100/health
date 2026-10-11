import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../brand.dart';
import '../theme/app_theme.dart';
import '../widgets/design_system.dart';
import '../widgets/offline_banner.dart';
import '../widgets/responsive.dart';

/// The five-destination shell: Home, Care, Learn, Track, Profile.
///
/// On phones it is a flat bottom bar whose active item carries a short turmeric tick above the
/// icon; on tablets and desktop it becomes a fixed sidebar with the wordmark, full labels and
/// hover states. Both read the same destination list, so they can never drift apart.
class ScaffoldWithNav extends ConsumerWidget {
  final StatefulNavigationShell shell;
  const ScaffoldWithNav({super.key, required this.shell});

  static const _destinations = [
    (Icons.home_outlined, Icons.home_rounded, 'Home'),
    (Icons.medical_services_outlined, Icons.medical_services_rounded, 'Care'),
    (Icons.menu_book_outlined, Icons.menu_book_rounded, 'Learn'),
    (Icons.monitor_heart_outlined, Icons.monitor_heart_rounded, 'Track'),
    (Icons.person_outline_rounded, Icons.person_rounded, 'Profile'),
  ];

  void _onSelect(int index) => shell.goBranch(index, initialLocation: index == shell.currentIndex);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final content = Column(
      children: [
        const OfflineBanner(),
        Expanded(child: shell),
      ],
    );

    if (isCompact(context)) {
      return Scaffold(
        body: content,
        bottomNavigationBar: _BottomBar(selected: shell.currentIndex, onSelect: _onSelect),
      );
    }

    return Scaffold(
      body: Row(
        children: [
          _Sidebar(selected: shell.currentIndex, onSelect: _onSelect),
          Expanded(child: content),
        ],
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  final int selected;
  final ValueChanged<int> onSelect;
  const _BottomBar({required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.paper,
        border: Border(top: BorderSide(color: p.hairline)),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 64,
          child: Row(
            children: [
              for (var i = 0; i < ScaffoldWithNav._destinations.length; i++)
                Expanded(
                  child: _BottomItem(
                    icon: ScaffoldWithNav._destinations[i].$1,
                    selectedIcon: ScaffoldWithNav._destinations[i].$2,
                    label: ScaffoldWithNav._destinations[i].$3,
                    selected: i == selected,
                    onTap: () => onSelect(i),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomItem extends StatelessWidget {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _BottomItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final theme = Theme.of(context);
    final color = selected ? p.ink : p.inkMuted;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        splashFactory: NoSplash.splashFactory,
        hoverColor: p.pine.withValues(alpha: 0.05),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.start,
          children: [
            AnimatedContainer(
              duration: Motion.base,
              curve: Motion.curve,
              height: 3,
              width: selected ? 28 : 0,
              decoration: BoxDecoration(
                color: p.turmeric,
                borderRadius: const BorderRadius.vertical(bottom: Radius.circular(3)),
              ),
            ),
            const Spacer(),
            AnimatedSwitcher(
              duration: Motion.fast,
              child: Icon(selected ? selectedIcon : icon, key: ValueKey(selected), size: 24, color: color),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                color: color,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              ),
            ),
            const Spacer(),
          ],
        ),
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  final int selected;
  final ValueChanged<int> onSelect;
  const _Sidebar({required this.selected, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      width: 232,
      decoration: BoxDecoration(
        color: p.paper,
        border: Border(right: BorderSide(color: p.hairline)),
      ),
      child: SafeArea(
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
            const SizedBox(height: 20),
            for (var i = 0; i < ScaffoldWithNav._destinations.length; i++)
              _SidebarItem(
                icon: ScaffoldWithNav._destinations[i].$1,
                selectedIcon: ScaffoldWithNav._destinations[i].$2,
                label: ScaffoldWithNav._destinations[i].$3,
                selected: i == selected,
                onTap: () => onSelect(i),
              ),
          ],
        ),
      ),
    );
  }
}

class _SidebarItem extends StatefulWidget {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _SidebarItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_SidebarItem> createState() => _SidebarItemState();
}

class _SidebarItemState extends State<_SidebarItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final theme = Theme.of(context);
    final selected = widget.selected;
    return Semantics(
      button: true,
      selected: selected,
      label: widget.label,
      excludeSemantics: true,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: Motion.fast,
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            decoration: BoxDecoration(
              color: selected
                  ? p.pineSoft
                  : _hovered
                      ? p.pine.withValues(alpha: 0.06)
                      : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                AnimatedContainer(
                  duration: Motion.base,
                  curve: Motion.curve,
                  width: 3,
                  height: selected ? 18 : 0,
                  margin: const EdgeInsets.only(right: 10),
                  decoration: BoxDecoration(color: p.turmeric, borderRadius: BorderRadius.circular(2)),
                ),
                Icon(
                  selected ? widget.selectedIcon : widget.icon,
                  size: 22,
                  color: selected ? p.pine : p.inkMuted,
                ),
                const SizedBox(width: 12),
                Text(
                  widget.label,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: selected ? p.ink : p.inkMuted,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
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
