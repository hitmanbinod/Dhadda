import 'package:flutter/widgets.dart';

/// Room for whatever the keyboard covers beyond [covered], the space already
/// left at the bottom.
class KeyboardSpacer extends StatelessWidget {
  const KeyboardSpacer({super.key, this.covered = 0});

  final double covered;

  @override
  Widget build(BuildContext context) => KeyboardBuilder<double>(
    select: (height) => height > covered ? height - covered : 0,
    builder: (context, extra, _) => SizedBox(height: extra),
  );
}

/// Follows the keyboard without making anything else rebuild.
///
/// The keyboard moves over many frames. Reading it through `MediaQuery` high
/// in the tree rebuilds that whole subtree on every one of them, so this reads
/// the view itself and rebuilds only when what [select] returns changes.
class KeyboardBuilder<T> extends StatefulWidget {
  const KeyboardBuilder({
    super.key,
    required this.select,
    required this.builder,
    this.child,
  });

  /// Picks what matters from the keyboard height in logical pixels.
  final T Function(double height) select;
  final Widget Function(BuildContext context, T value, Widget? child) builder;

  /// Built once and handed to [builder] unchanged.
  final Widget? child;

  @override
  State<KeyboardBuilder<T>> createState() => _KeyboardBuilderState<T>();
}

class _KeyboardBuilderState<T> extends State<KeyboardBuilder<T>>
    with WidgetsBindingObserver {
  late T _value;

  T _read() {
    final view = View.of(context);
    return widget.select(view.viewInsets.bottom / view.devicePixelRatio);
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _value = _read();
  }

  @override
  void didUpdateWidget(covariant KeyboardBuilder<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    _value = _read();
  }

  @override
  void didChangeMetrics() {
    final next = _read();
    if (next != _value) setState(() => _value = next);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      widget.builder(context, _value, widget.child);
}
