import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import 'auth_hero_panel.dart';

class AuthPageLayout extends HookWidget {
  const AuthPageLayout({
    super.key,
    required this.child,
    this.padding = AppDimensions.paddingFormDesktop,
    this.centerVertically = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  final bool centerVertically;

  @override
  Widget build(BuildContext context) {
    final contentKey = useMemoized(() => GlobalKey());

    final content = KeyedSubtree(
      key: contentKey,
      child: _ScrollableContent(
        padding: padding,
        centerVertically: centerVertically,
        child: child,
      ),
    );

    return Scaffold(
      backgroundColor: AppColors.of(context).background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isDesktop =
                constraints.maxWidth > AppDimensions.breakpointTablet;

            return Center(
              child: isDesktop
                  ? _DesktopSplitCard(child: content)
                  : ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: AppDimensions.maxWidthCompact,
                      ),
                      child: content,
                    ),
            );
          },
        ),
      ),
    );
  }
}

class _DesktopSplitCard extends StatelessWidget {
  const _DesktopSplitCard({required this.child});

  static const double _maxHeight = 700;
  static const int _formFlex = 5;
  static const int _heroFlex = 6;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return ConstrainedBox(
      constraints: const BoxConstraints(
        maxWidth: AppDimensions.maxWidthDesktop,
        maxHeight: _maxHeight,
      ),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: AppDimensions.borderRadius3xl,
          border: Border.all(color: colors.border),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.06),
              blurRadius: 32,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(flex: _formFlex, child: child),
            const Expanded(flex: _heroFlex, child: AuthHeroPanel()),
          ],
        ),
      ),
    );
  }
}

class _ScrollableContent extends StatelessWidget {
  const _ScrollableContent({
    required this.padding,
    required this.centerVertically,
    required this.child,
  });

  final EdgeInsetsGeometry padding;
  final bool centerVertically;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scrollView = SingleChildScrollView(
      padding: padding,
      child: ConstrainedBox(
        constraints:
            const BoxConstraints(maxWidth: AppDimensions.maxWidthCompact),
        child: child,
      ),
    );

    return centerVertically ? Center(child: scrollView) : scrollView;
  }
}