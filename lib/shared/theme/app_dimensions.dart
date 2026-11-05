import 'package:flutter/material.dart';

/// Global spacing, sizing, and radius tokens for the MediOps design system.
///
/// Usage: `AppDimensions.space16`, `AppDimensions.radiusMd`, etc.
/// All UI code MUST use these constants instead of inline numeric values.
abstract final class AppDimensions {
  // ─────────────────────── Spacing Scale ───────────────────────
  static const double space2 = 2;
  static const double space4 = 4;
  static const double space6 = 6;
  static const double space8 = 8;
  static const double space10 = 10;
  static const double space12 = 12;
  static const double space16 = 16;
  static const double space20 = 20;
  static const double space24 = 24;
  static const double space32 = 32;
  static const double space40 = 40;
  static const double space48 = 48;
  static const double space56 = 56;
  static const double space64 = 64;

  // ─────────────────────── Border Radius ──────────────────────
  static const double radiusSm = 6;
  static const double radiusMd = 8;
  static const double radiusLg = 12;
  static const double radiusXl = 16;
  static const double radius2xl = 20;
  static const double radius3xl = 24;
  static const double radiusFull = 999;

  /// Pre-built [BorderRadius] objects for convenience.
  static final BorderRadius borderRadiusSm = BorderRadius.circular(radiusSm);
  static final BorderRadius borderRadiusMd = BorderRadius.circular(radiusMd);
  static final BorderRadius borderRadiusLg = BorderRadius.circular(radiusLg);
  static final BorderRadius borderRadiusXl = BorderRadius.circular(radiusXl);
  static final BorderRadius borderRadius2xl = BorderRadius.circular(radius2xl);
  static final BorderRadius borderRadius3xl = BorderRadius.circular(radius3xl);

  // ─────────────────────── Max Content Width ──────────────────
  static const double maxWidthCompact = 420;
  static const double maxWidthForm = 500;
  static const double maxWidthMedium = 600;
  static const double maxWidthWide = 800;
  static const double maxWidthDesktop = 1000;

  // ─────────────────────── Breakpoints ────────────────────────
  static const double breakpointMobile = 600;
  static const double breakpointTablet = 800;
  static const double breakpointDesktop = 1200;

  // ─────────────────────── Icon Sizes ─────────────────────────
  static const double iconSm = 16;
  static const double iconMd = 20;
  static const double iconLg = 24;
  static const double iconXl = 32;
  static const double iconHero = 56;

  // ─────────────────────── Responsive Helpers ─────────────────
  /// Devuelve el tamaño adecuado dependiendo de si es móvil o escritorio.
  static double responsiveSize(
    BuildContext context, {
    required double mobile,
    required double desktop,
  }) {
    final isMobile = MediaQuery.of(context).size.width < 768;
    return isMobile ? mobile : desktop;
  }

  // ─────────────────────── Elevation ──────────────────────────
  static const double elevationNone = 0;
  static const double elevationSm = 1;
  static const double elevationMd = 2;
  static const double elevationLg = 4;

  // ─────────────────────── Button Heights ─────────────────────
  static const double buttonHeight = 48;
  static const double buttonHeightLg = 56;

  // ─────────────────────── SizedBox Gaps (convenience) ────────
  static const gap2 = SizedBox(height: space2);
  static const gap4 = SizedBox(height: space4);
  static const gap6 = SizedBox(height: space6);
  static const gap8 = SizedBox(height: space8);
  static const gap10 = SizedBox(height: space10);
  static const gap12 = SizedBox(height: space12);
  static const gap16 = SizedBox(height: space16);
  static const gap20 = SizedBox(height: space20);
  static const gap24 = SizedBox(height: space24);
  static const gap32 = SizedBox(height: space32);
  static const gap40 = SizedBox(height: space40);
  static const gap48 = SizedBox(height: space48);
  static const gap64 = SizedBox(height: space64);

  /// Horizontal gaps.
  static const hGap4 = SizedBox(width: space4);
  static const hGap8 = SizedBox(width: space8);
  static const hGap12 = SizedBox(width: space12);
  static const hGap16 = SizedBox(width: space16);
  static const hGap24 = SizedBox(width: space24);

  // ─────────────────────── Page Padding ───────────────────────
  static const EdgeInsets paddingPage = EdgeInsets.symmetric(
    horizontal: space24,
    vertical: space24,
  );
  static const EdgeInsets paddingCard = EdgeInsets.all(space24);
  static const EdgeInsets paddingCardCompact = EdgeInsets.all(space16);
  static const EdgeInsets paddingSection = EdgeInsets.symmetric(
    horizontal: space24,
    vertical: space32,
  );
  static const EdgeInsets paddingFormDesktop = EdgeInsets.symmetric(
    horizontal: space48,
    vertical: space24,
  );
}
