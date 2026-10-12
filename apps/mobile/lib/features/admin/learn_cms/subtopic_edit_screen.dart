import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/service_providers.dart';
import '../../../core/widgets/responsive.dart';
import '../../../core/widgets/state_widgets.dart';
import '../../../models/learn_topic.dart';
import '../care_ops/ops_widgets.dart';
import 'learn_cms_providers.dart';

/// Full editor for one subtopic (a content page such as Definition or Diet under a topic). It is
/// a full screen rather than a sheet because the content fields (markdown body, image and PDF
/// lists, links, video, references) need more room than a sheet gives. The body is plain
/// markdown; the preview tab renders exactly what a patient will see.
class SubtopicEditScreen extends ConsumerStatefulWidget {
  final String topicId;
  final LearnSubtopic? subtopic;
  const SubtopicEditScreen({super.key, required this.topicId, this.subtopic});

  @override
  ConsumerState<SubtopicEditScreen> createState() => _SubtopicEditScreenState();
}

class _SubtopicEditScreenState extends ConsumerState<SubtopicEditScreen>
    with SingleTickerProviderStateMixin {
  late final _titleController = TextEditingController(text: widget.subtopic?.title ?? '');
  late final _slugController = TextEditingController(text: widget.subtopic?.slug ?? '');
  late final _bodyController = TextEditingController(text: widget.subtopic?.bodyMarkdown ?? '');
  late final _youtubeController = TextEditingController(text: widget.subtopic?.youtubeUrl ?? '');
  late final _referencesController =
      TextEditingController(text: widget.subtopic?.referencesText ?? '');
  late bool _published = widget.subtopic?.published ?? true;
  bool _slugEdited = false;
  bool _isSaving = false;
  bool _dirty = false;
  late final TabController _tabController;

  late final List<TextEditingController> _imageControllers = (widget.subtopic?.imageUrls ?? [])
      .map((u) => TextEditingController(text: u))
      .toList();
  late final List<TextEditingController> _pdfControllers = (widget.subtopic?.pdfUrls ?? [])
      .map((u) => TextEditingController(text: u))
      .toList();
  late final List<(TextEditingController, TextEditingController)> _linkControllers =
      (widget.subtopic?.externalLinks ?? [])
          .map((l) => (TextEditingController(text: l.label), TextEditingController(text: l.url)))
          .toList();

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    // Rebuilds the preview as the admin types, since both tabs stay alive.
    for (final c in [
      _titleController,
      _slugController,
      _bodyController,
      _youtubeController,
      _referencesController,
      ..._imageControllers,
      ..._pdfControllers,
      for (final (a, b) in _linkControllers) ...[a, b],
    ]) {
      c.addListener(_onContentChanged);
    }
  }

  TextEditingController _newController() {
    final c = TextEditingController()..addListener(_onContentChanged);
    return c;
  }

  void _onContentChanged() {
    if (!mounted) return;
    setState(() => _dirty = true);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _titleController.dispose();
    _slugController.dispose();
    _bodyController.dispose();
    _youtubeController.dispose();
    _referencesController.dispose();
    for (final c in _imageControllers) {
      c.dispose();
    }
    for (final c in _pdfControllers) {
      c.dispose();
    }
    for (final (a, b) in _linkControllers) {
      a.dispose();
      b.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      showOpsSnack(context, 'Enter a title before saving.');
      return;
    }
    setState(() => _isSaving = true);
    final slug =
        _slugController.text.trim().isEmpty ? slugify(title) : _slugController.text.trim();
    try {
      final draft = LearnSubtopic(
        id: widget.subtopic?.id ?? '',
        topicId: widget.topicId,
        slug: slug,
        title: title,
        sortOrder: widget.subtopic?.sortOrder ?? 0,
        published: _published,
        bodyMarkdown: _bodyController.text.trim().isEmpty ? null : _bodyController.text.trim(),
        imageUrls: _imageControllers.map((c) => c.text.trim()).where((s) => s.isNotEmpty).toList(),
        pdfUrls: _pdfControllers.map((c) => c.text.trim()).where((s) => s.isNotEmpty).toList(),
        externalLinks: _linkControllers
            .where((pair) => pair.$1.text.trim().isNotEmpty && pair.$2.text.trim().isNotEmpty)
            .map((pair) => ExternalLink(label: pair.$1.text.trim(), url: pair.$2.text.trim()))
            .toList(),
        youtubeUrl: _youtubeController.text.trim().isEmpty ? null : _youtubeController.text.trim(),
        referencesText:
            _referencesController.text.trim().isEmpty ? null : _referencesController.text.trim(),
        createdBy: widget.subtopic?.createdBy ?? '',
        createdAt: widget.subtopic?.createdAt ?? DateTime.now(),
        updatedAt: DateTime.now(),
      );
      final service = ref.read(learnContentServiceProvider);
      if (widget.subtopic == null) {
        await service.createSubtopic(draft);
      } else {
        await service.updateSubtopic(widget.subtopic!.id, draft);
      }
      if (mounted) {
        setState(() => _dirty = false);
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) showOpsSnack(context, 'Could not save the page. ${humanizeError(e)}');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.subtopic != null;
    return UnsavedChangesGuard(
      dirty: _dirty && !_isSaving,
      child: Scaffold(
        appBar: AppBar(
          title: Text(isEditing ? 'Edit subtopic' : 'Add subtopic'),
          bottom: TabBar(
            controller: _tabController,
            tabs: const [Tab(text: 'Edit'), Tab(text: 'Preview')],
          ),
        ),
        body: TabBarView(
          controller: _tabController,
          children: [_buildEditTab(), _buildPreviewTab()],
        ),
        bottomNavigationBar: StickySaveBar(
          status: _dirty ? 'You have unsaved changes.' : 'No changes yet.',
          label: isEditing ? 'Save changes' : 'Save subtopic',
          busy: _isSaving,
          onSave: _save,
        ),
      ),
    );
  }

  Widget _buildEditTab() {
    return ResponsiveContent(
      maxWidth: 760,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
        children: [
          FormSection(
            title: 'Content',
            children: [
              TextField(
                controller: _titleController,
                decoration: const InputDecoration(
                  labelText: 'Title',
                  hintText: 'Definition, Causes, Diet',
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
                controller: _bodyController,
                label: 'Body (markdown)',
                hint: '# Heading\n\nBody text, **bold**, - bullet lists, [link](https://...)',
                minLines: 10,
                maxLines: 24,
              ),
              CountedField(
                controller: _referencesController,
                label: 'References (optional)',
                minLines: 2,
                maxLines: 6,
              ),
            ],
          ),
          FormSection(
            title: 'Media',
            hint: 'Paste links to files that are already hosted.',
            children: [
              ..._buildUrlListEditor(_imageControllers, 'Image link'),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(() {
                    _dirty = true;
                    _imageControllers.add(_newController());
                  }),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add image link'),
                ),
              ),
              ..._buildUrlListEditor(_pdfControllers, 'PDF link'),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(() {
                    _dirty = true;
                    _pdfControllers.add(_newController());
                  }),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add PDF link'),
                ),
              ),
              TextField(
                controller: _youtubeController,
                decoration: const InputDecoration(labelText: 'YouTube link (optional)'),
              ),
            ],
          ),
          FormSection(
            title: 'Links',
            children: [
              ..._buildLinkListEditor(),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(() {
                    _dirty = true;
                    _linkControllers.add((_newController(), _newController()));
                  }),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add external link'),
                ),
              ),
            ],
          ),
          FormSection(
            title: 'Publishing',
            children: [
              SwitchRow(
                title: 'Published',
                subtitle: 'Patients can read this page while it is on.',
                value: _published,
                onChanged: (v) => setState(() {
                  _published = v;
                  _dirty = true;
                }),
              ),
            ],
          ),
        ],
      ),
    );
  }

  List<Widget> _buildUrlListEditor(List<TextEditingController> controllers, String label) {
    return List.generate(controllers.length, (i) {
      return Row(
        children: [
          Expanded(
            child: TextField(
              controller: controllers[i],
              keyboardType: TextInputType.url,
              decoration: InputDecoration(labelText: '$label ${i + 1}'),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 20),
            tooltip: 'Remove $label ${i + 1}',
            onPressed: () => setState(() {
              _dirty = true;
              controllers.removeAt(i).dispose();
            }),
          ),
        ],
      );
    });
  }

  List<Widget> _buildLinkListEditor() {
    return List.generate(_linkControllers.length, (i) {
      final (labelController, urlController) = _linkControllers[i];
      return Row(
        children: [
          Expanded(
            flex: 2,
            child: TextField(
              controller: labelController,
              decoration: const InputDecoration(labelText: 'Label'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: TextField(
              controller: urlController,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(labelText: 'Link'),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 20),
            tooltip: 'Remove link ${i + 1}',
            onPressed: () => setState(() {
              _dirty = true;
              final removed = _linkControllers.removeAt(i);
              removed.$1.dispose();
              removed.$2.dispose();
            }),
          ),
        ],
      );
    });
  }

  Widget _buildPreviewTab() {
    final body = _bodyController.text.trim();
    final theme = Theme.of(context);
    return ResponsiveContent(
      maxWidth: 760,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            _titleController.text.trim().isEmpty ? 'Untitled' : _titleController.text.trim(),
            style: theme.textTheme.headlineMedium,
          ),
          const SizedBox(height: 16),
          if (body.isNotEmpty)
            MarkdownBody(data: body)
          else
            Text('Nothing to preview yet. Write the body on the Edit tab.', style: theme.textTheme.bodyMedium),
        ],
      ),
    );
  }
}
