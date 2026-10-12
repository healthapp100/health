import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import 'services_providers.dart';
import 'services_widgets.dart';

class MonitoringMessagesScreen extends ConsumerWidget {
  const MonitoringMessagesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    return ServicesPage(
      title: 'Daily monitoring',
      intro: 'Updates and advice from your care team. This is wellness guidance, not a diagnosis.',
      data: ref.watch(ownMonitoringMessagesProvider),
      onRetry: () => ref.invalidate(ownMonitoringMessagesProvider),
      emptyTitle: 'No messages yet',
      emptySubtitle: 'Updates from your care team will appear here.',
      builder: (context, messages) => [
        RuledList(
          children: [
            for (var i = 0; i < messages.length; i++)
              AnimatedListEntry(
                index: i,
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Overline(
                        '${DateFormat('d MMM').format(messages[i].createdAt)}'
                        ' · ${messages[i].isBroadcast ? 'To everyone' : 'For you'}',
                      ),
                      const SizedBox(height: 6),
                      Text(messages[i].title, style: theme.textTheme.titleLarge),
                      const SizedBox(height: 4),
                      Text(
                        messages[i].body,
                        style: theme.textTheme.bodyMedium?.copyWith(color: p.ink),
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
}
