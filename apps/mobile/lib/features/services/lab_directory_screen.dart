import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import 'services_providers.dart';
import 'services_widgets.dart';

class LabDirectoryScreen extends ConsumerWidget {
  const LabDirectoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    return ServicesPage(
      title: 'Lab test support',
      intro: 'Clinics and diagnostic centres you can contact for tests.',
      data: ref.watch(labDirectoryProvider),
      onRetry: () => ref.invalidate(labDirectoryProvider),
      emptyTitle: 'No labs listed yet',
      emptySubtitle: 'Clinics and centres will appear here once they are added.',
      builder: (context, entries) => [
        RuledList(
          children: [
            for (var i = 0; i < entries.length; i++)
              AnimatedListEntry(
                index: i,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Overline(entries[i].kind == 'clinic' ? 'Clinic' : 'Diagnostic centre'),
                      const SizedBox(height: 4),
                      Text(entries[i].name, style: theme.textTheme.titleLarge),
                      if (entries[i].doctorName != null) ...[
                        const SizedBox(height: 2),
                        Text('Dr. ${entries[i].doctorName}', style: theme.textTheme.bodyMedium),
                      ],
                      if (entries[i].services != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          entries[i].services!,
                          style: theme.textTheme.bodyMedium?.copyWith(color: p.inkMuted),
                        ),
                      ],
                      if (entries[i].timings != null) ...[
                        const SizedBox(height: 6),
                        Text('Hours: ${entries[i].timings}', style: theme.textTheme.bodySmall),
                      ],
                      if (entries[i].address != null) ...[
                        const SizedBox(height: 2),
                        Text(entries[i].address!, style: theme.textTheme.bodySmall),
                      ],
                      const SizedBox(height: 8),
                      if (entries[i].contactPhone != null && telUri(entries[i].contactPhone!) != null)
                        ContactRow(
                          icon: Icons.call_outlined,
                          label: 'Call',
                          value: entries[i].contactPhone!,
                          onTap: () => openExternalLink(
                            context,
                            telUri(entries[i].contactPhone!),
                            schemes: const {'tel'},
                            failure: 'Could not start the call.',
                          ),
                        ),
                      if (entries[i].contactEmail != null && mailtoUri(entries[i].contactEmail!) != null)
                        ContactRow(
                          icon: Icons.mail_outline,
                          label: 'Email',
                          value: entries[i].contactEmail!,
                          onTap: () => openExternalLink(
                            context,
                            mailtoUri(entries[i].contactEmail!),
                            schemes: const {'mailto'},
                            failure: 'Could not open your email app.',
                          ),
                        ),
                      if (entries[i].externalLink != null && webUri(entries[i].externalLink!) != null)
                        ContactRow(
                          icon: Icons.open_in_new,
                          label: 'Website',
                          value: 'Visit website',
                          onTap: () => openExternalLink(context, webUri(entries[i].externalLink!)),
                        ),
                      const SizedBox(height: 4),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
