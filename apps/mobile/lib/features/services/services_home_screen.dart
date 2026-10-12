import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/widgets/design_system.dart';
import '../../core/widgets/responsive.dart';
import 'services_widgets.dart';

/// Entry point for the Services module (Health Data is the existing Track tab, so it has no
/// separate screen here). Reached from Home rather than a sixth bottom-nav item.
class ServicesHomeScreen extends StatelessWidget {
  const ServicesHomeScreen({super.key});

  static const _sections = [
    ('Daily monitoring', 'Messages and advice from your care team.', '/services/monitoring'),
    ('Daily videos', 'Short videos, available for a limited time.', '/services/videos'),
    ('Lab test support', 'Clinics and diagnostic centres near you.', '/services/labs-directory'),
    ('Health kits', 'Devices and equipment for monitoring at home.', '/services/health-kits'),
    ('Medicines', 'Plain information about common medicines.', '/services/medicines'),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Services')),
      body: ResponsiveContent(
        child: ListView(
          children: [
            const PageHeader(
              overline: 'Services',
              title: 'Help beyond the visit',
              subtitle: 'Information and support from your care team.',
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              child: Column(
                children: [
                  for (var i = 0; i < _sections.length; i++) ...[
                    if (i > 0) const HairlineDivider(),
                    AnimatedListEntry(
                      index: i,
                      child: DirectoryRow(
                        title: _sections[i].$1,
                        description: _sections[i].$2,
                        onTap: () => context.push(_sections[i].$3),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
