import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../../core/widgets/design_system.dart';
import 'services_providers.dart';
import 'services_widgets.dart';

/// Playback is external (url_launcher opens the YouTube/Drive link) rather than an embedded
/// player: this app has no video-player/WebView dependency, and adding one risks breaking the
/// Flutter Web build.
class DailyVideosScreen extends ConsumerWidget {
  const DailyVideosScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    return ServicesPage(
      title: 'Daily videos',
      intro: 'Short videos from your care team. Each one stays up for a limited time.',
      data: ref.watch(visibleDailyVideosProvider),
      onRetry: () => ref.invalidate(visibleDailyVideosProvider),
      emptyTitle: 'No videos right now',
      emptySubtitle: 'New videos appear here when your care team publishes them.',
      builder: (context, videos) => [
        RuledList(
          children: [
            for (var i = 0; i < videos.length; i++)
              AnimatedListEntry(
                index: i,
                child: InkWell(
                  hoverColor: p.pine.withValues(alpha: 0.05),
                  onTap: () => openExternalLink(
                    context,
                    webUri(videos[i].videoUrl),
                    failure: 'Could not open the video.',
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(videos[i].title, style: theme.textTheme.titleLarge),
                              if (videos[i].description != null) ...[
                                const SizedBox(height: 4),
                                Text(
                                  videos[i].description!,
                                  style: theme.textTheme.bodyMedium?.copyWith(color: p.inkMuted),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text('Watch', style: theme.textTheme.labelLarge?.copyWith(color: p.pine)),
                        const SizedBox(width: 4),
                        Icon(Icons.open_in_new, size: 16, color: p.pine),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
