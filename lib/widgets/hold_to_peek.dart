import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../gestures.dart';
import '../store.dart';
import '../theme/haptics.dart';

/// Around an eye: while amounts are hidden, holding it shows them until it is
/// let go. A tap is still the eye's own, and nothing is saved.
class HoldToPeek extends StatefulWidget {
  const HoldToPeek({super.key, required this.store, required this.child});

  final ExpenseStore store;
  final Widget child;

  /// Sooner than a long press elsewhere: nothing else waits for this one.
  static const Duration hold = Duration(milliseconds: 220);

  @override
  State<HoldToPeek> createState() => _HoldToPeekState();
}

class _HoldToPeekState extends State<HoldToPeek> {
  void _start(LongPressStartDetails _) {
    if (!widget.store.hidesAmounts || !Gestures.peek.value) return;
    Haptics.selection();
    widget.store.peek(true);
  }

  void _stop() => widget.store.peek(false);

  @override
  void dispose() {
    // Taken away under the finger: after this frame, since it tells the page.
    final store = widget.store;
    if (store.peeking) {
      WidgetsBinding.instance.addPostFrameCallback((_) => store.peek(false));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RawGestureDetector(
    gestures: {
      LongPressGestureRecognizer:
          GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
            () => LongPressGestureRecognizer(duration: HoldToPeek.hold),
            (press) => press
              ..onLongPressStart = _start
              ..onLongPressUp = _stop
              ..onLongPressCancel = _stop,
          ),
    },
    excludeFromSemantics: true,
    child: TooltipTheme(
      // The name of the button would come up over the amounts.
      data: TooltipTheme.of(context)
          .copyWith(triggerMode: TooltipTriggerMode.manual),
      child: widget.child,
    ),
  );
}
