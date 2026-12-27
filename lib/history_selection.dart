import 'package:flutter/material.dart';

/// The entries selected in History. Owned by the shell (the floating bar lives
/// there) and passed to the screen; selecting is simply having any.
class HistorySelection extends ChangeNotifier {
  final Set<String> _ids = <String>{};

  bool get active => _ids.isNotEmpty;
  int get count => _ids.length;
  Set<String> get ids => Set.unmodifiable(_ids);
  bool contains(String id) => _ids.contains(id);

  void toggle(String id) {
    if (!_ids.remove(id)) _ids.add(id);
    notifyListeners();
  }

  void selectAll(Iterable<String> ids) {
    _ids.addAll(ids);
    notifyListeners();
  }

  void clear() {
    if (_ids.isEmpty) return;
    _ids.clear();
    notifyListeners();
  }

  /// Drops every id not in [keep] without telling anyone, so it can run during
  /// a build. True when something went; call [announce] after the frame.
  bool prune(Set<String> keep) {
    final before = _ids.length;
    _ids.removeWhere((id) => !keep.contains(id));
    return _ids.length != before;
  }

  void announce() => notifyListeners();
}

/// Rebuilds only when what [select] reads changes, so selecting one row does
/// not rebuild the others.
class SelectionBuilder<T> extends StatefulWidget {
  const SelectionBuilder({
    super.key,
    required this.listenable,
    required this.select,
    required this.builder,
  });

  final Listenable listenable;
  final T Function() select;
  final Widget Function(BuildContext context, T value) builder;

  @override
  State<SelectionBuilder<T>> createState() => _SelectionBuilderState<T>();
}

class _SelectionBuilderState<T> extends State<SelectionBuilder<T>> {
  late T _value;

  void _changed() {
    if (widget.select() != _value) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    widget.listenable.addListener(_changed);
  }

  @override
  void didUpdateWidget(SelectionBuilder<T> old) {
    super.didUpdateWidget(old);
    if (old.listenable == widget.listenable) return;
    old.listenable.removeListener(_changed);
    widget.listenable.addListener(_changed);
  }

  @override
  void dispose() {
    widget.listenable.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _value = widget.select();
    return widget.builder(context, _value);
  }
}
