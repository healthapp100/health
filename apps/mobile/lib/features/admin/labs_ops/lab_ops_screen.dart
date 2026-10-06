import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/widgets/design_system.dart';
import '../../../core/widgets/responsive.dart';
import '../../../core/widgets/state_widgets.dart';
import '../../../models/enums.dart';
import '../../../models/lab.dart';
import '../shared/patient_picker.dart';
import 'lab_report_files.dart';
import 'labs_ops_providers.dart';
import 'labs_ops_service.dart';

final _dateTimeFormat = DateFormat('d MMM yyyy, h:mm a');

String _readable(Object e) => e.toString().replaceFirst('Exception: ', '');

void _snack(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Keep')),
        FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(action)),
      ],
    ),
  );
  return ok ?? false;
}

Future<DateTime?> _pickDateTime(BuildContext context, DateTime? initial) async {
  final now = DateTime.now();
  final date = await showDatePicker(
    context: context,
    initialDate: initial ?? now,
    firstDate: DateTime(now.year - 1),
    lastDate: DateTime(now.year + 2),
  );
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(initial ?? now),
  );
  if (time == null) return null;
  return DateTime(date.year, date.month, date.day, time.hour, time.minute);
}

/// Staff view of lab orders: list + filters, order detail, results with private-bucket files.
class LabOpsScreen extends ConsumerStatefulWidget {
  const LabOpsScreen({super.key});

  @override
  ConsumerState<LabOpsScreen> createState() => _LabOpsScreenState();
}

class _LabOpsScreenState extends ConsumerState<LabOpsScreen> {
  final _scroll = ScrollController();

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.hasClients && _scroll.position.extentAfter < 300) {
        ref.read(labOrdersProvider.notifier).loadMore();
      }
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _newOrder() async {
    final patient = await showPatientPicker(context);
    if (patient == null || !mounted) return;
    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _NewOrderSheet(patient: patient),
    );
    if (created == true && mounted) {
      await ref.read(labOrdersProvider.notifier).refresh();
    }
  }

  void _openDetail(LabOpsOrder order) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _OrderDetailSheet(initial: order),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(labOrdersProvider);
    final notifier = ref.read(labOrdersProvider.notifier);

    Widget body;
    if (state.loading && state.orders.isEmpty) {
      body = const Padding(padding: EdgeInsets.all(16), child: SkeletonList(count: 4));
    } else if (state.error != null && state.orders.isEmpty) {
      body = ErrorState(
        message: 'Could not load lab orders. ${_readable(state.error!)}',
        onRetry: notifier.refresh,
      );
    } else if (state.orders.isEmpty) {
      body = const EmptyState(
        icon: Icons.science_outlined,
        title: 'No lab orders',
        subtitle: 'Orders you create or can access will appear here.',
      );
    } else {
      body = RefreshIndicator(
        onRefresh: notifier.refresh,
        child: ListView.builder(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
          itemCount: state.orders.length + 1,
          itemBuilder: (context, index) {
            if (index == state.orders.length) {
              if (state.loadingMore) {
                return const Padding(
                  padding: EdgeInsets.all(16),
                  child: Center(child: CircularProgressIndicator()),
                );
              }
              if (state.moreError != null) {
                return Padding(
                  padding: const EdgeInsets.all(8),
                  child: Center(
                    child: TextButton.icon(
                      onPressed: notifier.loadMore,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Could not load more. Retry'),
                    ),
                  ),
                );
              }
              if (state.hasMore) {
                return Center(
                  child: TextButton(onPressed: notifier.loadMore, child: const Text('Load more')),
                );
              }
              return const SizedBox.shrink();
            }
            final item = state.orders[index];
            final order = item.order;
            return Card(
              child: ListTile(
                leading: const Icon(Icons.science_outlined),
                title: Text(item.patientName),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(order.testName),
                    Text(
                      order.scheduledAt != null
                          ? 'Scheduled ${_dateTimeFormat.format(order.scheduledAt!.toLocal())}'
                          : 'Not scheduled',
                    ),
                  ],
                ),
                isThreeLine: true,
                trailing: StatusChip(
                  label: labOrderStatusLabel(order.status),
                  tone: labOrderStatusTone(order.status),
                ),
                onTap: () => _openDetail(item),
              ),
            );
          },
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Labs')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _newOrder,
        icon: const Icon(Icons.add),
        label: const Text('New order'),
      ),
      body: ResponsiveContent(
        child: Column(
          children: [
            SizedBox(
              height: 52,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: const Text('All'),
                      selected: state.filter == null,
                      onSelected: (_) => notifier.setFilter(null),
                    ),
                  ),
                  for (final s in LabOrderStatus.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(labOrderStatusLabel(s)),
                        selected: state.filter == s,
                        onSelected: (_) => notifier.setFilter(s),
                      ),
                    ),
                ],
              ),
            ),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}

