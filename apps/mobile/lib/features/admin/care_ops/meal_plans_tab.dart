import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/design_system.dart';
import '../../profile/profile_providers.dart';
import '../shared/patient_picker.dart';
import 'care_ops_logic.dart';
import 'care_ops_models.dart';
import 'care_ops_providers.dart';
import 'care_ops_widgets.dart';
import 'ops_widgets.dart';

final _dayFormat = DateFormat('EEE, d MMM y');

const _rlsMessage = 'You can only write plans for patients you are assigned to. '
    'Ask an admin to schedule a check-in with them first.';

Future<void> _refresh(BuildContext context, WidgetRef ref) async {
  try {
    await ref.read(careMealPlansProvider.notifier).refresh();
  } catch (e) {
    if (context.mounted) showCareError(context, e);
  }
}

class MealPlansTab extends ConsumerWidget {
  const MealPlansTab({super.key});

  Future<void> _openForm(BuildContext context, WidgetRef ref, {MealPlanRow? existing}) async {
    final saved = await showOpsSheet<bool>(context, (_) => _MealPlanSheet(existing: existing));
    if (saved == true && context.mounted) await _refresh(context, ref);
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, MealPlanRow row) async {
    final ok = await confirmCareAction(
      context,
      title: 'Delete meal plan?',
      message: "${row.patientLabel}'s plan for ${_dayFormat.format(row.plan.planDate)} will be "
          'deleted for good. This cannot be undone.',
      confirmLabel: 'Delete plan',
    );
    if (!ok || !context.mounted) return;
    try {
      await ref.read(careOpsServiceProvider).deleteMealPlan(row.plan.id);
      if (!context.mounted) return;
      showCareMessage(context, 'Meal plan deleted.');
      await _refresh(context, ref);
    } catch (e) {
      if (context.mounted) showCareError(context, e, rlsMessage: 'You can only delete plans you wrote.');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = ref.watch(careMealPlansProvider);
    final notifier = ref.read(careMealPlansProvider.notifier);
    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('New meal plan'),
      ),
      body: PagedListBody<MealPlanRow>(
        value: value,
        onRefresh: notifier.refresh,
        onLoadMore: notifier.loadMore,
        emptyIcon: Icons.restaurant_menu_outlined,
        emptyTitle: 'No meal plans yet',
        emptySubtitle: 'Plans you write for your patients appear here.',
        itemBuilder: (context, row, index) {
          final p = row.plan;
          final theme = Theme.of(context);
          final meals = [
            if ((p.breakfast ?? '').isNotEmpty) 'Breakfast: ${p.breakfast}',
            if ((p.lunch ?? '').isNotEmpty) 'Lunch: ${p.lunch}',
            if ((p.dinner ?? '').isNotEmpty) 'Dinner: ${p.dinner}',
          ];
          return LedgerRow(
            padding: const EdgeInsets.fromLTRB(20, 12, 8, 12),
            semanticLabel: '${row.patientLabel}, ${_dayFormat.format(p.planDate)}',
            onTap: () => _openForm(context, ref, existing: row),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(row.patientLabel, style: theme.textTheme.titleSmall),
                      const SizedBox(height: 2),
                      Text(
                        _dayFormat.format(p.planDate),
                        style: tabularStyle(theme.textTheme.bodySmall),
                      ),
                      for (final line in meals)
                        Text(
                          line,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Delete plan',
                  icon: Icon(Icons.delete_outline, color: Palette.of(context).inkMuted),
                  onPressed: () => _delete(context, ref, row),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _MealPlanSheet extends ConsumerStatefulWidget {
  final MealPlanRow? existing;
  const _MealPlanSheet({this.existing});

  @override
  ConsumerState<_MealPlanSheet> createState() => _MealPlanSheetState();
}

class _MealPlanSheetState extends ConsumerState<_MealPlanSheet> {
  late final TextEditingController _breakfast;
  late final TextEditingController _lunch;
  late final TextEditingController _dinner;
  late final TextEditingController _notes;
  PatientSummary? _patient;
  late DateTime _date;

  bool get _editing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final p = widget.existing?.plan;
    _breakfast = TextEditingController(text: p?.breakfast ?? '');
    _lunch = TextEditingController(text: p?.lunch ?? '');
    _dinner = TextEditingController(text: p?.dinner ?? '');
    _notes = TextEditingController(text: p?.notes ?? '');
    final now = DateTime.now();
    _date = p?.planDate ?? DateTime(now.year, now.month, now.day);
  }

  @override
  void dispose() {
    _breakfast.dispose();
    _lunch.dispose();
    _dinner.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<bool> _submit() async {
    final patientId = widget.existing?.plan.patientId ?? _patient?.id;
    final me = ref.read(ownProfileProvider).valueOrNull;
    if (patientId == null) {
      showCareMessage(context, 'Choose a patient.');
      return false;
    }
    if (me == null) {
      showCareMessage(context, 'Your profile has not loaded yet. Try again in a moment.');
      return false;
    }
    final texts = [_breakfast.text, _lunch.text, _dinner.text, _notes.text];
    if (texts.every((t) => t.trim().isEmpty)) {
      showCareMessage(context, 'Add at least one meal or a note.');
      return false;
    }
    try {
      await ref.read(careOpsServiceProvider).upsertMealPlan(
            patientId: patientId,
            createdBy: me.id,
            planDate: _date,
            breakfast: blankToNull(_breakfast.text),
            lunch: blankToNull(_lunch.text),
            dinner: blankToNull(_dinner.text),
            notes: blankToNull(_notes.text),
          );
      return true;
    } catch (e) {
      if (mounted) showCareError(context, e, rlsMessage: _rlsMessage);
      return false;
    }
  }

  Widget _mealField(TextEditingController controller, String label) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: TextField(
          controller: controller,
          minLines: 1,
          maxLines: 4,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: label),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return CareSheetFrame(
      title: _editing ? 'Edit meal plan' : 'New meal plan',
      children: [
        PickerField(
          icon: Icons.person_outline,
          label: 'Patient',
          value: widget.existing?.patientLabel ?? _patient?.displayName,
          onTap: _editing
              ? null
              : () async {
                  final picked = await showPatientPicker(context);
                  if (picked != null && mounted) setState(() => _patient = picked);
                },
        ),
        const SizedBox(height: 12),
        PickerField(
          icon: Icons.calendar_today_outlined,
          label: 'Date',
          value: _dayFormat.format(_date),
          onTap: _editing
              ? null
              : () async {
                  final now = DateTime.now();
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: _date,
                    firstDate: DateTime(now.year - 1),
                    lastDate: DateTime(now.year + 1, 12, 31),
                  );
                  if (picked != null && mounted) setState(() => _date = picked);
                },
        ),
        const SizedBox(height: 4),
        if (!_editing)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'One plan per patient per day. Saving again for the same day replaces it.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          )
        else
          const SizedBox(height: 8),
        _mealField(_breakfast, 'Breakfast'),
        _mealField(_lunch, 'Lunch'),
        _mealField(_dinner, 'Dinner'),
        _mealField(_notes, 'Notes'),
        AnimatedConfirmButton(
          label: _editing ? 'Save changes' : 'Save plan',
          successLabel: 'Saved',
          onPressed: _submit,
          onSuccessComplete: () {
            if (mounted) Navigator.of(context).pop(true);
          },
        ),
      ],
    );
  }
}
