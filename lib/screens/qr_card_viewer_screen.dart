// One QR card held up to be scanned. It never touches the phone's brightness,
// and it closes when the app is left, so the next opening starts on the page
// the card was opened from.
import 'package:flutter/material.dart';

import '../qr_cards.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';
import '../widgets/page_top_bar.dart';
import '../widgets/qr_card_face.dart';

class QrCardViewerScreen extends StatefulWidget {
  final QrCard card;

  const QrCardViewerScreen({super.key, required this.card});

  @override
  State<QrCardViewerScreen> createState() => _QrCardViewerScreenState();
}

class _QrCardViewerScreenState extends State<QrCardViewerScreen>
    with WidgetsBindingObserver {
  /// As wide as the card grows on a tablet.
  static const double _maxWidth = 400;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.of(context).background,
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            const PageTopBar.round(),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    Spacing.screen,
                    Spacing.sm,
                    Spacing.screen,
                    Spacing.xl,
                  ),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: _maxWidth),
                    child: QrCardFace.open(card: widget.card),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
