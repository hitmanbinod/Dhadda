// Prompt 3 §6: one purpose, three numbered steps, plain words.
// UI follows design/LinkIdle.dc.html and design/LinkActive.dc.html.
// Only presentation changes here; host, pairing and sync logic are untouched.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../store.dart';
import '../sync/lan_crypto.dart';
import '../sync/lan_host.dart';
import '../sync/lan_server.dart';
import '../sync/link_sync.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/typography.dart';
import '../widgets/app_card.dart';
import 'scan_screen.dart';
import 'sync_screen.dart';

const _pairingSeconds = 120;

class UseOnComputerScreen extends StatefulWidget {
  final LanHostController host;
  final LinkEngine? engine;

  /// Launcher shortcut: open straight into the QR/pairing flow. This only
  /// starts the phone-hosted server so the code and QR are visible; a computer
  /// is paired only after the user scans and approves it.
  final bool autoStart;

  const UseOnComputerScreen({
    super.key,
    required this.host,
    this.engine,
    this.autoStart = false,
  });

  @override
  State<UseOnComputerScreen> createState() => _UseOnComputerScreenState();
}

class _UseOnComputerScreenState extends State<UseOnComputerScreen> {
  Timer? _tick;
  Timer? _approvalTick;
  int _ticks = 0;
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
      setState(() {});
      _maybeShowApproval();
      _ticks++;
      // Keep the shown address in step with the network: if the host started
      // on mobile data and Wi-Fi comes up later (or the other way around),
      // refresh so the URL/QR move to the right interface.
      if (widget.host.running && _ticks % 5 == 0) {
        unawaited(widget.host.refreshNetwork());
      }
    });
    // The Allow sheet is time-sensitive: check often so it appears on the
    // phone right after the computer submits the code, not up to a second
    // later on the next UI tick.
    _approvalTick = Timer.periodic(const Duration(milliseconds: 200), (_) {
      if (mounted) _maybeShowApproval();
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _approvalTick?.cancel();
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
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Could not start: ${e.runtimeType}')));
      }
    }
  }

  Future<void> _scanQr() async {
    final raw = await Navigator.of(context).push<String>(
      MaterialPageRoute(builder: (_) => const ScanScreen(acceptAny: true)),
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
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Connecting to your computer…')));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('That is not a Dhadda pairing code.')));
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
      backgroundColor: colors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(Spacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Allow this computer?', style: AppType.title),
              const SizedBox(height: Spacing.sm),
              Text('$name wants to see your expenses.',
                  style: AppType.body),
              const SizedBox(height: Spacing.lg),
              FilledButton(
                onPressed: () => Navigator.of(context).pop(true),
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('Allow'),
                ),
              ),
              const SizedBox(height: Spacing.sm),
              OutlinedButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('Deny'),
                ),
              ),
            ],
          ),
        ),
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
          appBar: AppBar(
            toolbarHeight: 48,
            title: Text('Use on computer', style: AppType.title),
          ),
          body: SafeArea(
            child: host.running ? _active(host, colors) : _idle(colors),
          ),
        );
      },
    );
  }

  // ---- Idle -------------------------------------------------------------

  Widget _idle(AppColors colors) {
    final host = widget.host;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: Spacing.screen),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: Spacing.md),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: CustomPaint(
                size: const Size(280, 190),
                painter: _LinkArtPainter(colors),
              ),
            ),
          ),
          Text(
            'Dhadda on your computer',
            style: AppType.largeTitle.copyWith(
              fontSize: 30,
              height: 34 / 30,
              letterSpacing: -1,
            ),
          ),
          const SizedBox(height: Spacing.sm + 2),
          Text(
            'See and manage your expenses on a bigger screen. '
            'Your data stays on this phone.',
            style: AppType.body.copyWith(
              fontSize: 15,
              height: 22 / 15,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: Spacing.xl + 4),
          SizedBox(
            height: 58,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: colors.accent,
                foregroundColor: colors.onAccent,
                shape: const StadiumBorder(),
              ),
              onPressed: host.hasAddress && !host.starting ? _start : null,
              icon: const Icon(Icons.laptop_mac_outlined),
              label: Text(host.starting ? 'Starting…' : 'Start',
                  style: AppType.button),
            ),
          ),
          const SizedBox(height: Spacing.md + 2),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.wifi, size: 16, color: colors.textSecondary),
              const SizedBox(width: Spacing.sm),
              Flexible(
                child: Text(
                  host.hasAddress
                      ? 'Keep this phone and the computer on the same Wi-Fi'
                      : 'Connect to Wi-Fi first',
                  textAlign: TextAlign.center,
                  style: AppType.caption.copyWith(color: colors.textSecondary),
                ),
              ),
            ],
          ),
          const Spacer(),
          _moreWays(colors),
          const SizedBox(height: Spacing.lg),
        ],
      ),
    );
  }

  Widget _moreWays(AppColors colors) => AppCard(
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
              horizontal: Spacing.md + 6, vertical: Spacing.sm),
          title: Text('More ways to sync', style: AppType.title),
          subtitle: Text('Phone to phone, or a backup file',
              style: AppType.caption.copyWith(color: colors.textSecondary)),
          trailing: Icon(Icons.chevron_right, color: colors.textSecondary),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => SyncScreen(engine: widget.engine),
            ),
          ),
        ),
      );

  // ---- Active -----------------------------------------------------------

  Widget _active(LanHostController host, AppColors colors) {
    final elapsed = host.codeAt == null
        ? 0
        : DateTime.now().difference(host.codeAt!).inSeconds;
    final left = (_pairingSeconds - elapsed).clamp(0, _pairingSeconds);
    return Stack(
      children: [
        Positioned.fill(
          bottom: 110,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Spacing.screen),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _statusChip(host, colors),
                const SizedBox(height: Spacing.md + 2),
                _addressCard(host, colors),
                const SizedBox(height: Spacing.md),
                _codeCard(host, colors, left),
                const SizedBox(height: Spacing.md),
                _scanCard(colors),
                const SizedBox(height: Spacing.lg + 6),
                _devicesCard(host, colors),
              ],
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 120,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    colors.background.withValues(alpha: 0),
                    colors.background,
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: Spacing.screen,
          right: Spacing.screen,
          bottom: Spacing.xl + 4,
          child: SizedBox(
            height: 54,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: colors.expense,
                side: BorderSide(color: colors.expense.withValues(alpha: 0.4)),
                shape: const StadiumBorder(),
              ),
              onPressed: () => host.stop(),
              icon: const Icon(Icons.stop_circle_outlined, size: 16),
              label: Text('Stop', style: AppType.button),
            ),
          ),
        ),
      ],
    );
  }

  Widget _statusChip(LanHostController host, AppColors colors) => Align(
        alignment: Alignment.centerLeft,
        child: Container(
          height: 30,
          padding: const EdgeInsets.symmetric(
              horizontal: Spacing.md, vertical: Spacing.xs),
          decoration: BoxDecoration(
            color: colors.income.withValues(alpha: 0.12),
            borderRadius: Radii.chipRadius,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: colors.income,
                  borderRadius: Radii.chipRadius,
                ),
              ),
              const SizedBox(width: Spacing.sm),
              Text(
                'Ready · ${host.networkName.isEmpty ? 'Wi-Fi' : host.networkName}',
                style: AppType.caption.copyWith(color: colors.income),
              ),
            ],
          ),
        ),
      );

  Widget _addressCard(LanHostController host, AppColors colors) {
    final url = host.url ?? '';
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Open this on your computer',
              style: AppType.caption.copyWith(color: colors.textSecondary)),
          const SizedBox(height: Spacing.xs),
          Row(
            children: [
              Expanded(
                child: SelectableText(
                  url,
                  style: AppType.statValue.copyWith(
                    fontSize: 22,
                    height: 28 / 22,
                    letterSpacing: -0.5,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Copy address',
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: url));
                  ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Address copied')));
                },
                icon: const Icon(Icons.copy_all_outlined),
                color: colors.textSecondary,
              ),
              IconButton(
                tooltip: 'Share address',
                onPressed: () =>
                    SharePlus.instance.share(ShareParams(text: url)),
                icon: const Icon(Icons.ios_share_outlined),
                color: colors.textSecondary,
              ),
            ],
          ),
          const SizedBox(height: Spacing.sm + 6),
          Center(
            child: Container(
              width: 148,
              height: 148,
              padding: const EdgeInsets.all(Spacing.md),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: Radii.cardLargeRadius,
              ),
              child: QrImageView(data: url, size: 124),
            ),
          ),
        ],
      ),
    );
  }

  Widget _codeCard(LanHostController host, AppColors colors, int left) {
    final shown = formatLanCode(host.code ?? '');
    final minutes = left ~/ 60;
    final seconds = (left % 60).toString().padLeft(2, '0');
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('Pairing code',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        AppType.caption.copyWith(color: colors.textSecondary)),
              ),
              const SizedBox(width: Spacing.sm),
              Flexible(
                child: Text('Expires in $minutes:$seconds',
                    maxLines: 1,
                    textAlign: TextAlign.right,
                    overflow: TextOverflow.ellipsis,
                    style:
                        AppType.caption.copyWith(color: colors.textSecondary)),
              ),
            ],
          ),
          const SizedBox(height: Spacing.sm - 2),
          Row(
            children: [
              Expanded(
                child: Text(
                  shown,
                  style: AppType.statValue.copyWith(
                    fontSize: 36,
                    height: 44 / 36,
                    letterSpacing: 2,
                  ),
                ),
              ),
              SizedBox(
                width: 46,
                height: 46,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: left / _pairingSeconds,
                        backgroundColor:
                            colors.cardBorder.withValues(alpha: 0.25),
                        color: colors.accent,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Get a new code',
                      onPressed: () => host.newCode(),
                      icon: Icon(Icons.refresh, size: 18, color: colors.accent),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                          width: 46, height: 46),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _scanCard(AppColors colors) => AppCard(
        child: SizedBox(
          height: 56,
          child: Row(
            children: [
              Icon(Icons.qr_code_scanner_outlined, color: colors.textSecondary),
              const SizedBox(width: Spacing.md),
              Expanded(
                child: Text('Scan the computer’s QR', style: AppType.body),
              ),
              IconButton(
                tooltip: 'Scan the computer’s QR',
                onPressed: _scanQr,
                icon: Icon(Icons.chevron_right, color: colors.textSecondary),
              ),
            ],
          ),
        ),
      );

  Widget _devicesCard(LanHostController host, AppColors colors) {
    final connected = host.sessions;
    final trusted = host.trusted;
    final rows = <Widget>[];
    if (connected.isEmpty && trusted.isEmpty) {
      rows.add(Padding(
        padding: const EdgeInsets.symmetric(vertical: Spacing.sm),
        child: Text('No devices connected',
            style: AppType.caption.copyWith(color: colors.textSecondary)),
      ));
    }
    for (final d in trusted) {
      rows.add(_deviceRow(
        colors: colors,
        name: d.label,
        detail: '${_browserLabel(d.label)} · ${_trustLabel(d)}',
        onRemove: () => _confirmRemove(d.label, () => host.forget(d.id)),
        tooltip: 'Remove ${d.label}',
      ));
    }
    for (final s in connected) {
      if (trusted.any((d) => d.id == s.deviceId)) continue;
      rows.add(_deviceRow(
        colors: colors,
        name: 'This computer',
        detail: 'This session only',
        onRemove: () =>
            _confirmRemove('This computer', () => host.disconnect(s.sid)),
        tooltip: 'Disconnect this computer',
      ));
    }
    if (trusted.isNotEmpty) {
      rows.add(Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          onPressed: () => host.forgetAll(),
          child: Text('Forget all', style: AppType.caption),
        ),
      ));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Connected devices', style: AppType.title),
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: connected.isEmpty && trusted.isEmpty ? 40 : 56,
          ),
          child: SingleChildScrollView(child: Column(children: rows)),
        ),
      ],
    );
  }

  Widget _deviceRow({
    required AppColors colors,
    required String name,
    required String detail,
    required VoidCallback onRemove,
    required String tooltip,
  }) =>
      Container(
        margin: const EdgeInsets.only(bottom: Spacing.sm),
        padding: const EdgeInsets.fromLTRB(
            Spacing.md, Spacing.sm, Spacing.xs, Spacing.sm),
        decoration: BoxDecoration(
          color: colors.card,
          border: Border.all(color: colors.cardBorder),
          borderRadius: Radii.cardLargeRadius,
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: colors.accent.withValues(alpha: 0.14),
                borderRadius: Radii.iconRadius,
              ),
              child: Icon(Icons.laptop_mac_outlined,
                  size: 20, color: colors.accent),
            ),
            const SizedBox(width: Spacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: AppType.body),
                  Text(detail,
                      style: AppType.caption
                          .copyWith(color: colors.textSecondary)),
                ],
              ),
            ),
            IconButton(
              tooltip: tooltip,
              onPressed: onRemove,
              icon: Icon(Icons.delete_outline, color: colors.expense),
            ),
          ],
        ),
      );

  String _browserLabel(String label) =>
      label.contains(' on ') ? label.split(' on ').first : label;

  String _trustLabel(LanTrustedDevice device) {
    final days = device.trustedUntil.difference(device.pairedAt).inDays;
    return days >= 29 ? 'Trusted for 30 days' : 'This session only';
  }

  Future<void> _confirmRemove(String name, VoidCallback remove) async {
    final colors = AppColors.of(context);
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: colors.card,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(Radii.sheet)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(Spacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Remove $name?', style: AppType.title),
              const SizedBox(height: Spacing.sm),
              Text('It will need the pairing code again.',
                  style:
                      AppType.body.copyWith(color: colors.textSecondary)),
              const SizedBox(height: Spacing.lg),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: colors.expense,
                  foregroundColor: colors.onAccent,
                ),
                onPressed: () => Navigator.of(context).pop(true),
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('Remove'),
                ),
              ),
              const SizedBox(height: Spacing.sm),
              OutlinedButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child: Text('Cancel'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (confirmed == true && mounted) remove();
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
