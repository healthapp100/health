import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'design_system.dart';

/// Turns any thrown object (or its `toString()`) into one calm sentence. Raw exception text such
/// as "PostgrestException(message: ..., code: 42501)" is never shown to a person.
String humanizeError(Object? error) {
  final text = '$error';
  final lower = text.toLowerCase();
  if (lower.contains('socketexception') ||
      lower.contains('clientexception') ||
      lower.contains('failed host lookup') ||
      lower.contains('network is unreachable') ||
      lower.contains('timeout')) {
    return 'No connection right now. Check your internet and try again.';
  }
  if (lower.contains('42501') || lower.contains('row-level security') || lower.contains('permission')) {
    return 'You do not have access to this.';
  }
  if (lower.contains('jwt') || lower.contains('not authenticated') || lower.contains('not signed in')) {
    return 'Your session has ended. Please sign in again.';
  }
  if (lower.contains('duplicate key') || lower.contains('already exists')) {
    return 'That already exists.';
  }
  if (lower.contains('postgrest') || lower.contains('exception') || lower.contains('error')) {
    return 'We could not complete that. Please try again in a moment.';
  }
  // Already a plain sentence written by the app itself.
  return text;
}

/// Shared loading, error and empty states so every screen behaves the same way.
class LoadingState extends StatelessWidget {
  final String? message;
  const LoadingState({super.key, this.message});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Semantics(
        liveRegion: true,
        label: message ?? 'Loading',
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 140,
              child: PulseLine(height: 26, color: Palette.of(context).pine, loop: true),
            ),
            if (message != null) ...[
              const SizedBox(height: 14),
              Text(message!, style: Theme.of(context).textTheme.bodyMedium),
            ],
          ],
        ),
      ),
    );
  }
}

class ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback? onRetry;
  const ErrorState({super.key, required this.message, this.onRetry});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = Palette.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 3,
                decoration: BoxDecoration(color: p.brick, borderRadius: BorderRadius.circular(2)),
              ),
              const SizedBox(height: 18),
              Text('That did not load', style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
              const SizedBox(height: 6),
              Text(
                humanizeError(message),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: p.inkMuted),
              ),
              if (onRetry != null) ...[
                const SizedBox(height: 18),
                OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? action;

  const EmptyState({
    super.key,
    this.icon = Icons.inbox_outlined,
    required this.title,
    this.subtitle,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(width: 140, child: PulseLine(height: 24)),
              const SizedBox(height: 18),
              Text(title, style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
              if (subtitle != null) ...[
                const SizedBox(height: 6),
                Text(
                  subtitle!,
                  style: theme.textTheme.bodyMedium?.copyWith(color: Palette.of(context).inkMuted),
                  textAlign: TextAlign.center,
                ),
              ],
              if (action != null) ...[const SizedBox(height: 18), action!],
            ],
          ),
        ),
      ),
    );
  }
}

/// Builds loading, error, empty and data states in one call for list screens.
class AsyncListView<T> extends StatelessWidget {
  final List<T>? data;
  final Object? error;
  final bool isLoading;
  final VoidCallback? onRetry;
  final String emptyTitle;
  final String? emptySubtitle;
  final IconData emptyIcon;
  final Widget Function(BuildContext context, T item, int index) itemBuilder;

  const AsyncListView({
    super.key,
    required this.data,
    required this.error,
    required this.isLoading,
    required this.itemBuilder,
    this.onRetry,
    this.emptyTitle = 'Nothing here yet',
    this.emptySubtitle,
    this.emptyIcon = Icons.inbox_outlined,
  });

  @override
  Widget build(BuildContext context) {
    if (isLoading && data == null) return const LoadingState();
    if (error != null && data == null) {
      return ErrorState(message: '$error', onRetry: onRetry);
    }
    final items = data ?? const [];
    if (items.isEmpty) {
      return EmptyState(icon: emptyIcon, title: emptyTitle, subtitle: emptySubtitle);
    }
    return ListView.builder(
      itemCount: items.length,
      itemBuilder: (context, index) => itemBuilder(context, items[index], index),
    );
  }
}
