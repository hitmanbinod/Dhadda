import 'package:flutter/material.dart';

/// Tracking of the hide-amounts dots, in em. The dot glyph's own side
/// bearings leave the four dots too far apart in most system fonts; this
/// draws them closer without changing their size. Font-independent, so the
/// dots read the same on every phone.
const double hiddenDotTracking = -0.12;

final RegExp _dotRun = RegExp('•+');

/// A drop-in [Text] for any string that may hold a masked amount
/// ([hiddenMoney] / [moneyOrHidden]). Unmasked strings render exactly like
/// [Text]; each run of dots is drawn with [hiddenDotTracking].
class MoneyLabel extends StatelessWidget {
  const MoneyLabel(
    this.data, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
    this.textAlign,
    this.softWrap,
    this.textScaler,
  });

  final String data;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final TextAlign? textAlign;
  final bool? softWrap;
  final TextScaler? textScaler;

  @override
  Widget build(BuildContext context) {
    if (!data.contains('•')) {
      return Text(
        data,
        style: style,
        maxLines: maxLines,
        overflow: overflow,
        textAlign: textAlign,
        softWrap: softWrap,
        textScaler: textScaler,
      );
    }
    final fontSize =
        style?.fontSize ?? DefaultTextStyle.of(context).style.fontSize ?? 14;
    return Text.rich(
      maskedSpan(data, fontSize),
      style: style,
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
      softWrap: softWrap,
      textScaler: textScaler,
    );
  }
}

/// [text] as spans with every run of dots tightened. The last dot of a run
/// keeps normal tracking so the gap after it is unchanged.
TextSpan maskedSpan(String text, double fontSize, {TextStyle? style}) {
  final tight = TextStyle(letterSpacing: fontSize * hiddenDotTracking);
  final children = <InlineSpan>[];
  var at = 0;
  for (final m in _dotRun.allMatches(text)) {
    if (m.start > at) children.add(TextSpan(text: text.substring(at, m.start)));
    final run = m.group(0)!;
    if (run.length > 1) {
      children.add(
        TextSpan(text: run.substring(0, run.length - 1), style: tight),
      );
    }
    children.add(const TextSpan(text: '•'));
    at = m.end;
  }
  if (at < text.length) children.add(TextSpan(text: text.substring(at)));
  return TextSpan(style: style, children: children);
}
