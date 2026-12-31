// QR cards: the cards side by side, then the details and actions of the one in
// front. A card's image is only ever read from app storage.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../qr_cards.dart';
import '../store.dart';
import '../theme/app_icons.dart';
import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../theme/top_bar_tokens.dart';
import '../theme/typography.dart';
import '../widgets/app_snack_bar.dart';
import '../widgets/delete.dart';
import '../widgets/empty_state.dart';
import '../widgets/page_top_bar.dart';
import '../widgets/qr_card_face.dart';
import '../widgets/settings_row.dart';
import '../widgets/top_bar_action.dart';
import 'qr_card_editor_screen.dart';
import 'qr_card_viewer_screen.dart';

class QrCardsScreen extends StatefulWidget {
  final ExpenseStore store;

  const QrCardsScreen({super.key, required this.store});

  @override
  State<QrCardsScreen> createState() => _QrCardsScreenState();
}

class _QrCardsScreenState extends State<QrCardsScreen> {
  static const double _gap = Spacing.md;

  /// How much of the next card shows at the right edge.
  static const double _peek = 48;
  static const double _maxCard = 400;

  final ScrollController _scroll = ScrollController();
  final ScrollController _cards = ScrollController();

  /// Card ids from left to right, as [qrCardsInOrder] has them. Fixed
  /// while the page is open, so pinning never moves the card in front.
  List<String>? _order;
  int _front = 0;
  double _stride = 1;

  @override
  void initState() {
    super.initState();
    _cards.addListener(_onSwipe);
  }

  @override
  void dispose() {
    _scroll.dispose();
    _cards.dispose();
    super.dispose();
  }

  void _onSwipe() {
    final last = (_order?.length ?? 1) - 1;
    final front = (_cards.offset / _stride).round().clamp(0, math.max(0, last)).toInt();
    if (front == _front) return;
    Haptics.selection();
    setState(() => _front = front);
  }

