import 'package:flutter/widgets.dart';

import 'ui_theme.dart';
import 'ui_tone.dart';

/// The single text scale of the app. A title always weighs more than its
/// support text. Read it with `context.ui.text`.
///
/// | style     | size / weight | use                             |
/// |-----------|---------------|---------------------------------|
/// | [screen]  | 24 / 800      | screen title                    |
/// | [section] | 17 / 800      | section or sheet title          |
/// | [item]    | 15.5 / 700    | row or card title               |
/// | [body]    | 14.5 / 500    | running text                    |
/// | [support] | 13.5 / 600    | text under a title              |
/// | [meta]    | 12.5 / 600    | dates, authors                  |
/// | [group]   | 11.5 / 800    | small group heading (uppercase) |
/// | [figure]  | 28 / 800      | highlighted number              |
@immutable
class UiTextScale {
  const UiTextScale(this._ui);

  final UiTheme _ui;

  TextStyle _s(double size, FontWeight weight, double height, double spacing, Color color) => _ui
      .typography
      .strong(size, weight: weight, height: height, letterSpacing: spacing, color: color);

  TextStyle get screen => _s(24, FontWeight.w800, 1.2, -0.3, _ui.colors.text);
  TextStyle get section => _s(17, FontWeight.w800, 1.25, -0.1, _ui.colors.text);
  TextStyle get item => _s(15.5, FontWeight.w700, 1.3, 0, _ui.colors.text);
  TextStyle get body => _s(14.5, FontWeight.w500, 1.45, 0, uiBodyText(_ui.colors));
  TextStyle get support => _s(13.5, FontWeight.w600, 1.35, 0, _ui.colors.textSecondary);
  TextStyle get meta => _s(12.5, FontWeight.w600, 1.3, 0.1, _ui.colors.textTertiary);

  /// Render the text in uppercase (see [UiGroupLabel]).
  TextStyle get group => _s(11.5, FontWeight.w800, 1.2, 0.9, _ui.colors.textSecondary);
  TextStyle get figure => _s(28, FontWeight.w800, 1, -0.5, _ui.colors.text);
}

extension UiThemeText on UiTheme {
  UiTextScale get text => UiTextScale(this);
}

/// Small uppercase group heading ("PATIENTS", "TODAY") in the [UiTextScale.group] style.
class UiGroupLabel extends StatelessWidget {
  const UiGroupLabel(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) => Text(label.toUpperCase(), style: context.ui.text.group);
}
