import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/sync/app_sync_service.dart';
import '../services/sync/nostr_sync_codec.dart';

class SyncSettingsDialog extends StatefulWidget {
  const SyncSettingsDialog({super.key, required this.service});

  final AppSyncService service;

  @override
  State<SyncSettingsDialog> createState() => _SyncSettingsDialogState();
}

class _SyncSettingsDialogState extends State<SyncSettingsDialog> {
  final _words = TextEditingController();
  String? _error;

  AppSyncService get _sync => widget.service;

  Future<void> _perform(Future<void> Function() action) async {
    setState(() => _error = null);
    try {
      await action();
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on SyncUnavailable {
      if (mounted) {
        setState(() => _error = 'Could not reach sync relays. Try again.');
      }
    } on UnsupportedSyncVersion {
      if (mounted) {
        setState(() => _error = 'Update Bassdrive to restore this data.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Could not change sync settings. Try again.');
      }
    }
  }

  @override
  void dispose() {
    _words.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: _sync,
        builder: (context, _) {
          final phrase = _sync.phrase;
          final busy = _sync.busy;
          return AlertDialog(
            title: const Text('Sync across devices'),
            scrollable: true,
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (phrase == null) ...[
                  const Text(
                      'Sync favourites, followed shows, and listening progress.'),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _words,
                    enabled: !busy,
                    autocorrect: false,
                    enableSuggestions: false,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) =>
                        _perform(() => _sync.restore(_words.text)),
                    decoration: const InputDecoration(
                        labelText: 'Your three sync words'),
                  ),
                ] else ...[
                  const Text(
                      'Save these words and enter them on your other devices.'),
                  const SizedBox(height: 12),
                  SelectableText(phrase,
                      style: Theme.of(context).textTheme.titleLarge),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: () async {
                        await Clipboard.setData(ClipboardData(text: phrase));
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Sync words copied')),
                          );
                        }
                      },
                      icon: const Icon(Icons.copy),
                      label: const Text('Copy words'),
                    ),
                  ),
                  if (_sync.status case final status?) Text(status),
                ],
                if (busy) ...[
                  const SizedBox(height: 12),
                  const LinearProgressIndicator(),
                ],
                if (_error case final error?) ...[
                  const SizedBox(height: 12),
                  Text(error,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.error)),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
              if (phrase == null) ...[
                TextButton(
                  onPressed: busy ? null : () => _perform(_sync.create),
                  child: const Text('Generate words'),
                ),
                FilledButton(
                  onPressed: busy
                      ? null
                      : () => _perform(() => _sync.restore(_words.text)),
                  child: const Text('Restore'),
                ),
              ] else ...[
                TextButton(
                  onPressed: busy ? null : () => _perform(_sync.disconnect),
                  child: const Text('Disconnect device'),
                ),
                FilledButton(
                  onPressed: busy ? null : _sync.syncNow,
                  child: const Text('Sync now'),
                ),
              ],
            ],
          );
        },
      );
}
