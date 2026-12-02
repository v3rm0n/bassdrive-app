import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

Future<void> copyLink(
  BuildContext context,
  String url, {
  required String successMessage,
}) async {
  String message;
  try {
    await Clipboard.setData(ClipboardData(text: url));
    message = successMessage;
  } on PlatformException {
    message = 'Could not copy link';
  }

  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
