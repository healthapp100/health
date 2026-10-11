import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/connectivity_provider.dart';
import '../theme/app_theme.dart';

/// A slim, non-blocking banner shown app-wide when the device has no network path. Screens keep
/// showing their last-synced AsyncValue data underneath (Riverpod holds the last value while a
/// stream/future is between emissions) — this banner is what tells the patient *why* nothing new
/// is arriving, instead of the generic ErrorState every screen would otherwise show identically
/// for both "you're offline" and "the server is down".
class OfflineBanner extends ConsumerWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isOffline = ref.watch(isOfflineProvider).valueOrNull ?? false;

    final p = Palette.of(context);
    return AnimatedSize(
      duration: Motion.base,
      curve: Motion.curve,
      alignment: Alignment.topCenter,
      child: isOffline
          ? Semantics(
              liveRegion: true,
              child: Material(
                color: p.turmericSoft,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 9),
                    child: Row(
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(color: p.turmeric, shape: BoxShape.circle),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'You are offline. Showing what was last saved.',
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: p.ink),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
          : const SizedBox.shrink(),
    );
  }
}
