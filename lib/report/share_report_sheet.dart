// The one card every report leaves the app through: see it, choose how it
// goes out, then save it on the phone or share it.
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../app_dates.dart';
import '../format.dart';
import '../store.dart';
import '../sync/backup_save.dart';
import '../theme/app_icons.dart';
import '../theme/app_theme.dart';
import '../theme/haptics.dart';
import '../theme/icon_tokens.dart';
import '../theme/palette.dart';
import '../theme/shape.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/form/form_sheet.dart';
import '../widgets/form/sheet_style.dart';
import '../widgets/segmented_tabs.dart';
import '../widgets/share_fallback.dart';
import 'event_report.dart';
import 'group_report.dart';
import 'report_page.dart';
import 'report_render.dart';

/// The light theme reports are drawn in: the user's own look and font.
ThemeData reportTheme(ExpenseStore store) {
  final seed = store.accentSeed;
  return AppTheme.build(
    seed == null ? null : Color(seed),
    Brightness.light,
    look: store.look,
    font: store.font,
  );
}

/// A page of its own design, shared as a picture only.
class ReportPicture {
  const ReportPicture({required this.fileName, required this.draw});

  /// Without an extension.
  final String fileName;
  final Widget Function(ui.Image? logo) draw;
}

/// A choice the report depends on, as a row of the card.
class ReportOption {
  const ReportOption({
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String Function() value;

  /// Completes when the choice was made; the report is then built again.
  final Future<void> Function() onTap;
}

Future<void> shareEvent(
  BuildContext context,
  ExpenseStore store,
  Project event,
) => showReportSheet(
  context,
  theme: reportTheme(store),
  title: 'Share event',
  build: (a4, colors) =>
      eventReport(store, event, a4: a4, received: colors.income),
  text: () => eventSummaryText(store, event),
);

Future<void> shareGroup(BuildContext context, ExpenseStore store, Group group) {
  // Friends read it, so it has your name, not "You".
  final you = store.userName.trim().isEmpty ? 'Me' : store.userName.trim();
  return showReportSheet(
    context,
    theme: reportTheme(store),
    title: 'Share group',
    build: (a4, colors) => groupReport(
      group,
      youName: you,
      a4: a4,
      received: colors.income,
      owed: colors.expense,
    ),
    text: () => groupSummaryText(
      group,
      youName: you,
      format: (v) => '${store.currency} ${moneyNumber(v)}',
      date: appDayShort,
    ),
  );
}

Future<void> showReportSheet(
  BuildContext context, {
  required ThemeData theme,
  required String title,
  Report Function(bool a4, AppColors colors)? build,
  ReportPicture? picture,
  String Function()? text,
  ReportOption? option,
}) {
  assert((build == null) != (picture == null));
  Haptics.selection();
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.of(context).surface2,
    barrierColor: SheetStyle.scrimOf(context),
    shape: SheetStyle.shape(context),
    builder: (_) => ReportSheetCard(
      messenger: ScaffoldMessenger.of(context),
      theme: theme,
      title: title,
      build: build,
      picture: picture,
      text: text,
      option: option,
    ),
  );
}

enum _Kind { picture, pdf, text }

@visibleForTesting
class ReportSheetCard extends StatefulWidget {
  const ReportSheetCard({
    super.key,
    required this.messenger,
    required this.theme,
    required this.title,
    this.build,
    this.picture,
    this.text,
    this.option,
  });

  /// Of the page under the card, which outlives it.
  final ScaffoldMessengerState messenger;
  final ThemeData theme;
  final String title;
  final Report Function(bool a4, AppColors colors)? build;
  final ReportPicture? picture;
  final String Function()? text;
  final ReportOption? option;

  @override
  State<ReportSheetCard> createState() => _ReportSheetCardState();
}

class _ReportSheetCardState extends State<ReportSheetCard> {
  _Kind _kind = _Kind.picture;
  bool _busy = false;
  ui.Image? _logo;

  // Each is made when it is first looked at, and kept while the card is open.
  Report? _picture;
  Report? _a4;
  Future<List<Widget>>? _pages;
  String? _text;

  AppColors get _paperColors => widget.theme.extension<AppColors>()!;

  ReportRenderer get _renderer =>
      ReportRenderer(view: View.of(context), theme: widget.theme, logo: _logo);

  Report get _pictureReport => _picture ??= widget.build!(false, _paperColors);
  Report get _a4Report => _a4 ??= widget.build!(true, _paperColors);
  Future<List<Widget>> get _a4Pages => _pages ??= _renderer.pages(_a4Report);

  /// The picture itself, for the preview and the file.
  Widget get _drawn =>
      widget.picture?.draw(_logo) ?? _renderer.picture(_pictureReport);

  @override
  void initState() {
    super.initState();
    _loadLogo();
  }

  Future<void> _loadLogo() async {
    final logo = await ReportPaper.loadLogo();
    if (!mounted || logo == null) return;
    setState(() {
      _logo = logo;
      // Pages made before it came would be signed without it.
      _pages = null;
    });
  }

  void _choose(int index) {
    if (_busy) return;
    setState(() => _kind = _Kind.values[index]);
  }

  Future<void> _option() async {
    if (_busy) return;
    await widget.option!.onTap();
    if (!mounted) return;
    setState(() {
      _picture = null;
      _a4 = null;
      _pages = null;
    });
  }