class _NewOrderSheet extends ConsumerStatefulWidget {
  final PatientSummary patient;
  const _NewOrderSheet({required this.patient});

  @override
  ConsumerState<_NewOrderSheet> createState() => _NewOrderSheetState();
}

class _NewOrderSheetState extends ConsumerState<_NewOrderSheet> {
  final _formKey = GlobalKey<FormState>();
  final _test = TextEditingController();
  DateTime? _scheduled;

  @override
  void dispose() {
    _test.dispose();
    super.dispose();
  }

  Future<bool> _save() async {
    if (!_formKey.currentState!.validate()) return false;
    try {
      await ref.read(labOpsServiceProvider).createOrder(
            patientId: widget.patient.id,
            testName: _test.text,
            scheduledAt: _scheduled,
          );
      return true;
    } catch (e) {
      if (mounted) _snack(context, 'Could not create the order. ${_readable(e)}');
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('New lab order', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 4),
              Text('For ${widget.patient.displayName}'),
              const SizedBox(height: 12),
              TextFormField(
                controller: _test,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Test name'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter the test name' : null,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                icon: const Icon(Icons.event_outlined),
                label: Text(
                  _scheduled == null
                      ? 'Set scheduled time (optional)'
                      : _dateTimeFormat.format(_scheduled!),
                ),
                onPressed: () async {
                  final picked = await _pickDateTime(context, _scheduled);
                  if (picked != null && mounted) setState(() => _scheduled = picked);
                },
              ),
              if (_scheduled != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () => setState(() => _scheduled = null),
                    child: const Text('Clear time'),
                  ),
                ),
              const SizedBox(height: 16),
              AnimatedConfirmButton(
                label: 'Create order',
                successLabel: 'Created',
                onPressed: _save,
                onSuccessComplete: () => Navigator.of(context).pop(true),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OrderDetailSheet extends ConsumerStatefulWidget {
  final LabOpsOrder initial;
  const _OrderDetailSheet({required this.initial});

  @override
  ConsumerState<_OrderDetailSheet> createState() => _OrderDetailSheetState();
}

class _OrderDetailSheetState extends ConsumerState<_OrderDetailSheet> {
  late LabOpsOrder _item = widget.initial;
  List<LabResult>? _results;
  Object? _resultsError;
  bool _busy = false;

  LabOrder get _order => _item.order;

  @override
  void initState() {
    super.initState();
    _loadResults();
  }

  Future<void> _loadResults() async {
    setState(() => _resultsError = null);
    try {
      final rows = await ref.read(labOpsServiceProvider).fetchResults(_order.id);
      if (!mounted) return;
      setState(() => _results = rows);
    } catch (e) {
      if (!mounted) return;
      setState(() => _resultsError = e);
    }
  }

  void _applyOrder(LabOrder order) {
    final updated = LabOpsOrder(order, _item.patientName);
    setState(() => _item = updated);
    ref.read(labOrdersProvider.notifier).replaceOrder(updated);
  }

  Future<void> _guard(String failure, Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (e) {
      if (mounted) _snack(context, '$failure ${_readable(e)}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _advance(LabOrderStatus next) {
    return _guard('Could not update the order.', () async {
      final updated = await ref.read(labOpsServiceProvider).updateStatus(_order.id, next);
      if (!mounted) return;
      _applyOrder(updated);
    });
  }

  Future<void> _cancel() async {
    final ok = await _confirm(
      context,
      title: 'Cancel this order?',
      message: '"${_order.testName}" for ${_item.patientName} will be marked as cancelled.',
      action: 'Cancel order',
    );
    if (!ok || !mounted) return;
    await _guard('Could not cancel the order.', () async {
      final updated =
          await ref.read(labOpsServiceProvider).updateStatus(_order.id, LabOrderStatus.cancelled);
      if (!mounted) return;
      _applyOrder(updated);
    });
  }

  Future<void> _editSchedule() async {
    final picked = await _pickDateTime(context, _order.scheduledAt?.toLocal());
    if (picked == null || !mounted) return;
    await _guard('Could not change the time.', () async {
      final updated = await ref.read(labOpsServiceProvider).updateScheduledAt(_order.id, picked);
      if (!mounted) return;
      _applyOrder(updated);
    });
  }

  Future<void> _openResultForm({LabResult? replacing}) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (context) => _ResultFormSheet(order: _order, replacing: replacing),
    );
    if (saved != true || !mounted) return;
    await _loadResults();
    if (!mounted) return;
    if (replacing == null && _order.status != LabOrderStatus.reported) {
      _applyOrder(
        LabOrder(
          id: _order.id,
          patientId: _order.patientId,
          orderedBy: _order.orderedBy,
          testName: _order.testName,
          status: LabOrderStatus.reported,
          scheduledAt: _order.scheduledAt,
          createdAt: _order.createdAt,
        ),
      );
    }
  }

  Future<void> _openFile(LabResult r) {
    return _guard('Could not open the report.', () async {
      await ref.read(labOpsServiceProvider).openReport(r.resultFileUrl!);
    });
  }

  Future<void> _delete(LabResult r) async {
    final ok = await _confirm(
      context,
      title: 'Delete this result?',
      message: 'The result and its attached file will be permanently deleted.',
      action: 'Delete',
    );
    if (!ok || !mounted) return;
    await _guard('Could not delete the result.', () async {
      await ref.read(labOpsServiceProvider).deleteResult(r);
      if (!mounted) return;
      await _loadResults();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final next = nextLabStatus(_order.status);
    final canCancel =
        _order.status != LabOrderStatus.reported && _order.status != LabOrderStatus.cancelled;
    final canAddResult = _order.status != LabOrderStatus.cancelled;

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.9),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          shrinkWrap: true,
          children: [
            Text(_order.testName, style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(_item.patientName, style: theme.textTheme.bodyLarge),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerLeft,
              child: StatusChip(
                label: labOrderStatusLabel(_order.status),
                tone: labOrderStatusTone(_order.status),
              ),
            ),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.event_outlined),
              title: Text(
                _order.scheduledAt != null
                    ? _dateTimeFormat.format(_order.scheduledAt!.toLocal())
                    : 'Not scheduled',
              ),
              subtitle: Text('Ordered ${_dateTimeFormat.format(_order.createdAt.toLocal())}'),
              trailing: _order.status == LabOrderStatus.cancelled
                  ? null
                  : TextButton(
                      onPressed: _busy ? null : _editSchedule,
                      child: const Text('Edit time'),
                    ),
            ),
            if (next != null) ...[
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _busy
                    ? null
                    : () => next == LabOrderStatus.reported
                        ? _openResultForm()
                        : _advance(next),
                child: Text('Mark ${labOrderStatusLabel(next).toLowerCase()}'),
              ),
            ],
            if (canCancel)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _busy ? null : _cancel,
                  icon: const Icon(Icons.cancel_outlined),
                  label: const Text('Cancel order'),
                ),
              ),
            const Divider(height: 32),
            Row(
              children: [
                Expanded(child: Text('Results', style: theme.textTheme.titleMedium)),
                if (canAddResult)
                  TextButton.icon(
                    onPressed: _busy ? null : () => _openResultForm(),
                    icon: const Icon(Icons.add),
                    label: const Text('Add result'),
                  ),
              ],
            ),
            if (_resultsError != null)
              ErrorState(
                message: 'Could not load results. ${_readable(_resultsError!)}',
                onRetry: _loadResults,
              )
            else if (_results == null)
              const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_results!.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text('No results recorded yet.'),
              )
            else
              for (final r in _results!)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r.resultSummary ?? 'No summary', style: theme.textTheme.bodyLarge),
                        const SizedBox(height: 2),
                        Text(
                          'Reported ${_dateTimeFormat.format(r.reportedAt.toLocal())}',
                          style: theme.textTheme.bodySmall,
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 4,
                          children: [
                            if (r.resultFileUrl != null)
                              TextButton.icon(
                                onPressed: _busy ? null : () => _openFile(r),
                                icon: const Icon(Icons.open_in_new, size: 18),
                                label: const Text('Open file'),
                              ),
                            TextButton.icon(
                              onPressed: _busy ? null : () => _openResultForm(replacing: r),
                              icon: const Icon(Icons.swap_horiz, size: 18),
                              label: Text(r.resultFileUrl == null ? 'Attach file' : 'Replace file'),
                            ),
                            TextButton.icon(
                              onPressed: _busy ? null : () => _delete(r),
                              icon: const Icon(Icons.delete_outline, size: 18),
                              label: const Text('Delete'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

/// Add a result (summary + optional file), or — when [replacing] is set — swap the file of an
/// existing result.
class _ResultFormSheet extends ConsumerStatefulWidget {
  final LabOrder order;
  final LabResult? replacing;
  const _ResultFormSheet({required this.order, this.replacing});

  @override
  ConsumerState<_ResultFormSheet> createState() => _ResultFormSheetState();
}

class _ResultFormSheetState extends ConsumerState<_ResultFormSheet> {
  final _summary = TextEditingController();
  PickedReportFile? _file;
  String? _fileError;
  bool _picking = false;

  bool get _isReplace => widget.replacing != null;

  @override
  void dispose() {
    _summary.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    setState(() {
      _picking = true;
      _fileError = null;
    });
    try {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: labReportExtensions,
      );
      if (picked == null) return;
      final size = await picked.length() ?? 0;
      final problem = validateLabReportFile(picked.name, size);
      if (problem != null) {
        if (mounted) setState(() => _fileError = problem);
        return;
      }
      final bytes = await picked.readAsBytes();
      final recheck = validateLabReportFile(picked.name, bytes.length);
      if (!mounted) return;
      setState(() {
        _file = recheck == null ? PickedReportFile(picked.name, bytes) : null;
        _fileError = recheck;
      });
    } catch (e) {
      if (mounted) setState(() => _fileError = 'Could not read that file. ${_readable(e)}');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<bool> _save() async {
    final service = ref.read(labOpsServiceProvider);
    try {
      if (_isReplace) {
        if (_file == null) {
          setState(() => _fileError = 'Choose a file first.');
          return false;
        }
        await service.replaceFile(
          order: widget.order,
          result: widget.replacing!,
          file: _file!,
        );
      } else {
        if (_summary.text.trim().isEmpty && _file == null) {
          setState(() => _fileError = 'Add a summary or attach a file.');
          return false;
        }
        await service.addResult(order: widget.order, summary: _summary.text, file: _file);
      }
      return true;
    } catch (e) {
      if (mounted) _snack(context, 'Could not save the result. ${_readable(e)}');
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, MediaQuery.of(context).viewInsets.bottom + 16),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(_isReplace ? 'Replace file' : 'Add result', style: theme.textTheme.titleLarge),
            const SizedBox(height: 4),
            Text(widget.order.testName),
            const SizedBox(height: 12),
            if (!_isReplace) ...[
              TextField(
                controller: _summary,
                minLines: 3,
                maxLines: 6,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(labelText: 'Result summary'),
              ),
              const SizedBox(height: 12),
            ],
            OutlinedButton.icon(
              onPressed: _picking ? null : _pick,
              icon: const Icon(Icons.attach_file),
              label: Text(_file?.name ?? 'Choose file (PDF, JPG, PNG, max 10 MB)'),
            ),
            if (_fileError != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(_fileError!, style: TextStyle(color: theme.colorScheme.error)),
              ),
            const SizedBox(height: 16),
            AnimatedConfirmButton(
              label: _isReplace ? 'Replace file' : 'Save result',
              successLabel: 'Saved',
              onPressed: _save,
              onSuccessComplete: () => Navigator.of(context).pop(true),
            ),
          ],
        ),
      ),
    );
  }
}
