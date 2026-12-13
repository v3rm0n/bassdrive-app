import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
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
  bool _reveal = false;

  Future<void> _scan() async {
    var scanned = false;
    final code = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
            title: const Text('Scan recovery code'),
            content: SizedBox(
              width: 280,
              height: 280,
              child: MobileScanner(onDetect: (capture) {
                final code = capture.barcodes.firstOrNull?.rawValue;
                if (!scanned && code != null && context.mounted) {
                  scanned = true;
                  Navigator.pop(context, code);
                }
              }),
            )));
    if (mounted && code != null) await _perform(() => _sync.restore(code));
  }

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
                      'Unlock your device keyring and try again. Disconnecting discards pending uploads. Keep a copy of your recovery code.'),
                  StripAction(
                      onPressed: busy ? null : () => _perform(_sync.unlock),
                      label: 'Retry keyring'),
                ] else if (phrase == null) ...[
                  const Text(
                      'Sync favourites, followed shows, and listening progress.'),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _words,
                    obscureText: true,
                    enabled: !busy,
                    autocorrect: false,
                    enableSuggestions: false,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) =>
                        _perform(() => _sync.restore(_words.text)),
                    decoration: const InputDecoration(
                        labelText: 'Recovery code or legacy words'),
                  ),
                  if (!kIsWeb &&
                      [TargetPlatform.iOS, TargetPlatform.android]
                          .contains(defaultTargetPlatform))
                    StripAction(
                        onPressed: busy ? null : _scan,
                        icon: const Icon(Icons.qr_code_scanner),
                        label: 'Scan QR code'),
                ] else ...[
                  if (!phrase.startsWith('bd2-')) ...[
                    const Text(
                        'Upgrade this device after syncing all devices. This creates a separate library. Other devices must disconnect and pair again.'),
                    StripAction(
                        onPressed: busy ? null : () => _perform(_sync.upgrade),
                        label: 'Upgrade three-word library'),
                  ],
                  const Text(
                      'Anyone with your code can read and change your library. Keep a private backup.'),
                  StripAction(
                      onPressed: () => setState(() => _reveal = !_reveal),
                      label: _reveal ? 'Hide code' : 'Show pairing code'),
                  if (_reveal) ...[
                    Center(
                        child: QrImageView(
                            data: phrase,
                            size: 200,
                            backgroundColor: Colors.white)),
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
                                  content: Text('Recovery code copied')),
                            );
                          }
                        },
                        icon: const Icon(Icons.copy),
                        label: 'Copy code',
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
                    label: 'Create library',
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