  List<QrCard> _arranged() {
    final cards = widget.store.qrCards;
    final byId = {for (final c in cards) c.id: c};
    final known = _order;
    if (known == null) {
      _order = [for (final c in qrCardsInOrder(cards)) c.id];
    } else {
      final added = [
        for (final c in cards)
          if (!known.contains(c.id)) c.id,
      ];
      _order = [
        ...added,
        for (final id in known)
          if (byId.containsKey(id)) id,
      ];
      // A card just added, or brought back by Undo, comes to the front.
      if (added.isNotEmpty) {
        _front = 0;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && _cards.hasClients) _cards.jumpTo(0);
        });
      }
    }
    if (_front >= _order!.length) _front = math.max(0, _order!.length - 1);
    return [for (final id in _order!) byId[id]!];
  }

  Future<void> _push(Widget page) => Navigator.of(
    context,
  ).push<void>(MaterialPageRoute(builder: (_) => page));

  Future<void> _add() => _push(QrCardEditorScreen(store: widget.store));

  /// The card opens on its own page of the same row, so a swipe there shows
  /// its neighbours.
  Future<void> _open(QrCard card) {
    final cards = _arranged();
    return _push(
      QrCardViewerScreen(
        cards: cards,
        first: math.max(0, cards.indexWhere((c) => c.id == card.id)),
      ),
    );
  }

  Future<void> _delete(QrCard card) async {
    final ok = await showDeleteConfirm(
      context,
      title: 'Delete QR card',
      body: card.label,
    );
    if (ok && mounted) await deleteQrCardWithUndo(context, widget.store, card);
  }

  /// A tap on a card behind brings it to the front; on the front one, opens it.
  Future<void> _tapCard(int i, QrCard card) async {
    if (i == _front) {
      return _open(card);
    }
    final target = math.min(i * _stride, _cards.position.maxScrollExtent);
    final duration = Motion.of(context, Motion.slow);
    if (duration == Duration.zero) {
      _cards.jumpTo(target);
    } else {
      await _cards.animateTo(target, duration: duration, curve: Motion.ease);
    }
    // Where every card fits on the screen, nothing scrolls.
    if (mounted && i < _order!.length) setState(() => _front = i);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Scaffold(
      backgroundColor: colors.background,
      body: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          final cards = _arranged();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageTopBar.round(
                scrollController: _scroll,
                action: TopBarAction(
                  key: const Key('qr-add-card'),
                  icon: AppIcons.add,
                  tooltip: 'Add QR card',
                  onPressed: _add,
                  raised: true,
                ),
              ),
              Expanded(
                child: cards.isEmpty
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _title(colors),
                          Expanded(
                            child: EmptyStateFill(
                              icon: AppIcons.qr,
                              title: 'No QR cards yet',
                              message: 'Cards you add for payments show here.',
                              actionLabel: 'Add QR card',
                              actionIcon: AppIcons.add,
                              onAction: _add,
                              bottomInset: Spacing.xl,
                            ),
                          ),
                        ],
                      )
                    : SingleChildScrollView(
                        controller: _scroll,
                        padding: EdgeInsets.only(
                          bottom:
                              Spacing.xl + MediaQuery.paddingOf(context).bottom,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _title(colors),
                            _row(cards),
                            ..._details(cards[_front]),
                            const SizedBox(height: Spacing.lg),
                            ..._actions(cards[_front]),
                          ],
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _title(AppColors colors) => Padding(
    padding: const EdgeInsets.fromLTRB(
      Spacing.screen,
      Spacing.sm,
      Spacing.screen,
      Spacing.lg,
    ),
    child: Semantics(
      header: true,
      child: Text(
        'QR cards',
        style: AppType.largeTitle.copyWith(
          fontSize: TopBarTokens.smallTitleFontSize,
          fontWeight: TopBarTokens.titleWeight,
          letterSpacing: TopBarTokens.smallTitleLetterSpacing,
          color: colors.textPrimary,
        ),
      ),
    ),
  );

  Widget _row(List<QrCard> cards) => LayoutBuilder(
    builder: (context, box) {
      final room = box.maxWidth - Spacing.screen * 2;
      // One card alone ends on both page edges.
      final width = cards.length == 1
          ? math.min(room, _maxCard)
          : math.min(box.maxWidth - Spacing.screen - _gap - _peek, _maxCard);
      _stride = width + _gap;
      return SizedBox(
        height: QrCardFace.height,
        child: ListView.separated(
          controller: _cards,
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          physics: cards.length == 1
              ? const NeverScrollableScrollPhysics()
              : _CardPhysics(stride: _stride),
          padding: const EdgeInsets.symmetric(horizontal: Spacing.screen),
          itemCount: cards.length,
          separatorBuilder: (_, _) => const SizedBox(width: _gap),
          itemBuilder: (context, i) => SizedBox(
            key: Key('qr-card-${cards[i].id}'),
            width: width,
            child: Semantics(
              button: true,
              label: i == _front
                  ? 'Open QR code for ${cards[i].label}'
                  : cards[i].label,
              excludeSemantics: true,
              child: GestureDetector(
                onTap: () => _tapCard(i, cards[i]),
                child: QrCardFace(card: cards[i]),
              ),
            ),
          ),
        ),
      );
    },
  );

  List<Widget> _details(QrCard card) {
    final name = card.holder.trim();
    final number = card.accountNumber.trim();
    if (name.isEmpty && number.isEmpty) return const [];
    return [
      const SizedBox(height: Spacing.lg),
      if (name.isNotEmpty)
        _DetailRow(
          key: const Key('qr-account-name'),
          label: 'Account name',
          value: name,
        ),
      if (number.isNotEmpty)
        _DetailRow(
          key: const Key('qr-account-number'),
          label: 'Account number',
          value: number,
        ),
    ];
  }

  List<Widget> _actions(QrCard card) {
    final colors = AppColors.of(context);
    void pin(bool on) => on
        ? widget.store.pinQrCard(card.id)
        : widget.store.unpinQrCard(card.id);
    return [
      _ActionRow(
        key: const Key('qr-card-open'),
        icon: AppIcons.qr,
        label: 'Show full screen',
        trailing: const SettingsChevron(),
        onTap: () => _open(card),
      ),
      _ActionRow(
        key: const Key('qr-card-edit'),
        icon: AppIcons.edit,
        label: 'Edit card',
        trailing: const SettingsChevron(),
        onTap: () => _push(QrCardEditorScreen(store: widget.store, card: card)),
      ),
      MergeSemantics(
        child: _ActionRow(
          icon: AppIcons.pin,
          label: 'Pinned',
          caption: 'Opens from the Show QR shortcut',
          trailing: SettingsSwitchTheme(
            child: Switch(
              key: const Key('qr-card-pin'),
              value: card.isPinned,
              onChanged: pin,
            ),
          ),
          onTap: () => pin(!card.isPinned),
        ),
      ),
      _ActionRow(
        key: const Key('qr-card-delete'),
        icon: AppIcons.delete,
        label: 'Delete card',
        color: colors.expense,
        last: true,
        onTap: () => _delete(card),
      ),
    ];
  }
}

/// A hairline under a row, from [indent] to the screen's right edge.
class _RowLine extends StatelessWidget {
  const _RowLine({required this.indent});

  final double indent;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(left: indent),
    child: Container(height: 1, color: AppColors.of(context).hairline),
  );
}

