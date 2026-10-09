import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../theme/app_colors.dart';
import '../theme/app_typography.dart';

/// Unified scaffold wrapper used by all pages in MediOps.
///
/// Provides a consistent AppBar, background color, safe area,
/// and optional back button for nested flows.
class AppScaffold extends StatelessWidget {
  const AppScaffold({
    super.key,
    required this.title,
    required this.body,
    this.showBackButton = false,
    this.onBackPressed,
    this.actions,
    this.showAppBar = true,
    this.floatingActionButton,
    this.drawer,
    this.bottomNavigationBar,
  });

  final String title;
  final Widget body;
  final bool showBackButton;
  final VoidCallback? onBackPressed;
  final List<Widget>? actions;
  final bool showAppBar;
  final Widget? floatingActionButton;
  final Widget? drawer;
  final Widget? bottomNavigationBar;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return Scaffold(
      backgroundColor: colors.background,
      drawer: drawer,
      floatingActionButton: floatingActionButton,
      bottomNavigationBar: bottomNavigationBar,
      appBar: showAppBar
          ? AppBar(
              title: Text(
                title,
                style: AppTypography.heading3(context),
              ),
              centerTitle: false,
              backgroundColor: colors.surface,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              scrolledUnderElevation: 0.5,
              leading: showBackButton
                  ? IconButton(
                      icon: const Icon(LucideIcons.arrowLeft),
                      onPressed:
                          onBackPressed ?? () => Navigator.maybePop(context),
                    )
                  : null,
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(1),
                child: Divider(height: 1, color: colors.border),
              ),
              actions: actions,
            )
          : null,
      body: SafeArea(child: body),
    );
  }
}