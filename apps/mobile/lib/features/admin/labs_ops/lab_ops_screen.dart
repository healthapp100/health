import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/design_system.dart';
import '../../../core/widgets/responsive.dart';
import '../../../core/widgets/state_widgets.dart';
import '../../../models/enums.dart';
import '../../../models/lab.dart';
import '../care_ops/care_ops_widgets.dart' show WhenCell;
import '../care_ops/ops_widgets.dart';
import '../shared/patient_picker.dart';
import 'lab_report_files.dart';
import 'labs_ops_providers.dart';
import 'labs_ops_service.dart';

final _dateTimeFormat = DateFormat('d MMM yyyy, h:mm a');

/// Turns a thrown object into one plain sentence. Service errors that were written for people
/// ("Exception: Could not open the report on this device.") keep their text; anything that looks
/// like a raw exception becomes a generic line.
String _readable(Object e) => humanizeError(e.toString().replaceFirst('Exception: ', ''));

void _snack(BuildContext context, String message) => showOpsSnack(context, message);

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
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Keep it')),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: Palette.of(context).brick),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(action),
        ),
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

String _fileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

String _fileKind(String name) => switch (labReportContentType(name)) {
      'application/pdf' => 'PDF',
      'image/jpeg' => 'JPG',
      'image/png' => 'PNG',
      _ => 'File',
    };

/// The stored object path is `patient/order/timestamp_name.ext`; show just the readable name.
String _storedFileName(String stored) {
  final last = stored.split('/').last;
  return last.replaceFirst(RegExp(r'^\d{10,}_'), '');
}

/// Staff view of lab orders: list and filters, order detail, results with private-bucket files.
/// On a wide window the detail sits beside the list; on a phone it opens as a sheet.
class LabOpsScreen extends ConsumerStatefulWidget {
  const LabOpsScreen({super.key});

  @override
  ConsumerState<LabOpsScreen> createState() => _LabOpsScreenState();
}

