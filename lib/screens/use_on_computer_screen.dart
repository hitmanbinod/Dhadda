// Link to PC: one purpose, plain words, a floating Stop pill while linking.
// Class and file names keep the old UseOnComputer name; only text changed.
// Only presentation changes here; host, pairing and sync logic are untouched.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import '../theme/app_icons.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../app_dates.dart';
import '../store.dart';
import '../sync/lan_crypto.dart';
import '../sync/lan_host.dart';
import '../sync/lan_server.dart';
import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/tokens.g.dart';
import '../theme/typography.dart';
import '../widgets/app_card.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/delete.dart';
import '../widgets/floating_glass_pill.dart';
import '../widgets/form/form_sheet.dart';
import '../widgets/form/sheet_style.dart';
import '../widgets/menu_row.dart';
import '../widgets/page_top_bar.dart';
import '../widgets/popup_menu.dart';
import '../widgets/press_scale.dart';
import '../widgets/settings_row.dart';
import 'scan_screen.dart';

const _pairingSeconds = 120;

/// What to call the network a link is offered on. Android reports raw
/// interface names (wlan0, swlan0, rmnet_data1); people read Wi-Fi/Hotspot.
String linkNetworkLabel(String raw) {
  final n = raw.trim();
  if (RegExp(r'^(ap\d|softap|swlan)', caseSensitive: false).hasMatch(n)) {
    return 'Hotspot';
  }
  if (n.isEmpty ||
      RegExp(r'^(wlan|eth|rmnet(_data|_ipa|_mhi)?|en|wl)\d*$', caseSensitive: false)
          .hasMatch(n)) {
    return 'Wi-Fi';
  }
  return n;
}

class UseOnComputerScreen extends StatefulWidget {
  final LanHostController host;

  /// Launcher shortcut: open straight into the QR/pairing flow. This only
  /// starts the phone-hosted server so the code and QR are visible; a PC
  /// is paired only after the user scans and approves it.
  final bool autoStart;

  const UseOnComputerScreen({
    super.key,
    required this.host,
    this.autoStart = false,
  });

  @override
  State<UseOnComputerScreen> createState() => _UseOnComputerScreenState();
}

class _UseOnComputerScreenState extends State<UseOnComputerScreen> {
  Timer? _tick;
  Timer? _approvalTick;
  int _ticks = 0;
  final ScrollController _scroll = ScrollController();

  /// Bumped every second; only the pairing-code card listens, so the rest of
  /// the page is not rebuilt for a countdown.
  final ValueNotifier<int> _clock = ValueNotifier<int>(0);
  DateTime? _renewedFor;
  final Set<String> _shownApprovals = {};

