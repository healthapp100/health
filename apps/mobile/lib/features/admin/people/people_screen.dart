import 'package:flutter/material.dart';

import '../../../core/widgets/design_system.dart';
import '../../../core/widgets/responsive.dart';
import 'providers_tab.dart';
import 'users_tab.dart';

/// Staff "People" section: the user directory with role management, and provider credential
/// verification.
class AdminPeopleScreen extends StatelessWidget {
  const AdminPeopleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const DefaultTabController(
      length: 2,
      child: ResponsiveContent(
        maxWidth: 1000,
        child: Column(
          children: [
            PageHeader(
              overline: 'Staff',
              title: 'People',
              subtitle: 'Find anyone, change a role, and verify providers.',
              padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                padding: EdgeInsets.symmetric(horizontal: 12),
                tabs: [
                  Tab(text: 'Users'),
                  Tab(text: 'Provider verification'),
                ],
              ),
            ),
            Expanded(child: TabBarView(children: [UsersTab(), ProvidersTab()])),
          ],
        ),
      ),
    );
  }
}