class _LabOpsScreenState extends ConsumerState<LabOpsScreen> {
  final _scroll = ScrollController();
  LabOpsOrder? _selected;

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
    final created = await showOpsSheet<bool>(context, (context) => _NewOrderSheet(patient: patient));
    if (created == true && mounted) {
      await ref.read(labOrdersProvider.notifier).refresh();
    }
  }

  void _openDetail(LabOpsOrder order, {required bool wide}) {
    if (wide) {
      setState(() => _selected = order);
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (context) => _OrderDetail(initial: order),
    );
  }

  Widget _list(LabOrdersState state, LabOrdersNotifier notifier, {required bool wide}) {
    if (state.loading && state.orders.isEmpty) {
      return const Padding(padding: EdgeInsets.all(20), child: SkeletonList(count: 4));
    }
    if (state.error != null && state.orders.isEmpty) {
      return ErrorState(message: _readable(state.error!), onRetry: notifier.refresh);
    }
    if (state.orders.isEmpty) {
      return EmptyState(
        icon: Icons.science_outlined,
        title: state.filter == null ? 'No lab orders yet' : 'No orders with this status',
        subtitle: state.filter == null
            ? 'Orders you create or can access appear here.'
            : 'Choose All to see every order.',
      );
    }
    final theme = Theme.of(context);
    return RefreshIndicator(
      onRefresh: notifier.refresh,
      child: ListView.builder(
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 96),
        itemCount: state.orders.length + 1,
        itemBuilder: (context, index) {
          if (index == state.orders.length) {
            if (state.loadingMore) {
              return const Padding(
                padding: EdgeInsets.all(20),
                child: Center(child: SizedBox(width: 100, child: PulseLine(height: 18, loop: true))),
              );
            }
            if (state.moreError != null) {
              return Padding(
                padding: const EdgeInsets.all(8),
                child: Center(
                  child: TextButton(
                    onPressed: notifier.loadMore,
                    child: const Text('Could not load more. Try again'),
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
          final when = order.scheduledAt;
          return LedgerRow(
            selected: wide && _selected?.order.id == order.id,
            semanticLabel:
                '${item.patientName}, ${order.testName}, ${labOrderStatusLabel(order.status)}',
            onTap: () => _openDetail(item, wide: wide),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (when != null)
                  WhenCell(when: when)
                else
                  SizedBox(
                    width: 72,
                    child: Text('Not set', style: theme.textTheme.bodySmall),
                  ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.patientName,
                        style: theme.textTheme.titleSmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        order.testName,
                        style: theme.textTheme.bodySmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                StatusDotLabel(
                  label: labOrderStatusLabel(order.status),
                  tone: labOrderStatusTone(order.status),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(labOrdersProvider);
    final notifier = ref.read(labOrdersProvider.notifier);
    final p = Palette.of(context);

    final filters = QuietFilters<LabOrderStatus>(
      selected: state.filter,
      onChanged: notifier.setFilter,
      options: [
        (null, 'All'),
        for (final s in LabOrderStatus.values) (s, labOrderStatusLabel(s)),
      ],
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Labs')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _newOrder,
        icon: const Icon(Icons.add),
        label: const Text('New order'),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 840;
          if (!wide) {
            return ResponsiveContent(
              child: Column(children: [filters, Expanded(child: _list(state, notifier, wide: false))]),
            );
          }
          // Keep the open panel in step with edits made to the same order in the list.
          final selected = _selected;
          return Row(
            children: [
              SizedBox(
                width: 400,
                child: Column(
                  children: [filters, Expanded(child: _list(state, notifier, wide: true))],
                ),
              ),
              VerticalDivider(width: 1, color: p.hairline),
              Expanded(
                child: selected == null
                    ? const EmptyState(
                        icon: Icons.science_outlined,
                        title: 'Select an order',
                        subtitle: 'Its status, schedule and results show here.',
                      )
                    : _OrderDetail(
                        key: ValueKey(selected.order.id),
                        initial: selected,
                        embedded: true,
                      ),
              ),
            ],
          );
        },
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
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 4, 20, MediaQuery.of(context).viewInsets.bottom + 20),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(header: true, child: Text('New lab order', style: theme.textTheme.titleLarge)),
                const SizedBox(height: 2),
                Text('For ${widget.patient.displayName}', style: theme.textTheme.bodySmall),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _test,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Test name'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter the test name.' : null,
                ),
                const SizedBox(height: 12),
                OutlinedButton(
                  child: Text(
                    _scheduled == null
                        ? 'Set a scheduled time (optional)'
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
      ),
    );
  }
}

/// Order detail: status, schedule, the one next step, and the results with their files. Shown in
/// a bottom sheet on phones and as the right-hand panel on wide windows.
class _OrderDetail extends ConsumerStatefulWidget {
  final LabOpsOrder initial;
  final bool embedded;
  const _OrderDetail({super.key, required this.initial, this.embedded = false});

  @override
  ConsumerState<_OrderDetail> createState() => _OrderDetailState();
}

class _OrderDetailState extends ConsumerState<_OrderDetail> {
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
    final saved = await showOpsSheet<bool>(
      context,
      (context) => _ResultFormSheet(order: _order, replacing: replacing),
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
      message: 'The result and its attached file will be deleted for good.',
      action: 'Delete result',
    );
    if (!ok || !mounted) return;
    await _guard('Could not delete the result.', () async {
      await ref.read(labOpsServiceProvider).deleteResult(r);
      if (!mounted) return;
      await _loadResults();
    });
  }

  Widget _resultRow(LabResult r) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    final stored = r.resultFileUrl;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(r.resultSummary ?? 'No summary written', style: theme.textTheme.bodyMedium),
          const SizedBox(height: 2),
          Text(
            'Reported ${_dateTimeFormat.format(r.reportedAt.toLocal())}',
            style: tabularStyle(theme.textTheme.bodySmall),
          ),
          const SizedBox(height: 10),
          if (stored != null)
            DecoratedBox(
              decoration: BoxDecoration(
                color: p.sunken,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: p.hairline),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    Icon(Icons.description_outlined, size: 20, color: p.inkMuted),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _storedFileName(stored),
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall,
                          ),
                          Text(_fileKind(_storedFileName(stored)), style: theme.textTheme.bodySmall),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: _busy ? null : () => _openFile(r),
                      child: const Text('Open'),
                    ),
                  ],
                ),
              ),
            ),
          Wrap(
            spacing: 4,
            children: [
              TextButton(
                onPressed: _busy ? null : () => _openResultForm(replacing: r),
                child: Text(stored == null ? 'Attach file' : 'Replace file'),
              ),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: p.brick),
                onPressed: _busy ? null : () => _delete(r),
                child: const Text('Delete result'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final next = nextLabStatus(_order.status);
    final canCancel =
        _order.status != LabOrderStatus.reported && _order.status != LabOrderStatus.cancelled;
    final canAddResult = _order.status != LabOrderStatus.cancelled;

    final list = ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      shrinkWrap: !widget.embedded,
      children: [
        Semantics(header: true, child: Text(_order.testName, style: theme.textTheme.titleLarge)),
        const SizedBox(height: 2),
        Text(_item.patientName, style: theme.textTheme.bodyMedium),
        const SizedBox(height: 10),
        Align(
          alignment: Alignment.centerLeft,
          child: StatusDotLabel(
            label: labOrderStatusLabel(_order.status),
            tone: labOrderStatusTone(_order.status),
          ),
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Overline('Scheduled'),
                  const SizedBox(height: 2),
                  Text(
                    _order.scheduledAt != null
                        ? _dateTimeFormat.format(_order.scheduledAt!.toLocal())
                        : 'Not scheduled',
                    style: tabularStyle(theme.textTheme.bodyMedium),
                  ),
                  Text(
                    'Ordered ${_dateTimeFormat.format(_order.createdAt.toLocal())}',
                    style: tabularStyle(theme.textTheme.bodySmall),
                  ),
                ],
              ),
            ),
            if (_order.status != LabOrderStatus.cancelled)
              TextButton(
                onPressed: _busy ? null : _editSchedule,
                child: const Text('Change time'),
              ),
          ],
        ),
        if (next != null) ...[
          const Divider(height: 32),
          const Overline('Next step'),
          const SizedBox(height: 4),
          Text(
            next == LabOrderStatus.reported
                ? 'Add the result to mark this order reported.'
                : 'Moves this order to ${labOrderStatusLabel(next).toLowerCase()}.',
            style: theme.textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          FilledButton(
            onPressed: _busy
                ? null
                : () => next == LabOrderStatus.reported ? _openResultForm() : _advance(next),
            child: Text(
              next == LabOrderStatus.reported
                  ? 'Add result'
                  : 'Mark ${labOrderStatusLabel(next).toLowerCase()}',
            ),
          ),
        ],
        if (canCancel)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              style: TextButton.styleFrom(foregroundColor: Palette.of(context).brick),
              onPressed: _busy ? null : _cancel,
              child: const Text('Cancel order'),
            ),
          ),
        const SizedBox(height: 20),
        Row(
          children: [
            const Overline('Results'),
            const SizedBox(width: 12),
            Expanded(child: Divider(height: 1, color: Palette.of(context).hairline)),
            if (canAddResult && next != LabOrderStatus.reported)
              TextButton(
                onPressed: _busy ? null : () => _openResultForm(),
                child: const Text('Add result'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (_resultsError != null)
          SizedBox(
            height: 180,
            child: ErrorState(message: _readable(_resultsError!), onRetry: _loadResults),
          )
        else if (_results == null)
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: SizedBox(width: 100, child: PulseLine(height: 18, loop: true))),
          )
        else if (_results!.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text('No results recorded yet.', style: theme.textTheme.bodySmall),
          )
        else
          RuledList(children: [for (final r in _results!) _resultRow(r)]),
      ],
    );

    if (widget.embedded) return list;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.9),
      child: list,
    );
  }
}

