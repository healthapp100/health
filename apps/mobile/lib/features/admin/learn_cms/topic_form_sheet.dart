import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/service_providers.dart';
import '../../../core/widgets/design_system.dart';
import '../../../core/widgets/state_widgets.dart';
import '../../../models/learn_topic.dart';
import '../care_ops/ops_widgets.dart';
import 'learn_cms_providers.dart';

Future<void> showTopicFormSheet(BuildContext context, WidgetRef ref, {LearnTopic? topic}) {
  return showOpsSheet<void>(context, (context) => _TopicFormSheet(topic: topic));
}

const _iconOptions = [
  ('menu_book_outlined', 'Book', Icons.menu_book_outlined),
  ('bloodtype_outlined', 'Blood', Icons.bloodtype_outlined),
  ('monitor_heart_outlined', 'Heart monitor', Icons.monitor_heart_outlined),
  ('favorite_outline', 'Heart', Icons.favorite_outline),
  ('psychology_outlined', 'Mind', Icons.psychology_outlined),
  ('restaurant_outlined', 'Food', Icons.restaurant_outlined),
  ('fitness_center_outlined', 'Exercise', Icons.fitness_center_outlined),
];

class _TopicFormSheet extends ConsumerStatefulWidget {
  final LearnTopic? topic;
  const _TopicFormSheet({this.topic});

  @override
  ConsumerState<_TopicFormSheet> createState() => _TopicFormSheetState();
}

class _TopicFormSheetState extends ConsumerState<_TopicFormSheet> {
  late final _titleController = TextEditingController(text: widget.topic?.title ?? '');
  late final _slugController = TextEditingController(text: widget.topic?.slug ?? '');
  late final _summaryController = TextEditingController(text: widget.topic?.summary ?? '');
  late String _icon = widget.topic?.icon ?? _iconOptions.first.$1;
  late bool _published = widget.topic?.published ?? true;
  bool _slugEdited = false;

  @override
  void dispose() {
    _titleController.dispose();
    _slugController.dispose();
    _summaryController.dispose();
    super.dispose();
  }

  Future<bool> _save() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      showOpsSnack(context, 'Enter a title for the topic.');
      return false;
    }
    final slug = _slugController.text.trim().isEmpty ? slugify(title) : _slugController.text.trim();
    final service = ref.read(learnContentServiceProvider);
    try {
      final draft = LearnTopic(
        id: widget.topic?.id ?? '',
        slug: slug,
        title: title,
        summary: _summaryController.text.trim().isEmpty ? null : _summaryController.text.trim(),
        icon: _icon,
        coverImageUrl: widget.topic?.coverImageUrl,
        sortOrder: widget.topic?.sortOrder ?? 0,
        published: _published,
        createdBy: widget.topic?.createdBy ?? '',
        createdAt: widget.topic?.createdAt ?? DateTime.now(),
        updatedAt: DateTime.now(),
      );
      if (widget.topic == null) {
        await service.createTopic(draft);
      } else {
        await service.updateTopic(widget.topic!.id, draft);
      }
      return true;
    } catch (e) {
      if (mounted) showOpsSnack(context, 'Could not save the topic. ${humanizeError(e)}');
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.topic != null;
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 4,
          bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(isEditing ? 'Edit topic' : 'Add topic', style: theme.textTheme.titleLarge),
              ),
              FormSection(
                title: 'Content',
                children: [
                  TextField(
                    controller: _titleController,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'Title',
                      hintText: 'Diabetes',
                    ),
                    onChanged: (v) {
                      if (!_slugEdited) _slugController.text = slugify(v);
                    },
                  ),
                  TextField(
                    controller: _slugController,
                    decoration: const InputDecoration(
                      labelText: 'Slug',
                      helperText: 'Lowercase letters and hyphens. Filled in from the title.',
                    ),
                    onChanged: (_) => _slugEdited = true,
                  ),
                  CountedField(
                    controller: _summaryController,
                    label: 'Short summary (optional)',
                    minLines: 2,
                    maxLines: 3,
                    limit: 160,
                  ),
                ],
              ),
              FormSection(
                title: 'Media',
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: _iconOptions.any((o) => o.$1 == _icon) ? _icon : _iconOptions.first.$1,
                    decoration: const InputDecoration(labelText: 'Icon'),
                    items: [
                      for (final (key, label, icon) in _iconOptions)
                        DropdownMenuItem(
                          value: key,
                          child: Row(
                            children: [
                              Icon(icon, size: 20),
                              const SizedBox(width: 10),
                              Text(label),
                            ],
                          ),
                        ),
                    ],
                    onChanged: (v) => setState(() => _icon = v ?? _icon),
                  ),
                ],
              ),
              FormSection(
                title: 'Publishing',
                children: [
                  SwitchRow(
                    title: 'Published',
                    subtitle: 'Patients can see this topic while it is on.',
                    value: _published,
                    onChanged: (v) => setState(() => _published = v),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              AnimatedConfirmButton(
                label: isEditing ? 'Save changes' : 'Add topic',
                successLabel: 'Saved',
                onPressed: _save,
                onSuccessComplete: () {
                  if (mounted) Navigator.of(context).pop();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
