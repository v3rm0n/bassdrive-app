import 'package:flutter/material.dart';

import 'action_strip.dart';

/// Retry failed weekday feeds without hiding recordings that already loaded.
class ArchiveRetry extends StatelessWidget {
  const ArchiveRetry({super.key, required this.onRetry, this.empty = false});

  final VoidCallback? onRetry;
  final bool empty;

  @override
  Widget build(BuildContext context) {
    final retry = StripAction(
      onPressed: onRetry,
      icon: const Icon(Icons.refresh),
      label: 'Retry missing days',
    );
    if (!empty) return retry;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Some archive days could not be loaded.'),
          retry,
        ],
      ),
    );
  }
}
