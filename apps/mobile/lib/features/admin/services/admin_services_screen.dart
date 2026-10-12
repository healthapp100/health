import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/providers/service_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/design_system.dart';
import '../../../core/widgets/responsive.dart';
import '../../../core/widgets/state_widgets.dart';
import '../../../models/profile.dart' show ProviderDirectoryEntry;
import '../../../models/services_models.dart';
import '../../care/care_providers.dart';
import '../people/people_service.dart' show friendlyError;
import '../shared/admin_widgets.dart';
import 'admin_services_providers.dart';

void _showInvalid(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

/// Shared gate for every delete on this screen: a single misclick must never destroy a message,
/// video or directory listing with no undo. Returns true only if the admin confirmed.
Future<bool> _confirmDelete(BuildContext context, String itemLabel) {
  return confirmAction(
    context,
    title: 'Delete this item?',
    body: '"$itemLabel" will be deleted for good. This cannot be undone.',
    action: 'Delete',
    destructive: true,
  );
}

/// Runs a delete after confirmation and reports a failure instead of swallowing it.
Future<void> _deleteWithConfirm(
  BuildContext context,
  String label,
  Future<void> Function() delete,
) async {
  if (!await _confirmDelete(context, label)) return;
  try {
    await delete();
  } catch (e) {
    if (context.mounted) _showInvalid(context, 'Could not delete. ${friendlyError(e)}');
  }
}

Future<T?> _openSheet<T>(BuildContext context, Widget Function(BuildContext) builder) {
  return showModalBottomSheet<T>(context: context, isScrollControlled: true, builder: builder);
}

String? _blankToNull(String text) => text.trim().isEmpty ? null : text.trim();

/// One staff screen with a tab per Services directory (daily messages, videos, labs, health
/// kits, medicines, doctor info). Each form is only a handful of fields, so one consolidated
/// screen is easier to move around than six separate routes.
class AdminServicesScreen extends ConsumerStatefulWidget {
  const AdminServicesScreen({super.key});

  @override
  ConsumerState<AdminServicesScreen> createState() => _AdminServicesScreenState();
}

class _AdminServicesScreenState extends ConsumerState<AdminServicesScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 6, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ResponsiveContent(
      maxWidth: 1000,
      child: Column(
        children: [
          const PageHeader(
            overline: 'Staff',
            title: 'Services',
            subtitle: 'The directories and daily content patients see.',
            padding: EdgeInsets.fromLTRB(20, 16, 20, 4),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TabBar(
              controller: _tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              tabs: const [
                Tab(text: 'Daily messages'),
                Tab(text: 'Daily videos'),
                Tab(text: 'Labs'),
                Tab(text: 'Health kits'),
                Tab(text: 'Medicines'),
                Tab(text: 'Doctor info'),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: const [
                _MonitoringMessagesTab(),
                _DailyVideosTab(),
                _LabDirectoryTab(),
                _HealthKitsTab(),
                _MedicinesTab(),
                _DoctorContactInfoTab(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A tab body: an "Add" action on top and the items as one ruled list below. Loading, error and
/// empty states are handled here so the six tabs behave identically.
class _DirectoryTab<T> extends StatelessWidget {
  final AsyncValue<List<T>> async;
  final String addLabel;
  final VoidCallback? onAdd;
  final IconData emptyIcon;
  final String emptyTitle;
  final String? emptySubtitle;
  final Widget Function(T item) rowBuilder;

  const _DirectoryTab({
    required this.async,
    required this.addLabel,
    required this.onAdd,
    required this.emptyIcon,
    required this.emptyTitle,
    required this.rowBuilder,
    this.emptySubtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (onAdd != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
            child: OutlinedButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add, size: 18),
              label: Text(addLabel),
            ),
          ),
        Expanded(
          child: async.when(
            data: (items) {
              if (items.isEmpty) {
                return EmptyState(icon: emptyIcon, title: emptyTitle, subtitle: emptySubtitle);
              }
              return ListView(
                padding: EdgeInsets.fromLTRB(20, onAdd == null ? 14 : 0, 20, 32),
                children: [
                  AnimatedListEntry(
                    index: 0,
                    child: RuledList(children: [for (final item in items) rowBuilder(item)]),
                  ),
                ],
              );
            },
            loading: () =>
                const Padding(padding: EdgeInsets.all(20), child: SkeletonList(count: 3)),
            error: (e, _) => ErrorState(message: humanizeError(e)),
          ),
        ),
      ],
    );
  }
}

class _DeleteButton extends StatelessWidget {
  final VoidCallback onPressed;
  final String label;
  const _DeleteButton({required this.onPressed, required this.label});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: const Icon(Icons.delete_outline, size: 20),
      tooltip: 'Delete $label',
      color: Palette.of(context).inkMuted,
      onPressed: onPressed,
    );
  }
}

class _MonitoringMessagesTab extends ConsumerWidget {
  const _MonitoringMessagesTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _DirectoryTab<MonitoringMessage>(
      async: ref.watch(adminMonitoringMessagesProvider),
      addLabel: 'New message',
      onAdd: () => _openSheet(context, (_) => const _MonitoringMessageForm()),
      emptyIcon: Icons.campaign_outlined,
      emptyTitle: 'No messages sent yet',
      emptySubtitle: 'Messages to all patients, or to one patient, will be listed here.',
      rowBuilder: (message) => RuledRow(
        title: message.title,
        subtitle: message.body,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            StatusChip(
              label: message.isBroadcast ? 'All patients' : 'One patient',
              tone: message.isBroadcast ? StatusTone.info : StatusTone.neutral,
            ),
            _DeleteButton(
              label: message.title,
              onPressed: () => _deleteWithConfirm(
                context,
                message.title,
                () =>
                    ref.read(servicesDirectoryServiceProvider).deleteMonitoringMessage(message.id),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MonitoringMessageForm extends ConsumerStatefulWidget {
  const _MonitoringMessageForm();

  @override
  ConsumerState<_MonitoringMessageForm> createState() => _MonitoringMessageFormState();
}

class _MonitoringMessageFormState extends ConsumerState<_MonitoringMessageForm> {
  final _titleController = TextEditingController();
  final _bodyController = TextEditingController();
  final _patientIdController = TextEditingController();
  bool _isBroadcast = true;

  @override
  void dispose() {
    _titleController.dispose();
    _bodyController.dispose();
    _patientIdController.dispose();
    super.dispose();
  }

  Future<bool> _save() async {
    final title = _titleController.text.trim();
    final body = _bodyController.text.trim();
    if (title.isEmpty || body.isEmpty) {
      _showInvalid(context, 'Please fill in the required fields.');
      return false;
    }
    try {
      await ref.read(servicesDirectoryServiceProvider).createMonitoringMessage(
            MonitoringMessage(
              id: '',
              patientId: _isBroadcast ? null : _blankToNull(_patientIdController.text),
              title: title,
              body: body,
              createdBy: '',
              createdAt: DateTime.now(),
            ),
          );
      return true;
    } catch (e) {
      if (mounted) _showInvalid(context, 'Could not send. ${friendlyError(e)}');
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return SheetFrame(
      title: 'New daily message',
      children: [
        SegmentedButton<bool>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: true, label: Text('All patients')),
            ButtonSegment(value: false, label: Text('One patient')),
          ],
          selected: {_isBroadcast},
          onSelectionChanged: (s) => setState(() => _isBroadcast = s.first),
        ),
        if (!_isBroadcast) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _patientIdController,
            decoration: const InputDecoration(
              labelText: 'Patient profile ID',
              helperText: 'Copy it from the profiles table in Supabase.',
            ),
          ),
        ],
        const SizedBox(height: 12),
        TextField(
            controller: _titleController,
            decoration: const InputDecoration(labelText: 'Title'),
            ),
        const SizedBox(height: 12),
        TextField(
          controller: _bodyController,
          maxLines: 4,
          decoration: const InputDecoration(labelText: 'Message'),
        ),
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          child: AnimatedConfirmButton(
            label: 'Send message',
            successLabel: 'Sent',
            onPressed: _save,
            onSuccessComplete: () {
              if (mounted) Navigator.of(context).pop();
            },
          ),
        ),
      ],
    );
  }
}

class _DailyVideosTab extends ConsumerWidget {
  const _DailyVideosTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _DirectoryTab<DailyVideo>(
      async: ref.watch(adminDailyVideosProvider),
      addLabel: 'Add video',
      onAdd: () => _openSheet(context, (_) => const _DailyVideoForm()),
      emptyIcon: Icons.play_circle_outline,
      emptyTitle: 'No videos yet',
      emptySubtitle: 'Add a link and patients will see it in their daily videos.',
      rowBuilder: (video) => RuledRow(
        title: video.title,
        subtitle: video.isExpired
            ? 'Expired ${DateFormat('d MMM').format(video.expiresAt!)}'
            : video.isCurrentlyVisible
                ? 'Visible now'
                : 'Scheduled for ${DateFormat('d MMM, h:mm a').format(video.publishAt)}',
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            StatusChip(
              label:
                  video.isExpired ? 'Expired' : (video.isCurrentlyVisible ? 'Live' : 'Scheduled'),
              tone: video.isExpired
                  ? StatusTone.neutral
                  : (video.isCurrentlyVisible ? StatusTone.success : StatusTone.info),
            ),
            _DeleteButton(
              label: video.title,
              onPressed: () => _deleteWithConfirm(
                context,
                video.title,
                () => ref.read(servicesDirectoryServiceProvider).deleteVideo(video.id),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DailyVideoForm extends ConsumerStatefulWidget {
  const _DailyVideoForm();

  @override
  ConsumerState<_DailyVideoForm> createState() => _DailyVideoFormState();
}

class _DailyVideoFormState extends ConsumerState<_DailyVideoForm> {
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _urlController = TextEditingController();
  DateTime? _expiresAt;

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _pickExpiry() async {
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime.now().add(const Duration(days: 7)),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date != null) setState(() => _expiresAt = date);
  }

  Future<bool> _save() async {
    final title = _titleController.text.trim();
    final url = _urlController.text.trim();
    if (title.isEmpty || url.isEmpty) {
      _showInvalid(context, 'Please fill in the required fields.');
      return false;
    }
    try {
      await ref.read(servicesDirectoryServiceProvider).createVideo(
            DailyVideo(
              id: '',
              title: title,
              description: _blankToNull(_descriptionController.text),
              videoUrl: url,
              publishAt: DateTime.now(),
              expiresAt: _expiresAt,
              createdBy: '',
              createdAt: DateTime.now(),
            ),
          );
      return true;
    } catch (e) {
      if (mounted) _showInvalid(context, 'Could not save. ${friendlyError(e)}');
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SheetFrame(
      title: 'Add a daily video',
      children: [
        TextField(
            controller: _titleController,
            decoration: const InputDecoration(labelText: 'Title'),
            ),
        const SizedBox(height: 12),
        TextField(
          controller: _descriptionController,
          decoration: const InputDecoration(labelText: 'Description (optional)'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _urlController,
          decoration: const InputDecoration(labelText: 'YouTube or Google Drive link'),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Text(
                _expiresAt == null
                    ? 'Never expires'
                    : 'Expires on ${DateFormat('d MMM yyyy').format(_expiresAt!)}',
                style: theme.textTheme.bodyMedium,
              ),
            ),
            TextButton(
              onPressed: _pickExpiry,
              child: Text(_expiresAt == null ? 'Set expiry' : 'Change'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: AnimatedConfirmButton(
            label: 'Add video',
            successLabel: 'Added',
            onPressed: _save,
            onSuccessComplete: () {
              if (mounted) Navigator.of(context).pop();
            },
          ),
        ),
      ],
    );
  }
}

/// Published switch used by the three directory forms.
class _PublishedSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  const _PublishedSwitch({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      title: const Text('Visible to patients'),
      value: value,
      onChanged: onChanged,
    );
  }
}

String _kindLabel(String kind) => kind == 'clinic' ? 'Clinic' : 'Diagnostic center';

String _categoryLabel(String category) =>
    category.isEmpty ? category : '${category[0].toUpperCase()}${category.substring(1)}';

class _LabDirectoryTab extends ConsumerWidget {
  const _LabDirectoryTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _DirectoryTab<LabDirectoryEntry>(
      async: ref.watch(adminLabDirectoryProvider),
      addLabel: 'Add listing',
      onAdd: () => _openSheet(context, (_) => const _LabDirectoryForm()),
      emptyIcon: Icons.science_outlined,
      emptyTitle: 'No listings yet',
      emptySubtitle: 'Clinics and diagnostic centers you add will show up for patients.',
      rowBuilder: (entry) => RuledRow(
        title: entry.name,
        subtitle: _kindLabel(entry.kind),
        onTap: () => _openSheet(context, (_) => _LabDirectoryForm(existing: entry)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!entry.published) const StatusChip(label: 'Draft', tone: StatusTone.neutral),
            _DeleteButton(
              label: entry.name,
              onPressed: () => _deleteWithConfirm(
                context,
                entry.name,
                () => ref.read(servicesDirectoryServiceProvider).deleteLabEntry(entry.id),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _LabDirectoryForm extends ConsumerStatefulWidget {
  final LabDirectoryEntry? existing;
  const _LabDirectoryForm({this.existing});

  @override
  ConsumerState<_LabDirectoryForm> createState() => _LabDirectoryFormState();
}

class _LabDirectoryFormState extends ConsumerState<_LabDirectoryForm> {
  late final _nameController = TextEditingController(text: widget.existing?.name ?? '');
  late final _doctorController = TextEditingController(text: widget.existing?.doctorName ?? '');
  late final _phoneController = TextEditingController(text: widget.existing?.contactPhone ?? '');
  late final _emailController = TextEditingController(text: widget.existing?.contactEmail ?? '');
  late final _addressController = TextEditingController(text: widget.existing?.address ?? '');
  late final _servicesController = TextEditingController(text: widget.existing?.services ?? '');
  late final _timingsController = TextEditingController(text: widget.existing?.timings ?? '');
  late final _linkController = TextEditingController(text: widget.existing?.externalLink ?? '');
  late String _kind = widget.existing?.kind ?? 'diagnostic_center';
  late bool _published = widget.existing?.published ?? true;

  @override
  void dispose() {
    for (final c in [
      _nameController,
      _doctorController,
      _phoneController,
      _emailController,
      _addressController,
      _servicesController,
      _timingsController,
      _linkController,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<bool> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      _showInvalid(context, 'Please fill in the required fields.');
      return false;
    }
    try {
      final draft = LabDirectoryEntry(
        id: widget.existing?.id ?? '',
        name: name,
        kind: _kind,
        doctorName: _blankToNull(_doctorController.text),
        contactPhone: _blankToNull(_phoneController.text),
        contactEmail: _blankToNull(_emailController.text),
        address: _blankToNull(_addressController.text),
        services: _blankToNull(_servicesController.text),
        timings: _blankToNull(_timingsController.text),
        externalLink: _blankToNull(_linkController.text),
        published: _published,
      );
      final service = ref.read(servicesDirectoryServiceProvider);
      if (widget.existing == null) {
        await service.createLabEntry(draft);
      } else {
        await service.updateLabEntry(widget.existing!.id, draft);
      }
      return true;
    } catch (e) {
      if (mounted) _showInvalid(context, 'Could not save. ${friendlyError(e)}');
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return SheetFrame(
      title: widget.existing == null ? 'Add lab listing' : 'Edit lab listing',
      children: [
        TextField(
            controller: _nameController,
            decoration: const InputDecoration(labelText: 'Name'),
            ),
        const SizedBox(height: 12),
        SegmentedButton<String>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 'clinic', label: Text('Clinic')),
            ButtonSegment(value: 'diagnostic_center', label: Text('Diagnostic center')),
          ],
          selected: {_kind},
          onSelectionChanged: (s) => setState(() => _kind = s.first),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _doctorController,
          decoration: const InputDecoration(labelText: 'Doctor name (optional)'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _phoneController,
          decoration: const InputDecoration(labelText: 'Contact phone'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _emailController,
          decoration: const InputDecoration(labelText: 'Contact email'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _addressController,
          decoration: const InputDecoration(labelText: 'Address'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _servicesController,
          decoration: const InputDecoration(labelText: 'Services offered'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _timingsController,
          decoration: const InputDecoration(labelText: 'Timings'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _linkController,
          decoration: const InputDecoration(labelText: 'Website link (optional)'),
        ),
        const SizedBox(height: 8),
        _PublishedSwitch(value: _published, onChanged: (v) => setState(() => _published = v)),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: AnimatedConfirmButton(
            label: widget.existing == null ? 'Add listing' : 'Save changes',
            successLabel: 'Saved',
            onPressed: _save,
            onSuccessComplete: () {
              if (mounted) Navigator.of(context).pop();
            },
          ),
        ),
      ],
    );
  }
}

class _HealthKitsTab extends ConsumerWidget {
  const _HealthKitsTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _DirectoryTab<HealthKitEntry>(
      async: ref.watch(adminHealthKitsProvider),
      addLabel: 'Add item',
      onAdd: () => _openSheet(context, (_) => const _HealthKitForm()),
      emptyIcon: Icons.fitness_center_outlined,
      emptyTitle: 'No items yet',
      emptySubtitle: 'Devices, kits and equipment you add will show up for patients.',
      rowBuilder: (entry) => RuledRow(
        title: entry.name,
        subtitle: _categoryLabel(entry.category),
        onTap: () => _openSheet(context, (_) => _HealthKitForm(existing: entry)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!entry.published) const StatusChip(label: 'Draft', tone: StatusTone.neutral),
            _DeleteButton(
              label: entry.name,
              onPressed: () => _deleteWithConfirm(
                context,
                entry.name,
                () => ref.read(servicesDirectoryServiceProvider).deleteHealthKit(entry.id),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HealthKitForm extends ConsumerStatefulWidget {
  final HealthKitEntry? existing;
  const _HealthKitForm({this.existing});

  @override
  ConsumerState<_HealthKitForm> createState() => _HealthKitFormState();
}

class _HealthKitFormState extends ConsumerState<_HealthKitForm> {
  late final _nameController = TextEditingController(text: widget.existing?.name ?? '');
  late final _descriptionController =
      TextEditingController(text: widget.existing?.description ?? '');
  late final _supplierController = TextEditingController(text: widget.existing?.supplierName ?? '');
  late final _purchaseLinkController =
      TextEditingController(text: widget.existing?.purchaseLink ?? '');
  late final _instructionsController =
      TextEditingController(text: widget.existing?.instructions ?? '');
  late String _category = widget.existing?.category ?? 'device';
  late bool _published = widget.existing?.published ?? true;

  @override
  void dispose() {
    for (final c in [
      _nameController,
      _descriptionController,
      _supplierController,
      _purchaseLinkController,
      _instructionsController,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<bool> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      _showInvalid(context, 'Please fill in the required fields.');
      return false;
    }
    try {
      final draft = HealthKitEntry(
        id: widget.existing?.id ?? '',
        name: name,
        category: _category,
        description: _blankToNull(_descriptionController.text),
        supplierName: _blankToNull(_supplierController.text),
        purchaseLink: _blankToNull(_purchaseLinkController.text),
        instructions: _blankToNull(_instructionsController.text),
        published: _published,
      );
      final service = ref.read(servicesDirectoryServiceProvider);
      if (widget.existing == null) {
        await service.createHealthKit(draft);
      } else {
        await service.updateHealthKit(widget.existing!.id, draft);
      }
      return true;
    } catch (e) {
      if (mounted) _showInvalid(context, 'Could not save. ${friendlyError(e)}');
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return SheetFrame(
      title: widget.existing == null ? 'Add health kit item' : 'Edit health kit item',
      children: [
        TextField(
            controller: _nameController,
            decoration: const InputDecoration(labelText: 'Name'),
            ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _category,
          decoration: const InputDecoration(labelText: 'Category'),
          items: const [
            DropdownMenuItem(value: 'device', child: Text('Device')),
            DropdownMenuItem(value: 'kit', child: Text('Kit')),
            DropdownMenuItem(value: 'equipment', child: Text('Equipment')),
          ],
          onChanged: (v) => setState(() => _category = v ?? _category),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _descriptionController,
          decoration: const InputDecoration(labelText: 'Description'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _supplierController,
          decoration: const InputDecoration(labelText: 'Supplier name'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _purchaseLinkController,
          decoration: const InputDecoration(labelText: 'Purchase link'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _instructionsController,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Instructions'),
        ),
        const SizedBox(height: 8),
        _PublishedSwitch(value: _published, onChanged: (v) => setState(() => _published = v)),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: AnimatedConfirmButton(
            label: widget.existing == null ? 'Add item' : 'Save changes',
            successLabel: 'Saved',
            onPressed: _save,
            onSuccessComplete: () {
              if (mounted) Navigator.of(context).pop();
            },
          ),
        ),
      ],
    );
  }
}

class _MedicinesTab extends ConsumerWidget {
  const _MedicinesTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return _DirectoryTab<MedicineInfo>(
      async: ref.watch(adminMedicinesProvider),
      addLabel: 'Add medicine',
      onAdd: () => _openSheet(context, (_) => const _MedicineForm()),
      emptyIcon: Icons.medication_outlined,
      emptyTitle: 'No entries yet',
      emptySubtitle: 'Medicine information you add will show up for patients.',
      rowBuilder: (medicine) => RuledRow(
        title: medicine.name,
        subtitle: medicine.category,
        onTap: () => _openSheet(context, (_) => _MedicineForm(existing: medicine)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!medicine.published) const StatusChip(label: 'Draft', tone: StatusTone.neutral),
            _DeleteButton(
              label: medicine.name,
              onPressed: () => _deleteWithConfirm(
                context,
                medicine.name,
                () => ref.read(servicesDirectoryServiceProvider).deleteMedicine(medicine.id),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MedicineForm extends ConsumerStatefulWidget {
  final MedicineInfo? existing;
  const _MedicineForm({this.existing});

  @override
  ConsumerState<_MedicineForm> createState() => _MedicineFormState();
}

class _MedicineFormState extends ConsumerState<_MedicineForm> {
  late final _nameController = TextEditingController(text: widget.existing?.name ?? '');
  late final _categoryController = TextEditingController(text: widget.existing?.category ?? '');
  late final _descriptionController =
      TextEditingController(text: widget.existing?.description ?? '');
  late final _recommendationsController =
      TextEditingController(text: widget.existing?.recommendations ?? '');
  late final _linkController = TextEditingController(text: widget.existing?.externalLink ?? '');
  late bool _published = widget.existing?.published ?? true;

  @override
  void dispose() {
    for (final c in [
      _nameController,
      _categoryController,
      _descriptionController,
      _recommendationsController,
      _linkController,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<bool> _save() async {
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      _showInvalid(context, 'Please fill in the required fields.');
      return false;
    }
    try {
      final draft = MedicineInfo(
        id: widget.existing?.id ?? '',
        name: name,
        category: _blankToNull(_categoryController.text),
        description: _blankToNull(_descriptionController.text),
        recommendations: _blankToNull(_recommendationsController.text),
        externalLink: _blankToNull(_linkController.text),
        published: _published,
      );
      final service = ref.read(servicesDirectoryServiceProvider);
      if (widget.existing == null) {
        await service.createMedicine(draft);
      } else {
        await service.updateMedicine(widget.existing!.id, draft);
      }
      return true;
    } catch (e) {
      if (mounted) _showInvalid(context, 'Could not save. ${friendlyError(e)}');
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return SheetFrame(
      title: widget.existing == null ? 'Add medicine info' : 'Edit medicine info',
      children: [
        TextField(
            controller: _nameController,
            decoration: const InputDecoration(labelText: 'Name'),
            ),
        const SizedBox(height: 12),
        TextField(
          controller: _categoryController,
          decoration: const InputDecoration(labelText: 'Category (optional)'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _descriptionController,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Description'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _recommendationsController,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Recommendations'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _linkController,
          decoration: const InputDecoration(labelText: 'Link (optional)'),
        ),
        const SizedBox(height: 8),
        _PublishedSwitch(value: _published, onChanged: (v) => setState(() => _published = v)),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: AnimatedConfirmButton(
            label: widget.existing == null ? 'Add medicine' : 'Save changes',
            successLabel: 'Saved',
            onPressed: _save,
            onSuccessComplete: () {
              if (mounted) Navigator.of(context).pop();
            },
          ),
        ),
      ],
    );
  }
}

/// Extra contact and availability info shown beside a verified doctor's directory card. It
/// lists every verified doctor (the same source the patient "Find a doctor" tab uses), so staff
/// pick a person instead of typing a profile ID.
class _DoctorContactInfoTab extends ConsumerWidget {
  const _DoctorContactInfoTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final doctorsAsync = ref.watch(verifiedDoctorsProvider);
    final contactInfoAsync = ref.watch(adminDoctorContactInfoProvider);
    final contactByProviderId = {
      for (final c in contactInfoAsync.valueOrNull ?? <DoctorContactInfo>[]) c.providerProfileId: c,
    };

    return _DirectoryTab<ProviderDirectoryEntry>(
      async: doctorsAsync,
      addLabel: '',
      onAdd: null,
      emptyIcon: Icons.medical_information_outlined,
      emptyTitle: 'No verified doctors yet',
      emptySubtitle: 'Verify a doctor under People first, then add their contact info here.',
      rowBuilder: (doctor) {
        final info = contactByProviderId[doctor.profileId];
        return RuledRow(
          title: doctor.fullName,
          subtitle: info == null
              ? 'No contact info yet'
              : [
                  if (info.contactPhone != null) info.contactPhone!,
                  if (info.availability != null) info.availability!,
                ].join('  ·  '),
          trailing: TextButton(
            onPressed: () => _openSheet(
              context,
              (_) => _DoctorContactInfoForm(doctorId: doctor.profileId, existing: info),
            ),
            child: Text(info == null ? 'Add info' : 'Edit'),
          ),
        );
      },
    );
  }
}

class _DoctorContactInfoForm extends ConsumerStatefulWidget {
  final String doctorId;
  final DoctorContactInfo? existing;
  const _DoctorContactInfoForm({required this.doctorId, this.existing});

  @override
  ConsumerState<_DoctorContactInfoForm> createState() => _DoctorContactInfoFormState();
}

class _DoctorContactInfoFormState extends ConsumerState<_DoctorContactInfoForm> {
  late final _phoneController = TextEditingController(text: widget.existing?.contactPhone ?? '');
  late final _emailController = TextEditingController(text: widget.existing?.contactEmail ?? '');
  late final _feeController = TextEditingController(text: widget.existing?.consultationFee ?? '');
  late final _availabilityController =
      TextEditingController(text: widget.existing?.availability ?? '');
  late final _notesController = TextEditingController(text: widget.existing?.notes ?? '');

  @override
  void dispose() {
    for (final c in [
      _phoneController,
      _emailController,
      _feeController,
      _availabilityController,
      _notesController,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<bool> _save() async {
    try {
      await ref.read(servicesDirectoryServiceProvider).upsertDoctorContactInfo(
            DoctorContactInfo(
              id: widget.existing?.id ?? '',
              providerProfileId: widget.doctorId,
              contactPhone: _blankToNull(_phoneController.text),
              contactEmail: _blankToNull(_emailController.text),
              consultationFee: _blankToNull(_feeController.text),
              availability: _blankToNull(_availabilityController.text),
              notes: _blankToNull(_notesController.text),
              published: true,
            ),
          );
      return true;
    } catch (e) {
      if (mounted) _showInvalid(context, 'Could not save. ${friendlyError(e)}');
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return SheetFrame(
      title: 'Doctor contact info',
      children: [
        TextField(
          controller: _phoneController,
          decoration: const InputDecoration(labelText: 'Contact phone'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _emailController,
          decoration: const InputDecoration(labelText: 'Contact email'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _feeController,
          decoration: const InputDecoration(labelText: 'Consultation fee'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _availabilityController,
          decoration:
              const InputDecoration(labelText: 'Availability, for example Mon to Fri, 10am to 4pm'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _notesController,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Notes (optional)'),
        ),
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          child: AnimatedConfirmButton(
            label: 'Save',
            successLabel: 'Saved',
            onPressed: _save,
            onSuccessComplete: () {
              if (mounted) Navigator.of(context).pop();
            },
          ),
        ),
      ],
    );
  }
}
