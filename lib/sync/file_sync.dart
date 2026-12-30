import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../money_math.dart';
import '../widgets/app_snack_bar.dart';

/// Option 1: manual backup file. Works on Android / Windows / Web,
/// uses only in-memory bytes (no dart:io) so Web builds keep compiling.
class FileSync {
  /// Past this (receipt photos), text is no use to copy by hand.
  static const _maxCopy = 2 << 20;

  static String fileNameFor(DateTime when) {
    final d =
        '${when.year.toString().padLeft(4, '0')}-${when.month.toString().padLeft(2, '0')}-${when.day.toString().padLeft(2, '0')}';
    return 'dhadda-$d.json';
  }

  /// Shares [json] as a file. Falls back to a copy-paste dialog when
  /// sharing is unavailable (some desktop / web setups).
  static Future<void> exportJson(
      BuildContext context, String json, String filename) async {
    try {
      await SharePlus.instance.share(ShareParams(
        files: [
          XFile.fromData(Uint8List.fromList(utf8.encode(json)),
              name: filename, mimeType: 'application/json'),
        ],
        text: 'Dhadda backup',
      ));
      return;
    } catch (_) {
      // Fall through to copy dialog.
    }
    if (!context.mounted) return;
    if (json.length > _maxCopy) {
      AppSnackBar.show(context, 'Could not share the file.');
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Copy backup JSON'),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(child: SelectableText(json)),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: json));
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Copy & close'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  /// Lets the user pick a previously exported .json backup.
  /// Returns the raw JSON string, or null if cancelled / unreadable.
  static Future<String?> importJson() async {
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['json', 'JSON'],
      );
      if (files.isEmpty) return null;
      final bytes = await files.first.readAsBytes();
      return utf8.decode(bytes);
    } catch (_) {
      return null;
    }
  }

  /// RFC-4180 field escaping: quote when needed, double embedded quotes,
  /// keep commas/newlines intact (lossy comma-mangling is gone).
  static String _csvField(Object v) {
    final s = '$v';
    if (s.contains('"') || s.contains(',') || s.contains('\n')) {
      return '"${s.replaceAll('"', '""')}"';
    }
    return s;
  }

  static String buildCsv(
    String Function(String categoryId) categoryName,
    List<dynamic> txns, {
    String Function(dynamic txn)? accountName,
  }) {
    // The six original columns keep their names, order and meaning. The
    // account column is appended at the END so old readers stay compatible.
    final buf = StringBuffer(
      accountName == null
          ? 'date,type,amount,category,mode,note\n'
          : 'date,type,amount,category,mode,note,account\n',
    );
    for (final t in txns) {
      final base =
          '${_csvField(t.dateTime.toIso8601String())},${_csvField(t.type)},${_csvField(plainMoney(t.amount))},${_csvField(categoryName(t.categoryId))},${_csvField(t.mode)},${_csvField(t.note)}';
      buf.writeln(accountName == null ? base : '$base,${_csvField(accountName(t))}');
    }
    return buf.toString();
  }
}