/// Add a result (summary and optional file), or, when [replacing] is set, swap the file of an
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

  Widget _dropZone() {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    final file = _file;
    final hasError = _fileError != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          label: file == null ? 'Choose a report file' : 'Replace the chosen file',
          excludeSemantics: true,
          child: InkWell(
            onTap: _picking ? null : _pick,
            borderRadius: BorderRadius.circular(12),
            mouseCursor: SystemMouseCursors.click,
            child: AnimatedContainer(
              duration: Motion.fast,
              curve: Motion.curve,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: file == null ? p.sunken : p.pineSoft.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: hasError ? p.brick : p.inkMuted.withValues(alpha: 0.5)),
              ),
              child: file == null
                  ? Row(
                      children: [
                        Icon(Icons.upload_file_outlined, color: p.inkMuted),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _picking ? 'Reading the file' : 'Choose a report file',
                                style: theme.textTheme.titleSmall,
                              ),
                              Text('PDF, JPG or PNG, up to 10 MB', style: theme.textTheme.bodySmall),
                            ],
                          ),
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        Icon(Icons.description_outlined, color: p.pine),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                file.name,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleSmall,
                              ),
                              Text(
                                '${_fileKind(file.name)}, ${_fileSize(file.bytes.length)}',
                                style: tabularStyle(theme.textTheme.bodySmall),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
        if (file != null)
          Align(
            alignment: Alignment.centerLeft,
            child: Wrap(
              spacing: 4,
              children: [
                TextButton(onPressed: _picking ? null : _pick, child: const Text('Replace')),
                TextButton(
                  style: TextButton.styleFrom(foregroundColor: p.brick),
                  onPressed: () => setState(() {
                    _file = null;
                    _fileError = null;
                  }),
                  child: const Text('Remove'),
                ),
              ],
            ),
          ),
        if (hasError)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(_fileError!, style: theme.textTheme.bodySmall?.copyWith(color: p.brick)),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 4, 20, MediaQuery.of(context).viewInsets.bottom + 20),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(_isReplace ? 'Replace file' : 'Add result', style: theme.textTheme.titleLarge),
              ),
              const SizedBox(height: 2),
              Text(widget.order.testName, style: theme.textTheme.bodySmall),
              const SizedBox(height: 16),
              if (!_isReplace) ...[
                CountedField(
                  controller: _summary,
                  label: 'Result summary',
                  minLines: 3,
                  maxLines: 6,
                ),
                const SizedBox(height: 12),
              ],
              _dropZone(),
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
      ),
    );
  }
}