/// One detail of the card in front. A tap anywhere on it copies [value] as it
/// was typed.
class _DetailRow extends StatelessWidget {
  const _DetailRow({super.key, required this.label, required this.value});

  final String label;
  final String value;

  void _copy(BuildContext context) {
    Haptics.tap();
    Clipboard.setData(ClipboardData(text: value));
    AppSnackBar.show(context, '$label copied');
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Semantics(
      button: true,
      label: 'Copy ${label.toLowerCase()}, $value',
      excludeSemantics: true,
      onTap: () => _copy(context),
      child: InkWell(
        onTap: () => _copy(context),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 51),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Spacing.screen,
                  vertical: Spacing.sm,
                ),
                child: Row(
                  children: [
                    Text(
                      label,
                      style: AppType.body.copyWith(color: colors.textSecondary),
                    ),
                    const SizedBox(width: Spacing.lg),
                    Expanded(
                      child: Text(
                        value,
                        textAlign: TextAlign.end,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.body.copyWith(
                          fontWeight: FontWeight.w500,
                          fontFeatures: AppType.tabular,
                          color: colors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: Spacing.md),
                    Icon(AppIcons.copy, size: 20, color: colors.textSecondary),
                  ],
                ),
              ),
            ),
            const _RowLine(indent: Spacing.screen),
          ],
        ),
      ),
    );
  }
}

/// One thing to do with the card in front.
class _ActionRow extends StatelessWidget {
  const _ActionRow({
    super.key,
    required this.icon,
    required this.label,
    this.caption,
    this.trailing,
    this.color,
    this.last = false,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String? caption;
  final Widget? trailing;
  final Color? color;
  final bool last;
  final VoidCallback onTap;

  static const double _icon = 24;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final ink = color ?? colors.textPrimary;
    return InkWell(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 63),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Spacing.screen,
                vertical: Spacing.sm,
              ),
              child: Row(
                children: [
                  Icon(icon, size: _icon, color: ink),
                  const SizedBox(width: Spacing.screen),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: AppType.body.copyWith(color: ink)),
                        if (caption != null)
                          Text(
                            caption!,
                            style: AppType.label.copyWith(
                              color: colors.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (trailing != null) ...[
                    const SizedBox(width: Spacing.md),
                    trailing!,
                  ],
                ],
              ),
            ),
          ),
          if (!last) const _RowLine(indent: Spacing.screen * 2 + _icon),
        ],
      ),
    );
  }
}

/// Settles a swipe with one card on the page's left edge.
class _CardPhysics extends ScrollPhysics {
  const _CardPhysics({required this.stride, super.parent});

  final double stride;

  @override
  _CardPhysics applyTo(ScrollPhysics? ancestor) =>
      _CardPhysics(stride: stride, parent: buildParent(ancestor));

  @override
  Simulation? createBallisticSimulation(
    ScrollMetrics position,
    double velocity,
  ) {
    final tolerance = toleranceFor(position);
    var page = position.pixels / stride;
    if (velocity < -tolerance.velocity) {
      page -= 0.5;
    } else if (velocity > tolerance.velocity) {
      page += 0.5;
    }
    final target = (page.roundToDouble() * stride).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if ((target - position.pixels).abs() < tolerance.distance) return null;
    return ScrollSpringSimulation(
      spring,
      position.pixels,
      target,
      velocity,
      tolerance: tolerance,
    );
  }

  @override
  bool get allowImplicitScrolling => false;
}
