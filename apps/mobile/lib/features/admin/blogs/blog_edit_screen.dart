import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/providers/service_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/responsive.dart';
import '../../../core/widgets/state_widgets.dart';
import '../../../models/content.dart';
import '../care_ops/ops_widgets.dart';
import '../learn_cms/learn_cms_providers.dart' show slugify;

/// Create or edit form for a blog, article or news row. The content type is fixed at creation
/// (it matches the tab the admin tapped Write new from); changing what something is after the
/// fact is not a typical edit, so it is not an editable field here.
class BlogEditScreen extends ConsumerStatefulWidget {
  final String contentType;
  final HealthArticle? article;
  const BlogEditScreen({super.key, required this.contentType, this.article});

  @override
  ConsumerState<BlogEditScreen> createState() => _BlogEditScreenState();
}

class _BlogEditScreenState extends ConsumerState<BlogEditScreen> with SingleTickerProviderStateMixin {
  late final _titleController = TextEditingController(text: widget.article?.title ?? '');
  late final _slugController = TextEditingController(text: widget.article?.slug ?? '');
  late final _categoryController = TextEditingController(text: widget.article?.category ?? '');
  late final _summaryController = TextEditingController(text: widget.article?.summary ?? '');
  late final _bodyController = TextEditingController(text: widget.article?.bodyMarkdown ?? '');
  late final _coverImageController =
      TextEditingController(text: widget.article?.coverImageUrl ?? '');
  late final _tagsController = TextEditingController(text: (widget.article?.tags ?? []).join(', '));
  late final _externalLinkController =
      TextEditingController(text: widget.article?.externalLink ?? '');
  late final _youtubeController = TextEditingController(text: widget.article?.youtubeUrl ?? '');

  late bool _featured = widget.article?.featured ?? false;
  late DateTime? _publishedAt = widget.article?.publishedAt;
  bool _slugEdited = false;
  bool _isSaving = false;
  bool _dirty = false;
  late final TabController _tabController;

  late final List<TextEditingController> _controllers = [
    _titleController,
    _slugController,
    _categoryController,
    _summaryController,
    _bodyController,
    _coverImageController,
    _tagsController,
    _externalLinkController,
    _youtubeController,
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    for (final c in _controllers) {
      c.addListener(_onChanged);
    }
  }

  void _onChanged() {
    if (mounted) setState(() => _dirty = true);
  }

  @override
  void dispose() {
    _tabController.dispose();
    for (final c in _controllers) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickPublishDateTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _publishedAt ?? now,
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null) return;
    if (!mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_publishedAt ?? now),
    );
    if (time == null) return;
    setState(() {
      _dirty = true;
      _publishedAt = DateTime(date.year, date.month, date.day, time.hour, time.minute);
    });
  }

  Future<void> _save() async {
    final title = _titleController.text.trim();
    final category = _categoryController.text.trim();
    final body = _bodyController.text.trim();
    if (title.isEmpty || category.isEmpty || body.isEmpty) {
      showOpsSnack(context, 'A title, a category and some content are required.');
      return;
    }
    setState(() => _isSaving = true);
    final slug =
        _slugController.text.trim().isEmpty ? slugify(title) : _slugController.text.trim();
    try {
      final draft = HealthArticle(
        id: widget.article?.id ?? '',
        slug: slug,
        title: title,
        category: category,
        contentType: widget.contentType,
        bodyMarkdown: body,
        summary: _summaryController.text.trim().isEmpty ? null : _summaryController.text.trim(),
        coverImageUrl:
            _coverImageController.text.trim().isEmpty ? null : _coverImageController.text.trim(),
        publishedAt: _publishedAt,
        featured: _featured,
        tags: _tagsController.text
            .split(',')
            .map((t) => t.trim())
            .where((t) => t.isNotEmpty)
            .toList(),
        externalLink:
            _externalLinkController.text.trim().isEmpty ? null : _externalLinkController.text.trim(),
        youtubeUrl: _youtubeController.text.trim().isEmpty ? null : _youtubeController.text.trim(),
      );
      final service = ref.read(contentServiceProvider);
      if (widget.article == null) {
        await service.createArticle(draft);
      } else {
        await service.updateArticle(widget.article!.id, draft);
      }
      if (mounted) {
        setState(() => _dirty = false);
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) showOpsSnack(context, 'Could not save. ${humanizeError(e)}');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  String get _typeLabel => switch (widget.contentType) {
        'blog' => 'blog',
        'news' => 'news item',
        _ => 'article',
      };

  String get _publishStatus {
    final at = _publishedAt;
    if (at == null) return 'Draft. Patients cannot see it yet.';
    final label = DateFormat('d MMM yyyy, h:mm a').format(at);
    return at.isAfter(DateTime.now()) ? 'Goes live on $label.' : 'Published on $label.';
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.article != null;
    return UnsavedChangesGuard(
      dirty: _dirty && !_isSaving,
      child: Scaffold(
        appBar: AppBar(
          title: Text(isEditing ? 'Edit $_typeLabel' : 'New $_typeLabel'),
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
          status: _dirty ? 'You have unsaved changes.' : _publishStatus,
          label: isEditing ? 'Save changes' : 'Save $_typeLabel',
          busy: _isSaving,
          onSave: _save,
        ),
      ),
    );
  }

  Widget _buildEditTab() {
    final theme = Theme.of(context);
    final p = Palette.of(context);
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
                decoration: const InputDecoration(labelText: 'Title'),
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
                label: 'Short summary',
                minLines: 2,
                maxLines: 3,
                limit: 200,
              ),
              CountedField(
                controller: _bodyController,
                label: 'Body (markdown)',
                minLines: 12,
                maxLines: 28,
              ),
            ],
          ),
          FormSection(
            title: 'Details',
            children: [
              TextField(
                controller: _categoryController,
                decoration: const InputDecoration(labelText: 'Category', hintText: 'Diabetes, Nutrition'),
              ),
              TextField(
                controller: _tagsController,
                decoration: const InputDecoration(
                  labelText: 'Tags',
                  helperText: 'Separate tags with commas.',
                ),
              ),
            ],
          ),
          FormSection(
            title: 'Media',
            children: [
              TextField(
                controller: _coverImageController,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(labelText: 'Cover image link'),
              ),
              TextField(
                controller: _youtubeController,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(labelText: 'YouTube link (optional)'),
              ),
              TextField(
                controller: _externalLinkController,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(labelText: 'External link (optional)'),
              ),
            ],
          ),
          FormSection(
            title: 'Publishing',
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Publish date and time', style: theme.textTheme.titleSmall),
                        const SizedBox(height: 2),
                        Text(
                          _publishedAt == null
                              ? 'Not set. This stays a draft.'
                              : DateFormat('d MMM yyyy, h:mm a').format(_publishedAt!),
                          style: tabularStyle(theme.textTheme.bodySmall),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: _pickPublishDateTime,
                    child: Text(_publishedAt == null ? 'Set' : 'Change'),
                  ),
                  if (_publishedAt != null)
                    TextButton(
                      style: TextButton.styleFrom(foregroundColor: p.brick),
                      onPressed: () => setState(() {
                        _dirty = true;
                        _publishedAt = null;
                      }),
                      child: const Text('Unpublish'),
                    ),
                ],
              ),
              SwitchRow(
                title: 'Featured',
                subtitle: 'Shown in the highlighted strip at the top.',
                value: _featured,
                onChanged: (v) => setState(() {
                  _featured = v;
                  _dirty = true;
                }),
              ),
            ],
          ),
        ],
      ),
    );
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
