import 'package:flutter/widgets.dart';

/// Width from which the window counts as "wide": side rail instead of bottom
/// bar, side panel instead of bottom sheet, toasts at the top right.
/// Same value as `kUiShellRailBreakpoint`.
const double kUiWideBreakpoint = 840;

/// Horizontal page padding on phones.
const double kUiPagePadding = 20;

/// Horizontal page padding on wide windows.
const double kUiPagePaddingWide = 32;

extension UiLayoutContext on BuildContext {
  /// True on wide windows ([kUiWideBreakpoint] and up).
  bool get uiWide => MediaQuery.sizeOf(this).width >= kUiWideBreakpoint;

  /// Horizontal page padding for the current window: 20 on phones, 32 on wide.
  double get uiPagePad => uiWide ? kUiPagePaddingWide : kUiPagePadding;
}
