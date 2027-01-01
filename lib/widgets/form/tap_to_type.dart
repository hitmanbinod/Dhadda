import 'package:flutter/widgets.dart';

/// Makes a whole row open the keyboard of the text field inside it, not just
/// the thin line of text. Taps on the field or on a button in the row still go
/// to them, and a row without a field is left alone.
class TapToType extends StatefulWidget {
  const TapToType({super.key, required this.child});

  final Widget child;

  /// The same from a button: [context] is anywhere inside the row.
  static void open(BuildContext context) =>
      context.findAncestorStateOfType<_TapToTypeState>()?._open();

  @override
  State<TapToType> createState() => _TapToTypeState();
}

class _TapToTypeState extends State<TapToType> {
  void _open() {
    EditableTextState? field;
    void visit(Element e) {
      if (field != null) return;
      if (e is StatefulElement && e.state is EditableTextState) {
        field = e.state as EditableTextState;
      } else {
        e.visitChildren(visit);
      }
    }

    context.visitChildElements(visit);
    // Also brings back a keyboard that Back closed while the field kept the
    // focus.
    field?.requestKeyboard();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    behavior: HitTestBehavior.opaque,
    excludeFromSemantics: true,
    onTap: _open,
    child: widget.child,
  );
}
