import 'package:flutter/services.dart';

/// Best-effort bridge to Android's widget provider list and pin request.
/// On web/tests every call falls back to empty/false, so the picker screen
/// still renders with its manual instructions.
class WidgetPickerBridge {
  static const channel = MethodChannel('expense/widget_picker');

  static Future<bool> supported() async {
    try {
      return await channel.invokeMethod<bool>('supported') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<List<WidgetEntry>> list() async {
    try {
      final raw = await channel.invokeListMethod<Map<dynamic, dynamic>>('list');
      return (raw ?? const []).map(WidgetEntry.fromMap).toList();
    } catch (_) {
      return const [];
    }
  }

  /// Returns true only when the launcher accepted the request; the user still
  /// confirms placement on the home screen.
  static Future<bool> pin(String component) async {
    try {
      return await channel.invokeMethod<bool>(
            'pin',
            <String, Object?>{'component': component},
          ) ??
          false;
    } catch (_) {
      return false;
    }
  }
}

class WidgetEntry {
  final String component;
  final String label;
  final String description;
  final int width;
  final int height;

  const WidgetEntry({
    required this.component,
    required this.label,
    required this.description,
    required this.width,
    required this.height,
  });

  factory WidgetEntry.fromMap(Map<dynamic, dynamic> map) => WidgetEntry(
        component: '${map['component'] ?? ''}',
        label: '${map['label'] ?? ''}',
        description: '${map['description'] ?? ''}',
        width: map['width'] is int ? map['width'] as int : 0,
        height: map['height'] is int ? map['height'] as int : 0,
      );
}
