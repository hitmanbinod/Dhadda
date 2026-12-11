import 'package:flutter/widgets.dart';

import '../theme/tokens.g.dart';

/// Caps content width on wide (desktop) screens so rows don't stretch
/// edge-to-edge, while phones keep comfortable 16dp margins.
const double kPageMaxWidth = 960.0;
const double kPageMargin = 16.0;

// Wide layouts keep the NavigationRail and their existing clearances.
const double _wideScrollPad = 90.0;
const double _widePinnedPad = 8.0;

/// The system's bottom inset, read from the view: the `MediaQuery` copy
/// changes on every frame while the keyboard moves, which would rebuild each
/// tab that asks.
double _systemBottom(BuildContext context) {
  final view = View.of(context);
  return view.viewPadding.bottom / view.devicePixelRatio;
}

/// Bottom breathing room for tab scroll views. On phones the floating bar
/// overlays the body, so clear its height, bottom margin, system inset and
/// an extra gap above the last tappable row. Wide layouts keep the rail.
double tabScrollBottomPadding(BuildContext context) {
  final wide = MediaQuery.widthOf(context) > 900;
  if (wide) return _wideScrollPad;
  final systemBottom = _systemBottom(context);
  return systemBottom +
      DesignTokens.navHeight +
      DesignTokens.navBottomMargin +
      DesignTokens.navScrollPad;
}

/// Bottom gap for controls pinned under one-handed mode. They sit above the
/// floating bar, with its height, bottom margin and system inset cleared.
double oneHandedBottomPadding(BuildContext context) {
  if (MediaQuery.widthOf(context) > 900) return _widePinnedPad;
  final systemBottom = _systemBottom(context);
  return systemBottom +
      DesignTokens.navHeight +
      DesignTokens.navBottomMargin +
      DesignTokens.navPinnedPad;
}

/// Full padding for scrollable pages (ListView etc).
EdgeInsets pageInsets(BuildContext context, {double vertical = 16}) {
  final w = MediaQuery.widthOf(context);
  final gutter = w > kPageMaxWidth + kPageMargin * 2
      ? (w - kPageMaxWidth) / 2
      : kPageMargin;
  return EdgeInsets.fromLTRB(gutter, vertical, gutter, vertical);
}

/// Extra horizontal margin for pages whose children already carry
/// their own 16dp padding (avoids doubling it on desktop).
double pageGutter(BuildContext context) {
  final w = MediaQuery.widthOf(context);
  return w > kPageMaxWidth + kPageMargin * 2 ? (w - kPageMaxWidth) / 2 : 0;
}
