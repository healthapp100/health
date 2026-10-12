import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/providers/service_providers.dart';
import '../../../core/widgets/responsive.dart';
import '../../../core/widgets/state_widgets.dart';
import '../../../models/content.dart';
import '../care_ops/ops_widgets.dart';

class SeminarEditScreen extends ConsumerStatefulWidget {
  final Seminar? seminar;
  const SeminarEditScreen({super.key, this.seminar});

  @override
  ConsumerState<SeminarEditScreen> createState() => _SeminarEditScreenState();
}

class _SeminarEditScreenState extends ConsumerState<SeminarEditScreen> {
  late final _titleController = TextEditingController(text: widget.seminar?.title ?? '');
  late final _descriptionController =
      TextEditingController(text: widget.seminar?.description ?? '');
  late final _speakerNameController =
      TextEditingController(text: widget.seminar?.speakerName ?? '');
  late final _speakerBioController =
      TextEditingController(text: widget.seminar?.speakerBio ?? '');
  final _joinUrlController = TextEditingController();
  final _passwordController = TextEditingController();
  late final _venueController = TextEditingController(text: widget.seminar?.venue ?? '');
  late final _bannerUrlController = TextEditingController(text: widget.seminar?.bannerUrl ?? '');
  late final _durationController =
      TextEditingController(text: widget.seminar?.durationMinutes?.toString() ?? '');
  late final _limitController =
      TextEditingController(text: widget.seminar?.registrationLimit?.toString() ?? '');
  late final _recordingUrlController =
      TextEditingController(text: widget.seminar?.recordingUrl ?? '');
  late final _notesController = TextEditingController(text: widget.seminar?.notes ?? '');

  late String _mode = widget.seminar?.mode ?? 'online';
  late String _status = widget.seminar?.status ?? 'scheduled';
  late DateTime _scheduledAt = widget.seminar?.scheduledAt ?? DateTime.now().add(const Duration(days: 1));
  bool _isSaving = false;
  bool _dirty = false;

  late final List<TextEditingController> _controllers = [
    _titleController,
    _descriptionController,
    _speakerNameController,
    _speakerBioController,
    _joinUrlController,
    _passwordController,
    _venueController,
    _bannerUrlController,
    _durationController,
    _limitController,
    _recordingUrlController,
    _notesController,
  ];

  @override
  void initState() {
    super.initState();
    final existing = widget.seminar;
    if (existing != null) _loadJoinDetails(existing.id);
    for (final c in _controllers) {
      c.addListener(_onChanged);
    }
  }

  void _onChanged() {
    if (mounted) setState(() => _dirty = true);
  }

