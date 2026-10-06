import 'package:flutter/material.dart';

import '../../../core/widgets/responsive.dart';
import 'appointments_tab.dart';
import 'check_ins_tab.dart';
import 'meal_plans_tab.dart';

/// Staff Care section: appointments, daily check-ins and meal plans. Row-level security scopes
/// what each role sees.
class CareOpsScreen extends StatelessWidget {
  const CareOpsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Care'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Appointments'),
              Tab(text: 'Check-ins'),
              Tab(text: 'Meal plans'),
            ],
          ),
        ),
        body: const ResponsiveContent(
          child: TabBarView(
            children: [
              AppointmentsTab(),
              CheckInsTab(),
              MealPlansTab(),
            ],
          ),
        ),
      ),
    );
  }
}
