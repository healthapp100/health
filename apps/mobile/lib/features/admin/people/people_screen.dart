import 'package:flutter/material.dart';

import '../../../core/widgets/responsive.dart';
import 'providers_tab.dart';
import 'users_tab.dart';

/// Admin "People" section: user directory with role management, and provider credential
/// verification.
class AdminPeopleScreen extends StatelessWidget {
  const AdminPeopleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('People'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Users'),
              Tab(text: 'Provider verification'),
            ],
          ),
        ),
        body: const ResponsiveContent(
          child: TabBarView(children: [UsersTab(), ProvidersTab()]),
        ),
      ),
    );
  }
}
