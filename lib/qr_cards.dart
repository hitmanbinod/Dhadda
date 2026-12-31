// Part 3 — QR cards are phone-local images with a few labels. The picked image
// is copied into app-private storage; only its path travels in a backup, like
// the avatar photo. No QR is generated or decoded. The account number is what
// the user typed: it stays on the phone (and in a backup), is never sent to
// the computer page, and a card shows only its last four digits.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path/path.dart' as p;

import 'app_paths.dart';

class QrCard {
  final String id;
  final String label;
  final String holder;

  /// The account number as typed. Named for its older use, a short masked
  /// reference; the name is a database column and a backup key.
  final String maskedRef;
  final String imagePath;
  final bool isPinned;
  final int createdAt;

  const QrCard({
    required this.id,
    required this.label,
    required this.holder,
    this.maskedRef = '',
    this.imagePath = '',
    this.isPinned = false,
    this.createdAt = 0,
  });

  QrCard copyWith({
    String? label,
    String? holder,
    String? maskedRef,
    String? imagePath,
    bool? isPinned,
  }) =>
      QrCard(
        id: id,
        label: label ?? this.label,
        holder: holder ?? this.holder,
        maskedRef: maskedRef ?? this.maskedRef,
        imagePath: imagePath ?? this.imagePath,
        isPinned: isPinned ?? this.isPinned,
        createdAt: createdAt,
      );

  String get accountNumber => maskedRef;

  /// "•••• 4821": the last four digits. Text with fewer digits (a wallet ID,
  /// an old reference) shows as typed.
  String get maskedNumber {
    final digits = maskedRef.replaceAll(RegExp(r'\D'), '');
    return digits.length < 4
        ? maskedRef.trim()
        : '•••• ${digits.substring(digits.length - 4)}';
  }

  /// `account name · •••• 4821`, omitting empty parts.
  String get subtitle => [
        holder,
        maskedNumber,
      ].where((v) => v.trim().isNotEmpty).join(' · ');

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'holder': holder,
        'maskedRef': maskedRef,
        'imagePath': imagePath,
        'isPinned': isPinned,
        'createdAt': createdAt,
      };

  factory QrCard.fromJson(Map<String, dynamic> json) => QrCard(
        id: '${json['id'] ?? ''}',
        label: '${json['label'] ?? ''}',
        holder: '${json['holder'] ?? ''}',
        maskedRef: '${json['maskedRef'] ?? ''}',
        imagePath: '${json['imagePath'] ?? ''}',
        isPinned: json['isPinned'] == true,
        createdAt: (json['createdAt'] is num)
            ? (json['createdAt'] as num).toInt()
            : 0,
      );
}

List<QrCard> decodeQrCards(Object? raw) {
  if (raw is! List) return <QrCard>[];
  return raw
      .whereType<Map<String, dynamic>>()
      .map(QrCard.fromJson)
      .toList();
}

String encodeQrCards(Iterable<QrCard> cards) =>
    jsonEncode([for (final card in cards) card.toJson()]);

/// App-private image files, one PNG per card id. Bytes are never put in the
/// database, sync payloads or JSON backups — only the path is.
class QrCardStore {
  QrCardStore(this.root);

  final Directory root;

  static QrCardStore? _override;
  static void debugOverride(QrCardStore? store) => _override = store;

  static Future<QrCardStore> create() async {
    final injected = _override;
    if (injected != null) return injected;
    if (kIsWeb) return QrCardStore(Directory('qr_cards'));
    try {
      final dir = await appDocumentsDir();
      return QrCardStore(Directory(p.join(dir.path, 'qr_cards')));
    } catch (_) {
      return QrCardStore(Directory('qr_cards'));
    }
  }

  Future<void> ensure() async {
    if (kIsWeb) return;
    await root.create(recursive: true);
  }

  /// Stores the picked gallery bytes verbatim: resizing a QR can stop it
  /// scanning. Returns the absolute path saved in the card record.
  Future<String> savePicked(String cardId, Uint8List bytes) async {
    await ensure();
    final file = File(p.join(root.path, '$cardId.png'));
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  Future<void> remove(String path) async {
    if (kIsWeb || path.isEmpty) return;
    try {
      await File(path).delete();
    } catch (_) {}
  }

  Future<void> clearAll() async {
    if (kIsWeb) return;
    try {
      await root.delete(recursive: true);
    } catch (_) {}
    await ensure();
  }
}
