import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// The one fallback for sharing text where there is no share sheet: the text
/// in a dialog, with "Copy" (copies and closes) and "Cancel". Used by events
/// and groups.
Future<void> showShareFallback(
  BuildContext context, {
  required String title,
  required String text,
}) {
  return showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(child: SelectableText(text)),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(
          key: const Key('share-fallback-copy'),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: text));
            if (ctx.mounted) Navigator.of(ctx).pop();
          },
          child: const Text('Copy'),
        ),
      ],
    ),
  );
}
