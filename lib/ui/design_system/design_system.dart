/// Sistema de diseño de MediOps: tokens, navegación de vidrio, botones, hojas, diálogos,
/// toasts y transiciones.
///
/// Todo se lee de un [UiTheme] por medio de `context.ui`; la marca clínica está en
/// `lib/ui/clinic_theme.dart`. Origen y licencias en `NOTICE.md` de esta carpeta.
library;

// Labels (server enums -> readable Spanish, rolLegible, iniciales)
export 'labels.dart';

// Tokens & theme
export 'tokens/build_theme.dart';
export 'tokens/ui_colors.dart';
export 'tokens/ui_effects.dart';
export 'tokens/ui_layout.dart';
export 'tokens/ui_motion.dart';
export 'tokens/ui_shape.dart';
export 'tokens/ui_text_scale.dart';
export 'tokens/ui_theme.dart';
export 'tokens/ui_tone.dart';
export 'tokens/ui_typography.dart';

// Transitions
export 'transitions/page_transitions.dart' show UiPageTransitionsBuilder;
export 'transitions/rise.dart';
export 'transitions/screen_switcher.dart';

// Widgets
export 'widgets/brand.dart';
export 'widgets/buttons.dart';
export 'widgets/inputs.dart';
export 'widgets/layout.dart';
export 'widgets/lists.dart';
export 'widgets/pressable.dart';
export 'widgets/status.dart';
export 'widgets/surfaces.dart';
export 'widgets/text_widgets.dart' show UiRollingText, UiMarqueeText;

// Navigation
export 'navigation/nav_bar.dart';
export 'navigation/nav_rail.dart';
export 'navigation/nav_sidebar.dart';
export 'navigation/shell.dart';

// Overlays
export 'overlays/dialogs.dart';
export 'overlays/edge_blur.dart';
export 'overlays/glass_routes.dart';
export 'overlays/sheet.dart';
export 'overlays/toast.dart';
