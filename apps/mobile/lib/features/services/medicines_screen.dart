import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import 'services_providers.dart';
import 'services_widgets.dart';

class MedicinesScreen extends ConsumerWidget {
  const MedicinesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    return ServicesPage(
      title: 'Medicines',
      // The disclaimer keeps drug information from reading as a prescription or a cure claim.
      preface: Container(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        decoration: BoxDecoration(
          color: p.turmericSoft.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(8),
          border: Border(left: BorderSide(color: p.turmeric, width: 3)),
        ),
        child: Text(
          'For education only. This is not medical advice, a diagnosis or a prescription. '
          'Do not start, stop or change a medicine without asking your doctor or pharmacist.',
          style: theme.textTheme.bodyMedium,
        ),
      ),
      data: ref.watch(medicineInfoProvider),
      onRetry: () => ref.invalidate(medicineInfoProvider),
      emptyTitle: 'No medicine information yet',
      emptySubtitle: 'Information about common medicines will appear here once it is published.',
      builder: (context, medicines) => [
        RuledList(
          children: [
            for (var i = 0; i < medicines.length; i++)
              AnimatedListEntry(
                index: i,
                child: Theme(
                  data: theme.copyWith(dividerColor: p.paper.withValues(alpha: 0)),
                  child: ExpansionTile(
                    tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    expandedAlignment: Alignment.centerLeft,
                    title: Text(medicines[i].name, style: theme.textTheme.titleLarge),
                    subtitle: medicines[i].category != null
                        ? Text(medicines[i].category!, style: theme.textTheme.bodySmall)
                        : null,
                    children: [
                      if (medicines[i].description != null)
                        Text(medicines[i].description!, style: theme.textTheme.bodyMedium),
                      if (medicines[i].recommendations != null) ...[
                        const SizedBox(height: 12),
                        const Overline('Recommendations'),
                        const SizedBox(height: 4),
                        Text(medicines[i].recommendations!, style: theme.textTheme.bodyMedium),
                      ],
                      if (medicines[i].externalLink != null &&
                          webUri(medicines[i].externalLink!) != null) ...[
                        const SizedBox(height: 8),
                        ContactRow(
                          icon: Icons.open_in_new,
                          label: 'More information',
                          value: 'More information',
                          onTap: () => openExternalLink(context, webUri(medicines[i].externalLink!)),
                        ),
                      ],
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