  /// The file the card shows, or null when the card was closed meanwhile.
  Future<({Uint8List bytes, String name, String mime})?> _make() async {
    final renderer = _renderer;
    if (_kind == _Kind.picture) {
      final name = widget.picture?.fileName ?? _pictureReport.fileName;
      return (
        bytes: await ReportRenderer.encode(
          await renderer.paint(_drawn, ReportPaper.pictureWidth),
        ),
        name: '$name.png',
        mime: 'image/png',
      );
    }
    final report = _a4Report;
    final pages = await _a4Pages;
    final bytes = await renderer.pdf(report, pages, stopped: () => !mounted);
    if (bytes == null) return null;
    return (
      bytes: bytes,
      name: '${report.fileName}.pdf',
      mime: 'application/pdf',
    );
  }

  Future<void> _run(Future<void> Function() work) async {
    if (_busy) return;
    Haptics.selection();
    setState(() => _busy = true);
    try {
      await work();
    } catch (_) {
      _close(
        _kind == _Kind.pdf
            ? 'Could not create the PDF.'
            : 'Could not create the image.',
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _close([String? message]) {
    if (mounted) Navigator.of(context).pop();
    if (message != null) AppSnackBar.showOn(widget.messenger, message);
  }

  Future<void> _share() => _run(() async {
    if (_kind == _Kind.text) return _shareText();
    final file = await _make();
    if (file == null || !mounted) return;
    await _shareFile(file);
  });

  Future<void> _shareFile(
    ({Uint8List bytes, String name, String mime}) file,
  ) async {
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(file.bytes, mimeType: file.mime)],
        // XFile.fromData drops its own name on Android.
        fileNameOverrides: [file.name],
      ),
    );
    if (result.status != ShareResultStatus.dismissed) _close();
  }

  Future<void> _shareText() async {
    final text = _text ??= widget.text!();
    try {
      final result = await SharePlus.instance.share(ShareParams(text: text));
      if (result.status != ShareResultStatus.dismissed) _close();
    } catch (_) {
      if (!mounted) return;
      await showShareFallback(context, title: widget.title, text: text);
    }
  }

  /// Save, or Copy for text, which has no file.
  Future<void> _keep() => _run(() async {
    if (_kind == _Kind.text) {
      await Clipboard.setData(ClipboardData(text: _text ??= widget.text!()));
      return _close('Copied.');
    }
    final what = _kind == _Kind.pdf ? 'PDF' : 'Image';
    final file = await _make();
    if (file == null || !mounted) return;
    final result = await saveBytesOnDevice(
      file.bytes,
      name: file.name,
      mime: file.mime,
    );
    switch (result) {
      case DeviceSave.saved:
        _close('$what saved.');
      case DeviceSave.cancelled:
        break;
      case DeviceSave.noScreen:
        if (mounted) await _shareFile(file);
      case DeviceSave.failed:
        _close('Could not save it there. Try another folder.');
      case DeviceSave.noSpace:
        _close('Not enough space to save it.');
    }
  });

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final option = widget.option;
    return FormSheetShell(
      title: widget.title,
      footer: FormSheetFooter(
        cta: _busy ? 'Preparing…' : 'Share',
        enabled: !_busy,
        saveKey: const Key('report-share'),
        onSave: _share,
        leftAction: (
          key: const Key('report-save'),
          label: _kind == _Kind.text ? 'Copy' : 'Save',
          onPressed: _keep,
        ),
      ),
      children: [
        if (widget.picture == null) ...[
          SegmentedTabs(
            labels: ['Image', 'PDF', if (widget.text != null) 'Text'],
            selectedIndex: _kind.index,
            onChanged: _choose,
          ),
          const SizedBox(height: Spacing.lg),
        ],
        _preview(colors),
        if (option != null)
          Semantics(
            button: true,
            child: InkWell(
              key: const Key('report-option'),
              onTap: _option,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: Sizes.minTap),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        option.label,
                        style: AppType.body.copyWith(color: colors.textPrimary),
                      ),
                    ),
                    Text(
                      option.value(),
                      style: AppType.label.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                    const SizedBox(width: Spacing.xs),
                    Icon(
                      AppIcons.chevronRight,
                      size: AppIconSize.chip,
                      color: colors.textSecondary,
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _preview(AppColors colors) {
    final height = (MediaQuery.sizeOf(context).height * 0.44).clamp(
      200.0,
      420.0,
    );
    return Semantics(
      label: 'Preview',
      child: Container(
        key: const Key('report-preview'),
        height: height,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: colors.track,
          borderRadius: AppShape.of(context).cornerRadius(Radii.card),
        ),
        child: switch (_kind) {
          _Kind.picture => SingleChildScrollView(
            key: const ValueKey('picture'),
            padding: const EdgeInsets.all(Spacing.xl),
            child: _paper(
              SizedBox(width: ReportPaper.pictureWidth, child: _drawn),
            ),
          ),
          _Kind.pdf => FutureBuilder(
            future: _a4Pages,
            builder: (context, pages) => pages.data == null
                ? Center(
                    child: Text(
                      'Preparing…',
                      style: AppType.label.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                  )
                // Only the pages in view are built.
                : ListView.separated(
                    padding: const EdgeInsets.all(Spacing.xl),
                    itemCount: pages.data!.length,
                    separatorBuilder: (_, _) =>
                        const SizedBox(height: Spacing.md),
                    itemBuilder: (_, i) => _paper(pages.data![i]),
                  ),
          ),
          _Kind.text => SingleChildScrollView(
            key: const ValueKey('text'),
            padding: const EdgeInsets.all(Spacing.lg),
            child: Text(
              _text ??= widget.text!(),
              style: AppType.label.copyWith(color: colors.textPrimary),
            ),
          ),
        },
      ),
    );
  }

  Widget _paper(Widget sheet) => RepaintBoundary(
    child: FittedBox(
      fit: BoxFit.fitWidth,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Radii.input),
        child: ReportRenderer.paper(widget.theme, sheet),
      ),
    ),
  );
}