  // Join link and password sit in a separate, tightly-RLS'd table (0018), so they are fetched on
  // open. Filling them in is not an edit, so the unsaved flag is restored afterwards.
  Future<void> _loadJoinDetails(String seminarId) async {
    try {
      final details = await ref.read(contentServiceProvider).getJoinDetails(seminarId);
      if (!mounted || details == null) return;
      final wasDirty = _dirty;
      _joinUrlController.text = details.joinUrl ?? '';
      _passwordController.text = details.meetingPassword ?? '';
      setState(() => _dirty = wasDirty);
    } catch (_) {
      // Non-fatal: the admin can re-enter them; saving simply overwrites.
    }
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDateTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: _scheduledAt,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365 * 2)),
    );
    if (date == null) return;
    if (!mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_scheduledAt),
    );
    if (time == null) return;
    setState(() {
      _dirty = true;
      _scheduledAt = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  Future<void> _save() async {
    final title = _titleController.text.trim();
    final speaker = _speakerNameController.text.trim();
    if (title.isEmpty || speaker.isEmpty) {
      showOpsSnack(context, 'A title and a speaker name are required.');
      return;
    }
    setState(() => _isSaving = true);
    try {
      final draft = Seminar(
        id: widget.seminar?.id ?? '',
        title: title,
        description: _descriptionController.text.trim().isEmpty
            ? null
            : _descriptionController.text.trim(),
        speakerName: speaker,
        speakerBio:
            _speakerBioController.text.trim().isEmpty ? null : _speakerBioController.text.trim(),
        scheduledAt: _scheduledAt,
        recordingUrl: _recordingUrlController.text.trim().isEmpty
            ? null
            : _recordingUrlController.text.trim(),
        mode: _mode,
        durationMinutes: int.tryParse(_durationController.text.trim()),
        venue: _mode == 'offline' && _venueController.text.trim().isNotEmpty
            ? _venueController.text.trim()
            : null,
        bannerUrl: _bannerUrlController.text.trim().isEmpty ? null : _bannerUrlController.text.trim(),
        registrationLimit: int.tryParse(_limitController.text.trim()),
        status: _status,
        notes: _notesController.text.trim().isEmpty ? null : _notesController.text.trim(),
      );
      final service = ref.read(contentServiceProvider);
      final String seminarId;
      if (widget.seminar == null) {
        seminarId = (await service.createSeminar(draft)).id;
      } else {
        seminarId = widget.seminar!.id;
        await service.updateSeminar(seminarId, draft);
      }
      final isOnline = _mode == 'online';
      await service.saveJoinDetails(
        seminarId,
        SeminarJoinDetails(
          joinUrl: isOnline && _joinUrlController.text.trim().isNotEmpty
              ? _joinUrlController.text.trim()
              : null,
          meetingPassword: isOnline && _passwordController.text.trim().isNotEmpty
              ? _passwordController.text.trim()
              : null,
        ),
      );
      if (mounted) {
        setState(() => _dirty = false);
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) showOpsSnack(context, 'Could not save the seminar. ${humanizeError(e)}');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.seminar != null;
    final theme = Theme.of(context);
    return UnsavedChangesGuard(
      dirty: _dirty && !_isSaving,
      child: Scaffold(
        appBar: AppBar(title: Text(isEditing ? 'Edit seminar' : 'Add seminar')),
        bottomNavigationBar: StickySaveBar(
          status: _dirty ? 'You have unsaved changes.' : 'No changes to save.',
          label: isEditing ? 'Save changes' : 'Save seminar',
          busy: _isSaving,
          onSave: _save,
        ),
        body: ResponsiveContent(
          maxWidth: 760,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
            children: [
              FormSection(
                title: 'Details',
                children: [
                  TextField(
                    controller: _titleController,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(labelText: 'Title'),
                  ),
                  CountedField(
                    controller: _descriptionController,
                    label: 'Description',
                    minLines: 3,
                    maxLines: 8,
                  ),
                  TextField(
                    controller: _speakerNameController,
                    textCapitalization: TextCapitalization.words,
                    decoration: const InputDecoration(labelText: 'Speaker name'),
                  ),
                  CountedField(
                    controller: _speakerBioController,
                    label: 'Speaker bio',
                    minLines: 2,
                    maxLines: 5,
                  ),
                ],
              ),
              FormSection(
                title: 'Schedule',
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Date and time', style: theme.textTheme.titleSmall),
                            const SizedBox(height: 2),
                            Text(
                              DateFormat('EEE, d MMM yyyy, h:mm a').format(_scheduledAt),
                              style: tabularStyle(theme.textTheme.bodySmall),
                            ),
                          ],
                        ),
                      ),
                      TextButton(onPressed: _pickDateTime, child: const Text('Change')),
                    ],
                  ),
                  TextField(
                    controller: _durationController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Duration in minutes (optional)'),
                  ),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'online', label: Text('Online')),
                      ButtonSegment(value: 'offline', label: Text('In person')),
                    ],
                    selected: {_mode},
                    onSelectionChanged: (s) => setState(() {
                      _mode = s.first;
                      _dirty = true;
                    }),
                  ),
                  if (_mode == 'online') ...[
                    TextField(
                      controller: _joinUrlController,
                      keyboardType: TextInputType.url,
                      decoration: const InputDecoration(
                        labelText: 'Meeting link',
                        helperText: 'Google Meet or Zoom. Only registered patients see it.',
                      ),
                    ),
                    TextField(
                      controller: _passwordController,
                      decoration: const InputDecoration(labelText: 'Meeting password (optional)'),
                    ),
                  ] else
                    TextField(
                      controller: _venueController,
                      textCapitalization: TextCapitalization.words,
                      decoration: const InputDecoration(labelText: 'Venue address'),
                    ),
                ],
              ),
              FormSection(
                title: 'Media',
                children: [
                  TextField(
                    controller: _bannerUrlController,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(labelText: 'Banner image link (optional)'),
                  ),
                  TextField(
                    controller: _recordingUrlController,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'Recording link (optional)',
                      helperText: 'Add this after the seminar has ended.',
                    ),
                  ),
                ],
              ),
              FormSection(
                title: 'Publishing',
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: _status,
                    decoration: const InputDecoration(labelText: 'Status'),
                    items: const [
                      DropdownMenuItem(value: 'scheduled', child: Text('Scheduled')),
                      DropdownMenuItem(value: 'cancelled', child: Text('Cancelled')),
                      DropdownMenuItem(value: 'completed', child: Text('Completed')),
                    ],
                    onChanged: (v) => setState(() {
                      _status = v ?? _status;
                      _dirty = true;
                    }),
                  ),
                  TextField(
                    controller: _limitController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Registration limit (optional)'),
                  ),
                  CountedField(
                    controller: _notesController,
                    label: 'Internal notes (optional)',
                    minLines: 2,
                    maxLines: 6,
                    hint: 'Only staff can see these.',
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
