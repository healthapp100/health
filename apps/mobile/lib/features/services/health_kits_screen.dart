import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import 'services_providers.dart';
import 'services_widgets.dart';

class HealthKitsScreen extends ConsumerWidget {
  const HealthKitsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    return ServicesPage(
      title: 'Health kits',
      intro: 'Devices and equipment for checking your health at home.',
      data: ref.watch(healthKitDirectoryProvider),
      onRetry: () => ref.invalidate(healthKitDirectoryProvider),
      emptyTitle: 'No devices listed yet',
      emptySubtitle: 'Recommended devices will appear here once they are added.',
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
                      Text(entries[i].name, style: theme.textTheme.titleLarge),
                      if (entries[i].supplierName != null) ...[
                        const SizedBox(height: 2),
                        Text('From ${entries[i].supplierName}', style: theme.textTheme.bodySmall),
                      ],
                      if (entries[i].description != null) ...[
                        const SizedBox(height: 6),
                        Text(
                          entries[i].description!,
                          style: theme.textTheme.bodyMedium?.copyWith(color: p.inkMuted),
                        ),
                      ],
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 8,
                        children: [
                          if (entries[i].instructions != null)
                            TextButton(
                              onPressed: () =>
                                  _showInstructions(context, entries[i].name, entries[i].instructions!),
                              child: const Text('How to use'),
                            ),
                          if (entries[i].purchaseLink != null && webUri(entries[i].purchaseLink!) != null)
                            TextButton(
                              onPressed: () => openExternalLink(
                                context,
                                webUri(entries[i].purchaseLink!),
                                failure: 'Could not open the store link.',
                              ),
                              child: const Text('View in store'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  void _showInstructions(BuildContext context, String name, String text) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(name),
        content: SingleChildScrollView(child: Text(text)),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close')),
        ],
      ),
    );
  }
}
