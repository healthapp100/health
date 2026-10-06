import 'package:flutter/material.dart';

import '../../models/enums.dart';

/// One entry in the staff console's navigation. Which roles see (and may open) a section is
/// decided here, once, and read by both the shell (what to show) and the router (what to allow);
/// the real boundary is still Supabase RLS, this just keeps people out of screens that would only
/// ever show them empty or forbidden data.
class AdminSection {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final String path;
  final Set<AppRole> roles;
  const AdminSection(this.icon, this.selectedIcon, this.label, this.path, this.roles);
}

const _adminRoles = {AppRole.admin, AppRole.superAdmin};

const adminSections = [
  AdminSection(Icons.dashboard_outlined, Icons.dashboard, 'Dashboard', '/admin', _adminRoles),
  AdminSection(Icons.people_outline, Icons.people, 'People', '/admin/people', _adminRoles),
  AdminSection(
    Icons.support_agent_outlined,
    Icons.support_agent,
    'Care',
    '/admin/care',
    {AppRole.admin, AppRole.superAdmin, AppRole.doctor, AppRole.nutritionist},
  ),
  AdminSection(
    Icons.science_outlined,
    Icons.science,
    'Labs',
    '/admin/labs',
    {AppRole.admin, AppRole.superAdmin, AppRole.doctor, AppRole.labStaff},
  ),
  AdminSection(
    Icons.menu_book_outlined,
    Icons.menu_book,
    'Learn',
    '/admin/learn',
    {AppRole.admin, AppRole.superAdmin, AppRole.doctor, AppRole.nutritionist, AppRole.support},
  ),
  AdminSection(
    Icons.article_outlined,
    Icons.article,
    'Blogs',
    '/admin/blogs',
    {AppRole.admin, AppRole.superAdmin, AppRole.doctor, AppRole.nutritionist, AppRole.support},
  ),
  AdminSection(
    Icons.event_outlined,
    Icons.event,
    'Seminars',
    '/admin/seminars',
    {AppRole.admin, AppRole.superAdmin, AppRole.doctor, AppRole.support},
  ),
  AdminSection(
    Icons.apps_outlined,
    Icons.apps,
    'Services',
    '/admin/services',
    {AppRole.admin, AppRole.superAdmin, AppRole.support},
  ),
  AdminSection(Icons.fact_check_outlined, Icons.fact_check, 'Audit log', '/admin/audit', _adminRoles),
];

List<AdminSection> adminSectionsFor(AppRole role) =>
    adminSections.where((s) => s.roles.contains(role)).toList();

/// Where a staff member lands: the first section their role may open.
String adminHomePathFor(AppRole role) => adminSectionsFor(role).first.path;

bool roleCanOpenAdminPath(AppRole role, String location) =>
    adminSectionsFor(role).any((s) => s.path == location);

bool isProviderConsole(AppRole role) => role != AppRole.admin && role != AppRole.superAdmin;
