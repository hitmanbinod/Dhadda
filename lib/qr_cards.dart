// Part 3 — QR cards are phone-local images with a few labels. The picked image
// is copied into app-private storage; the card record holds its path, and a
// backup the user makes carries a copy. No QR is generated or decoded. The account number is what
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

/// The order cards show in, everywhere: the pinned ones first, then the newest.
List<QrCard> qrCardsInOrder(Iterable<QrCard> cards) => [...cards]
  ..sort((a, b) {
    if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
    return b.createdAt.compareTo(a.createdAt);
  });

/// How a card's picture was cropped: the zoom, and where the zoomed square
/// starts, in squares.
typedef QrFraming = ({double scale, double dx, double dy});

/// A picture to store. When it was cropped, [original] and [framing] are kept
/// beside it, so the crop can be changed later from the whole picture.
typedef QrPicture = ({Uint8List image, Uint8List? original, QrFraming? framing});

String encodeQrCards(Iterable<QrCard> cards) =>
    jsonEncode([for (final card in cards) card.toJson()]);

/// A file of a card's picture, for a backup being written.
typedef QrFile = ({String name, String path});

/// One read from a backup file; [data] is base64.
typedef BackupQrPicture = ({String name, String data});

/// App-private image files, one PNG per card id. Bytes are never put in the
/// database or in sync payloads; a backup the user makes carries copies
/// (`sync/backup_receipts.dart`).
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

  /// Stores the bytes verbatim: resizing a QR can stop it scanning. Returns
  /// the absolute path saved in the card record. The original of a cropped
  /// picture is found from that path, see [originalOf].
  Future<String> save(String name, QrPicture picture) async {
    await ensure();
    final file = File(p.join(root.path, '$name.png'));
    await file.writeAsBytes(picture.image, flush: true);
    final original = picture.original;
    final framing = picture.framing;
    if (original != null && framing != null) {
      await File(_originalPath(file.path)).writeAsBytes(original, flush: true);
      await File(_framingPath(file.path)).writeAsString(
        jsonEncode([framing.scale, framing.dx, framing.dy]),
        flush: true,
      );
    }
    return file.path;
  }

  static String _originalPath(String imagePath) =>
      '${p.withoutExtension(imagePath)}_original.png';
  static String _framingPath(String imagePath) =>
      '${p.withoutExtension(imagePath)}_crop.json';

  /// The whole picture the one at [imagePath] was cropped from, and how. Null
  /// when it was never cropped, or was cropped before originals were kept.
  static ({File file, QrFraming framing})? originalOf(String imagePath) {
    if (kIsWeb || imagePath.isEmpty) return null;
    try {
      final file = File(_originalPath(imagePath));
      if (!file.existsSync()) return null;
      final saved =
          (jsonDecode(File(_framingPath(imagePath)).readAsStringSync()) as List)
              .cast<num>();
      return (
        file: file,
        framing: (
          scale: saved[0].toDouble(),
          dx: saved[1].toDouble(),
          dy: saved[2].toDouble(),
        ),
      );
    } catch (_) {
      return null;
    }
  }

  /// The pictures of [cards] with their originals and crops. One whose file is
  /// gone is left out.
  static List<QrFile> filesOf(Iterable<QrCard> cards) => [
    if (!kIsWeb)
      for (final card in cards)
        if (card.imagePath.isNotEmpty)
          for (final path in [
            card.imagePath,
            _originalPath(card.imagePath),
            _framingPath(card.imagePath),
          ])
            if (File(path).existsSync()) (name: p.basename(path), path: path),
  ];

  static final _plainName = RegExp(r'^[A-Za-z0-9_-]+\.(png|json)$');

  /// Where this phone keeps the picture of a card that came in a backup: the
  /// path in the file is another phone's, and is not trusted.
  QrCard adopt(QrCard card) {
    if (card.imagePath.isEmpty) return card;
    final name = card.imagePath.split(RegExp(r'[/\\]')).last;
    return card.copyWith(
      imagePath: _plainName.hasMatch(name) ? p.join(root.path, name) : '',
    );
  }

  /// Writes the pictures of a backup that are not here yet and returns their
  /// paths. Names are not trusted: nothing is written outside [root]. Never
  /// throws: a picture that does not fit is left out.
  Future<List<String>> restore(Iterable<BackupQrPicture> pictures) async {
    if (kIsWeb) return const [];
    final written = <String>[];
    for (final picture in pictures) {
      if (!_plainName.hasMatch(picture.name)) continue;
      final file = File(p.join(root.path, picture.name));
      if (await file.exists()) continue;
      final Uint8List bytes;
      try {
        bytes = base64Decode(picture.data);
      } on FormatException {
        continue;
      }
      // Written aside first, so a full disk never leaves half a picture.
      final part = File('${file.path}.part');
      try {
        await ensure();
        await part.writeAsBytes(bytes, flush: true);
        await part.rename(file.path);
        written.add(file.path);
      } on FileSystemException {
        try {
          await part.delete();
        } on FileSystemException {
          // It was never made.
        }
      }
    }
    return written;
  }

  /// Deletes those of [paths] that none of [cards] uses: pictures written for
  /// an import that did not take their card.
  static Future<void> removeUnused(
    Iterable<String> paths,
    Iterable<QrCard> cards,
  ) async {
    final used = {for (final f in filesOf(cards)) f.path};
    for (final path in paths) {
      if (used.contains(path)) continue;
      try {
        await File(path).delete();
      } on FileSystemException {
        // Already gone.
      }
    }
  }

  Future<void> remove(String path) async {
    if (kIsWeb || path.isEmpty) return;
    for (final file in [path, _originalPath(path), _framingPath(path)]) {
      try {
        await File(file).delete();
      } catch (_) {}
    }
  }

  Future<void> clearAll() async {
    if (kIsWeb) return;
    try {
      await root.delete(recursive: true);
    } catch (_) {}
    await ensure();
  }
}