  @override
  void initState() {
    super.initState();
    // Populate the Wi-Fi / hotspot check so Start is enabled on entry, or
    // start hosting for the "Link to PC" shortcut.
    if (widget.autoStart) {
      unawaited(_autoStart());
    } else {
      unawaited(widget.host.refreshNetwork());
    }
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      _clock.value++;
      _maybeShowApproval();
      _renewExpiredCode();
      _ticks++;
      // Keep the shown address in step with the network: if the host started
      // on mobile data and Wi-Fi comes up later (or the other way around),
      // refresh so the URL/QR move to the right interface.
      if (widget.host.running && _ticks % 5 == 0) {
        unawaited(widget.host.refreshNetwork());
      }
    });
    // The Allow sheet is time-sensitive: check often so it appears on the
    // phone right after the PC submits the code, not up to a second
    // later on the next UI tick.
    _approvalTick = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (mounted) _maybeShowApproval();
    });
  }

  /// A pairing code that ran out while the page is open is replaced at once,
  /// so it never sits at 0:00. Once per code (keyed on its issue time), so a
  /// host that cannot issue one is not asked again every tick.
  void _renewExpiredCode() {
    final host = widget.host;
    final at = host.codeAt;
    if (!mounted || !host.running || at == null || at == _renewedFor) return;
    if (DateTime.now().difference(at).inSeconds < _pairingSeconds) return;
    _renewedFor = at;
    host.newCode();
  }

  @override
  void dispose() {
    _tick?.cancel();
    _approvalTick?.cancel();
    _clock.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Shortcut entry: publish the URL/QR but never approve or pair a device.
  Future<void> _autoStart() async {
    await widget.host.refreshNetwork();
    if (!mounted || widget.host.running || !widget.host.hasAddress) return;
    await _start();
  }

  Future<void> _start() async {
    try {
      await widget.host.start(context.read<ExpenseStore>());
    } catch (e) {
      debugPrint('Link start failed: ${e.runtimeType}');
      if (mounted) {
        AppSnackBar.show(context, 'Could not start linking.');
      }
    }
  }

  Future<void> _scanQr() async {
    final raw = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => const ScanScreen(
          acceptAny: true,
          title: 'Scan the PC’s QR',
          hint: 'Point at the QR on your PC',
          subHint: 'It’s on the Dhadda page, under the code',
        ),
      ),
    );
    if (raw == null || !mounted) return;
    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      if (decoded['v'] != 1) throw const FormatException('version');
      final sid = '${decoded['sid'] ?? ''}';
      final epc = _hex('${decoded['epc'] ?? ''}');
      if (sid.isEmpty || epc.length != 32) throw const FormatException('qr');
      widget.host.approveQr(sid, epc);
      if (mounted) {
        AppSnackBar.show(context, 'Connecting to your PC…');
      }
    } catch (_) {
      if (mounted) {
        AppSnackBar.show(context, 'That is not a Dhadda pairing code.');
      }
    }
  }

  List<int> _hex(String s) {
    final out = <int>[];
    for (var i = 0; i + 1 < s.length; i += 2) {
      out.add(int.parse(s.substring(i, i + 2), radix: 16));
    }
    return out;
  }

  void _maybeShowApproval() {
    final host = widget.host;
    if (!host.running || !mounted) return;
    final pending = host.pendingApprovals;
    for (final p in pending) {
      final sid = '${p['sid']}';
      if (_shownApprovals.contains(sid)) continue;
      _shownApprovals.add(sid);
      unawaited(_showAllowSheet(sid, '${p['name']}'));
      break;
    }
  }

  Future<void> _showAllowSheet(String sid, String name) async {
    final colors = AppColors.of(context);
    final allow = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: colors.surface2,
      barrierColor: SheetStyle.scrimOf(context),
      shape: SheetStyle.shape(context),
      builder: (context) => FormSheetShell(
        title: 'Allow this PC?',
        footer: FormSheetFooter(
          cta: 'Allow',
          enabled: true,
          saveKey: const Key('link-allow'),
          showCancel: false,
          onSave: () => Navigator.of(context).pop(true),
          secondary: [
            TextButton(
              key: const Key('link-deny'),
              onPressed: () => Navigator.of(context).pop(false),
              style: TextButton.styleFrom(
                foregroundColor: colors.accent,
                minimumSize: const Size(Sizes.minTap, Sizes.minTap),
                padding: const EdgeInsets.symmetric(horizontal: Spacing.xs),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                'Deny',
                style: AppType.button.copyWith(color: colors.accent),
              ),
            ),
          ],
        ),
        children: [
          // The PC's name comes from the other device: one or two lines.
          Text(
            '$name wants to see your expenses.',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppType.body.copyWith(
              fontSize: 14,
              color: colors.textSecondary,
            ),
          ),
        ],
      ),
    );
    if (allow == true) {
      widget.host.approve(sid);
    } else {
      widget.host.deny(sid);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return AnimatedBuilder(
      animation: widget.host,
      builder: (context, _) {
        final host = widget.host;
        return Scaffold(
          backgroundColor: colors.background,
          body: Column(
            children: [
              PageTopBar(title: 'Link to PC', scrollController: _scroll),
              Expanded(
                child: SafeArea(
                  top: false,
                  bottom: false,
                  child: host.running ? _active(host, colors) : _idle(colors),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Pushed-page body padding: 20dp sides, 8dp under the header.
  static const EdgeInsets _pagePadding = EdgeInsets.fromLTRB(
    Spacing.screen,
    Spacing.sm,
    Spacing.screen,
    Spacing.block,
  );

  // ---- Idle -------------------------------------------------------------

  Widget _idle(AppColors colors) {
    final host = widget.host;
    return CustomScrollView(
      controller: _scroll,
      slivers: [
        SliverPadding(
          padding: _pagePadding,
          sliver: SliverFillRemaining(
            hasScrollBody: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: Spacing.md),
                SizedBox(
                  height: 150,
                  child: FittedBox(
                    fit: BoxFit.contain,
                    child: CustomPaint(
                      size: const Size(280, 190),
                      painter: _LinkArtPainter(colors),
                    ),
                  ),
                ),
                const SizedBox(height: Spacing.block),
                Text(
                  'Use Dhadda on your PC',
                  style: AppType.largeTitle.copyWith(
                    fontSize: 30,
                    height: 34 / 30,
                    letterSpacing: -1,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: Spacing.sm),
                Text(
                  'Full history and insights on a bigger screen. '
                  'Your data stays on this phone.',
                  style: AppType.body.copyWith(
                    fontSize: 15,
                    height: 22 / 15,
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: Spacing.xl),
                SizedBox(
                  height: DesignTokens.formSaveHeight,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: colors.accent,
                      foregroundColor: colors.onAccent,
                      shape: const StadiumBorder(),
                    ),
                    onPressed:
                        host.hasAddress && !host.starting ? _start : null,
                    icon: const Icon(AppIcons.link),
                    label: Text(host.starting ? 'Starting…' : 'Start linking',
                        style: AppType.button),
                  ),
                ),
                const SizedBox(height: Spacing.md),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(AppIcons.wifi, size: 16, color: colors.textSecondary),
                    const SizedBox(width: Spacing.sm),
                    Flexible(
                      child: Text(
                        host.hasAddress
                            ? 'Phone and PC on the same Wi-Fi'
                            : 'Connect to Wi-Fi',
                        textAlign: TextAlign.center,
                        style: AppType.caption
                            .copyWith(color: colors.textSecondary),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ---- Active -----------------------------------------------------------

  Widget _active(LanHostController host, AppColors colors) {
    // The Stop pill sits where the tab bar sits on Home.
    final pillBottom =
        MediaQuery.viewPaddingOf(context).bottom + DesignTokens.navBottomMargin;
    return BackdropGroup(
      child: Stack(
        children: [
          ListView(
            controller: _scroll,
            padding: _pagePadding.copyWith(
              bottom: pillBottom + DesignTokens.navHeight + Spacing.lg,
            ),
            children: [
              _statusLine(host, colors),
              const SizedBox(height: Spacing.block),
              _addressCard(host, colors),
              const SizedBox(height: Spacing.block),
              ValueListenableBuilder<int>(
                valueListenable: _clock,
                builder: (context, _, _) => _codeCard(host, colors),
              ),
              const SettingsSectionTitle('Linked PCs'),
              _devicesCard(host, colors),
            ],
          ),
          FloatingGlassPill.scrim(colors),
          Positioned(
            left: 0,
            right: 0,
            bottom: pillBottom,
            child: Center(child: _stopPill(host, colors)),
          ),
        ],
      ),
    );
  }

  /// Floating frosted pill in the Home tab bar's material and position.
  Widget _stopPill(LanHostController host, AppColors colors) {
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.15,
      child: Material(
        type: MaterialType.transparency,
        child: FloatingGlassPill(
          child: PressScale(
            pressedScale: 0.94,
            child: InkWell(
              borderRadius: BorderRadius.circular(DesignTokens.navRadius),
              highlightColor: Colors.transparent,
              onTap: () {
                Haptics.tap();
                host.stop();
              },
              child: SizedBox(
                height: DesignTokens.navHeight,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Spacing.xl),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(AppIcons.stop,
                          size: 20, color: colors.expense),
                      const SizedBox(width: Spacing.sm),
                      Text('Stop linking',
                          style:
                              AppType.button.copyWith(color: colors.expense)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _statusLine(LanHostController host, AppColors colors) => Row(
        children: [
          Container(
            width: 6,
            height: 6,
            decoration:
                BoxDecoration(color: colors.income, shape: BoxShape.circle),
          ),
          const SizedBox(width: Spacing.sm),
          Text(
            'Ready on ${linkNetworkLabel(host.networkName)}',
            style: AppType.caption.copyWith(color: colors.income),
          ),
        ],
      );

  Widget _addressCard(LanHostController host, AppColors colors) {
    final url = host.url ?? '';
    final shown = url.replaceFirst(RegExp(r'^https?://'), '');
    return AppCard(
      padding: const EdgeInsets.all(Spacing.screen),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Open on your PC',
              style: AppType.caption.copyWith(color: colors.textSecondary)),
          const SizedBox(height: Spacing.xs),
          Row(
            children: [
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    shown,
                    maxLines: 1,
                    style: AppType.statValue.copyWith(
                      fontSize: 20,
                      height: 28 / 20,
                      letterSpacing: -0.3,
                      color: colors.textPrimary,
                    ),
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Copy address',
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: url));
                  AppSnackBar.show(context, 'Address copied');
                },
                icon: const Icon(AppIcons.copy),
                color: colors.textSecondary,
              ),
              IconButton(
                tooltip: 'Share address',
                onPressed: () =>
                    SharePlus.instance.share(ShareParams(text: url)),
                icon: const Icon(AppIcons.share),
                color: colors.textSecondary,
              ),
            ],
          ),
          const SizedBox(height: Spacing.sm),
          Center(
            child: Semantics(
              image: true,
              label: 'QR code for the address $shown',
              child: ExcludeSemantics(
                child: Container(
                  width: 132,
                  height: 132,
                  padding: const EdgeInsets.all(Spacing.md),
                  decoration: BoxDecoration(
                    color: DesignTokens.lightSurface,
                    borderRadius: Radii.cardLargeRadius,
                  ),
                  child: QrImageView(data: url, size: 108),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _codeCard(LanHostController host, AppColors colors) {
    final elapsed = host.codeAt == null
        ? 0
        : DateTime.now().difference(host.codeAt!).inSeconds;
    final left = (_pairingSeconds - elapsed).clamp(0, _pairingSeconds);
    final shown = formatLanCode(host.code ?? '');
    final minutes = left ~/ 60;
    final seconds = (left % 60).toString().padLeft(2, '0');
    return AppCard(
      padding: const EdgeInsets.all(Spacing.screen),
      child: Row(
        children: [
          Expanded(
            // One node: "Pairing code 123 456, new code in 1:52". The ticking
            // text is not announced every second.
            child: Semantics(
              container: true,
              label: 'Pairing code $shown, new code in $minutes:$seconds',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Pairing code',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.caption
                          .copyWith(color: colors.textSecondary)),
                  const SizedBox(height: Spacing.xs),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      shown,
                      maxLines: 1,
                      style: AppType.statValue.copyWith(
                        fontSize: 34,
                        height: 42 / 34,
                        letterSpacing: 2,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(height: Spacing.xs),
                  Text('New code in $minutes:$seconds',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppType.caption
                          .copyWith(color: colors.textSecondary)),
                ],
              ),
            ),
          ),
          const SizedBox(width: Spacing.md),
          SizedBox.square(
            dimension: Sizes.minTap,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: left / _pairingSeconds,
                    backgroundColor: colors.cardBorder.withValues(alpha: 0.25),
                    color: colors.accent,
                  ),
                ),
                IconButton(
                  tooltip: 'Get a new code',
                  onPressed: () => host.newCode(),
                  icon: Icon(AppIcons.refresh, size: 20, color: colors.accent),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: Sizes.minTap,
                    height: Sizes.minTap,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// One group: Scan the PC's QR, each linked PC (three-dots with Forget),
  /// then Forget all PCs.
  Widget _devicesCard(LanHostController host, AppColors colors) {
    final connected = host.sessions;
    final trusted = host.trusted;
    final rows = <Widget>[
      SettingsRow(
        key: const Key('link-scan'),
        icon: AppIcons.qrScan,
        title: 'Scan the PC’s QR',
        trailing: const SettingsChevron(),
        onTap: _scanQr,
      ),
    ];
    for (final d in trusted) {
      rows.add(MenuRow(
        key: Key('link-pc-${d.id}'),
        icon: AppIcons.computer,
        title: d.label,
        subtitle: _trustLabel(d),
        menuTooltip: 'More for ${d.label}',
        menu: [
          PopupItem(
            itemKey: Key('link-forget-${d.id}'),
            icon: AppIcons.delete,
            label: 'Forget',
            color: colors.expense,
            onTap: () => _confirmRemove(
              title: 'Forget ${d.label}',
              confirm: 'Forget',
              remove: () => host.forget(d.id),
            ),
          ),
        ],
      ));
    }
    for (final s in connected) {
      if (trusted.any((d) => d.id == s.deviceId)) continue;
      rows.add(MenuRow(
        key: Key('link-session-${s.sid}'),
        icon: AppIcons.computer,
        title: 'This PC',
        subtitle: 'This session only',
        menuTooltip: 'More for this PC',
        menu: [
          PopupItem(
            icon: AppIcons.delete,
            label: 'Disconnect',
            color: colors.expense,
            onTap: () => _confirmRemove(
              title: 'Disconnect this PC',
              confirm: 'Disconnect',
              remove: () => host.disconnect(s.sid),
            ),
          ),
        ],
      ));
    }
    if (trusted.isNotEmpty) {
      rows.add(SettingsRow(
        key: const Key('link-forget-all'),
        icon: AppIcons.deleteForever,
        destructive: true,
        title: 'Forget all PCs',
        onTap: () => _confirmRemove(
          title: 'Forget all PCs',
          message: 'Every PC will need the pairing code again.',
          confirm: 'Forget all',
          remove: () => host.forgetAll(),
        ),
      ));
    }
    return AppCard.group(dividerIndent: kSettingsTextInset, children: rows);
  }

  /// "Trusted · until Jan 14" for a 30-day trust, else session only. The
  /// date makes two "Chrome on Windows" entries tell apart.
  String _trustLabel(LanTrustedDevice device) {
    final days = device.trustedUntil.difference(device.pairedAt).inDays;
    return days >= 29
        ? 'Trusted · until ${appDayShort(device.trustedUntil)}'
        : 'This session only';
  }

  Future<void> _confirmRemove({
    required String title,
    required String confirm,
    required VoidCallback remove,
    String message = 'It will need the pairing code again.',
  }) async {
    final ok = await showDeleteConfirm(
      context,
      title: title,
      body: message,
      confirmLabel: confirm,
    );
    if (ok && mounted) remove();
  }
}

/// Laptop + phone with a dotted link, drawn with theme roles only.
class _LinkArtPainter extends CustomPainter {
  final AppColors colors;

  const _LinkArtPainter(this.colors);

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = colors.cardBorder;
    final soft = Paint()..color = colors.field;
    final softer = Paint()..color = colors.track;
    final accent = Paint()..color = colors.accent.withValues(alpha: 0.22);

    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(28, 22, 190, 124), const Radius.circular(14)),
        line);
    canvas.drawLine(const Offset(12, 154), const Offset(234, 154), line);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(46, 40, 70, 8), const Radius.circular(4)),
        soft);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(46, 62, 120, 30), const Radius.circular(8)),
        softer);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(46, 102, 56, 26), const Radius.circular(8)),
        accent);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(110, 102, 56, 26), const Radius.circular(8)),
        softer);

    final phoneLine = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..color = colors.accent;
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(168, 56, 76, 124), const Radius.circular(16)),
        phoneLine);
    canvas.drawRRect(
        RRect.fromRectAndRadius(
            const Rect.fromLTWH(196, 66, 20, 4), const Radius.circular(2)),
        soft);
    canvas.drawCircle(const Offset(206, 112), 17, accent);
    final check = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4
      ..strokeCap = StrokeCap.round
      ..color = colors.accent;
    canvas.drawLine(const Offset(198, 112), const Offset(204, 118), check);
    canvas.drawLine(const Offset(204, 118), const Offset(215, 106), check);

    // Dotted link (1px dash, 7px gap) from the laptop to the phone.
    final dot = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..color = colors.accent.withValues(alpha: 0.6);
    for (var x = 118.0; x < 168; x += 8) {
      canvas.drawLine(Offset(x, 176), Offset(x + 1, 176), dot);
    }
  }

  @override
  bool shouldRepaint(covariant _LinkArtPainter oldDelegate) =>
      oldDelegate.colors != colors;
}
