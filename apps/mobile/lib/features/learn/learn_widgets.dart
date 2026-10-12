import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';

import '../../core/theme/app_theme.dart';

/// Widest a line of reading text should run. Learn is editorial, so everything is held to it.
const double kReadingWidth = 680;

/// "mental_health" becomes "Mental health".
String categoryLabel(String raw) {
  final spaced = raw.replaceAll('_', ' ');
  if (spaced.isEmpty) return spaced;
  return spaced[0].toUpperCase() + spaced.substring(1);
}

/// Markdown styled from the theme: serif headings, roomy grotesque body, hairline rules.
MarkdownStyleSheet readingStyleSheet(BuildContext context) {
  final theme = Theme.of(context);
  final p = Palette.of(context);
  final body = theme.textTheme.bodyLarge?.copyWith(height: 1.7);
  return MarkdownStyleSheet(
    p: body,
    pPadding: const EdgeInsets.only(bottom: 4),
    h1: theme.textTheme.headlineMedium,
    h2: theme.textTheme.headlineSmall,
    h3: theme.textTheme.titleLarge,
    h4: theme.textTheme.titleMedium,
    h1Padding: const EdgeInsets.only(top: 20),
    h2Padding: const EdgeInsets.only(top: 20),
    h3Padding: const EdgeInsets.only(top: 16),
    listBullet: body,
    listIndent: 20,
    strong: body?.copyWith(fontWeight: FontWeight.w700),
    em: body?.copyWith(fontStyle: FontStyle.italic),
    a: body?.copyWith(color: p.pine, decoration: TextDecoration.underline),
    blockquote: body?.copyWith(color: p.inkMuted),
    blockquotePadding: const EdgeInsets.fromLTRB(16, 4, 8, 4),
    blockquoteDecoration: BoxDecoration(
      border: Border(left: BorderSide(color: p.turmeric, width: 2)),
    ),
    code: theme.textTheme.bodyMedium?.copyWith(
      fontFamily: 'monospace',
      backgroundColor: p.sunken,
    ),
    codeblockDecoration: BoxDecoration(color: p.sunken, borderRadius: BorderRadius.circular(8)),
    horizontalRuleDecoration: BoxDecoration(
      border: Border(top: BorderSide(color: p.hairline)),
    ),
    tableBorder: TableBorder.all(color: p.hairline),
    tableHead: theme.textTheme.titleSmall,
    tableBody: theme.textTheme.bodyMedium,
  );
}

/// The educational disclaimer, as a quiet note at the foot of a page. Always present on content.
class LearnDisclaimer extends StatelessWidget {
  const LearnDisclaimer({super.key});

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      margin: const EdgeInsets.only(top: 40),
      padding: const EdgeInsets.only(top: 16),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: p.hairline))),
      child: Text(
        'This content is educational only and is not a substitute for professional '
        'medical advice, diagnosis, or treatment. Consult a doctor for guidance '
        'specific to you.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    );
  }
}

/// One entry in a typographic index: serif title, optional muted line beneath, a hairline under.
class IndexRow extends StatelessWidget {
  final String title;
  final String? summary;
  final String? leadingNumber;
  final VoidCallback onTap;
  const IndexRow({
    super.key,
    required this.title,
    required this.onTap,
    this.summary,
    this.leadingNumber,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        mouseCursor: SystemMouseCursors.click,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 4),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: p.hairline))),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (leadingNumber != null)
                SizedBox(
                  width: 40,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(leadingNumber!, style: theme.textTheme.labelMedium?.copyWith(color: p.inkMuted)),
                  ),
                ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleLarge),
                    if (summary != null && summary!.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        summary!,
                        style: theme.textTheme.bodyMedium?.copyWith(color: p.inkMuted),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Icon(Icons.arrow_forward, size: 18, color: p.inkMuted),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Small typographic date block: day in the serif, month and weekday as an overline.
class DateBlock extends StatelessWidget {
  final DateTime date;
  const DateBlock({super.key, required this.date});

  static const _months = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    return ExcludeSemantics(
      child: SizedBox(
        width: 52,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _months[date.month - 1],
              style: theme.textTheme.labelSmall?.copyWith(letterSpacing: 1.3, color: p.inkMuted),
            ),
            Text('${date.day}', style: theme.textTheme.displaySmall),
          ],
        ),
      ),
    );
  }
}
