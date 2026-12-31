// A QR card held up to be scanned. With more than one, a swipe shows the next,
// in the order of the QR cards page. It never touches the phone's brightness,
// and it closes when the app is left, so the next opening starts on the page
// the card was opened from.
import 'package:flutter/material.dart';

import '../qr_cards.dart';
import '../theme/haptics.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../widgets/page_dots.dart';
import '../widgets/page_top_bar.dart';
import '../widgets/qr_card_face.dart';

class QrCardViewerScreen extends StatefulWidget {
  final List<QrCard> cards;

  /// The card that shows first.
  final int first;

  const QrCardViewerScreen({super.key, required this.cards, this.first = 0});

  @override
  State<QrCardViewerScreen> createState() => _QrCardViewerScreenState();
}

class _QrCardViewerScreenState extends State<QrCardViewerScreen>
    with WidgetsBindingObserver {
  /// As wide as the card grows on a tablet.
  static const double _maxWidth = 400;

  late final _pages = PageController(initialPage: widget.first);
  late int _shown = widget.first;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pages.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Not `inactive`: pulling down the notification shade keeps the card.
    if (state != AppLifecycleState.paused || !mounted) return;
    final route = ModalRoute.of(context);
    // No animation: nobody is looking.
    if (route != null && route.isActive && !route.isFirst) {
      Navigator.of(context).removeRoute(route);
    }
  }

  Widget _card(QrCard card) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        Spacing.screen,
        Spacing.sm,
        Spacing.screen,
        Spacing.xl,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: _maxWidth),
        child: QrCardFace.open(card: card),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final cards = widget.cards;
    return Scaffold(
      backgroundColor: AppColors.of(context).background,
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            const PageTopBar.round(),
            Expanded(
              child: PageView.builder(
                key: const Key('qr-viewer-pages'),
                controller: _pages,
                physics: cards.length == 1
                    ? const NeverScrollableScrollPhysics()
                    : null,
                itemCount: cards.length,
                onPageChanged: (i) {
                  Haptics.selection();
                  setState(() => _shown = i);
                },
                itemBuilder: (context, i) => Semantics(
                  container: true,
                  label: cards.length == 1
                      ? null
                      : 'Card ${i + 1} of ${cards.length}',
                  child: _card(cards[i]),
                ),
              ),
            ),
            if (cards.length > 1)
              Padding(
                padding: const EdgeInsets.only(bottom: Spacing.xl),
                child: PageDots(count: cards.length, active: _shown),
              ),
          ],
        ),
      ),
    );
  }
}
