import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/sync/app_sync_service.dart';
import '../services/sync/nostr_sync_codec.dart';
import '../ui/theme/app_theme_tokens.dart';
import 'action_strip.dart';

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
                if (_sync.locked) ...[
                  const Text(
                      'Unlock your device keyring and try again. Disconnecting discards pending uploads. Keep a copy of your sync words.'),
                  StripAction(
                      onPressed: busy ? null : () => _perform(_sync.unlock),
                      label: 'Retry keyring'),
                ] else if (phrase == null) ...[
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
                  if (_sync.usesRecoveryCode) ...[
                    const Text(
                        'This device still syncs with a recovery code. Switch on one device to copy its library to three words. Then disconnect your other devices and restore with those words.'),
                    StripAction(
                        onPressed:
                            busy ? null : () => _perform(_sync.switchToWords),
                        label: 'Switch to three words'),
                  ] else ...[
                    const Text(
                        'Enter these words on your other devices. Anyone with them can read and change your library.'),
                    const SizedBox(height: 12),
                    SelectableText(phrase,
                        style: Theme.of(context).textTheme.titleLarge),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: StripAction(
                        onPressed: () async {
                          await Clipboard.setData(ClipboardData(text: phrase));
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Sync words copied')),
                            );
                          }
                        },
                        icon: const Icon(Icons.copy),
                        label: 'Copy words',
                      ),
                    ),
                  ],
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
              ActionStrip.dialog(children: [
                StripAction(
                  onPressed: () => Navigator.pop(context),
                  label: 'Close',
                ),
                if (phrase == null && !_sync.locked) ...[
                  StripAction(
                    onPressed: busy ? null : () => _perform(_sync.create),
                    label: 'Generate words',
                  ),
                  StripAction(
                    color: busy ? null : AppColors.signal,
                    onPressed: busy
                        ? null
                        : () => _perform(() => _sync.restore(_words.text)),
                    label: 'Restore',
                  ),
                ] else ...[
                  StripAction(
                    onPressed: busy ? null : () => _perform(_sync.disconnect),
                    label: 'Disconnect device',
                  ),
                  StripAction(
                    color: busy || _sync.locked ? null : AppColors.signal,
                    onPressed: busy || _sync.locked ? null : _sync.syncNow,
                    label: 'Sync now',
                  ),
                ],
              ])
            ],
          );
        },
      );
}
