import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../onboarding/presentation/cubits/onboarding_cubit.dart';
import '../../../privacy/presentation/cubits/privacy_config_cubit.dart';
import '../cubits/register_cubit.dart';
import '../widgets/auth_header_widget.dart';
import '../widgets/auth_hero_panel.dart';
import '../widgets/google_sign_in_button.dart';
import '../widgets/login_form_widget.dart';
import '../widgets/register_form_widget.dart';

class LoginPage extends StatelessWidget {
  const LoginPage({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => serviceLocator<RegisterCubit>()),
        BlocProvider(create: (_) => serviceLocator<OnboardingCubit>()),
        BlocProvider(
          create: (_) =>
              serviceLocator<PrivacyConfigCubit>()..fetchCurrentConfig(),
        ),
      ],
      child: const _AuthView(),
    );
  }
}

class _AuthView extends HookWidget {
  const _AuthView();

  @override
  Widget build(BuildContext context) {
    final selectedTabIndex = useState(0);
    final colors = AppColors.of(context);
    final l10n = AppLocalizations.of(context)!;

    void googleSignIn() {
      ShadToaster.of(context).show(
        const ShadToast(
          title: Text('Google Sign In'),
          description: Text('Próximamente...'),
        ),
      );
    }

    // ── Tab Selector ──
    Widget buildTabSelector() {
      return Container(
        decoration: BoxDecoration(
          color: colors.surfaceSubtle,
          borderRadius: AppDimensions.borderRadiusLg,
        ),
        padding: const EdgeInsets.all(AppDimensions.space4),
        child: Row(
          children: [
            _buildTab(
              context: context,
              label: l10n.signInTab,
              isSelected: selectedTabIndex.value == 0,
              onTap: () => selectedTabIndex.value = 0,
            ),
            _buildTab(
              context: context,
              label: l10n.signUpTab,
              isSelected: selectedTabIndex.value == 1,
              onTap: () => selectedTabIndex.value = 1,
            ),
          ],
        ),
      );
    }

    // ── Social Footer ──
    Widget buildSocialFooter() {
      return Column(
        children: [
          AppDimensions.gap32,
          Row(
            children: [
              Expanded(child: Divider(color: colors.border)),
              Padding(
                padding: const EdgeInsets.symmetric(
                    horizontal: AppDimensions.space16),
                child: Text(
                  l10n.orContinueWith,
                  style: AppTypography.caption(context),
                ),
              ),
              Expanded(child: Divider(color: colors.border)),
            ],
          ),
          AppDimensions.gap32,
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [GoogleSignInButton(onPressed: googleSignIn)],
          ),
        ],
      );
    }

    final formContent = SingleChildScrollView(
      padding: AppDimensions.paddingSection,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const AuthHeaderWidget(),
          AppDimensions.gap32,
          AnimatedSize(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOutCubicEmphasized,
            alignment: Alignment.topCenter,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              layoutBuilder: (currentChild, previousChildren) {
                return Stack(
                  alignment: Alignment.topCenter,
                  children: <Widget>[
                    ...previousChildren,
                    if (currentChild != null) currentChild,
                  ],
                );
              },
              child: selectedTabIndex.value == 0
                  ? KeyedSubtree(
                      key: const ValueKey('login'),
                      child: LoginFormWidget(tabSelector: buildTabSelector()),
                    )
                  : KeyedSubtree(
                      key: const ValueKey('register'),
                      child:
                          RegisterFormWidget(tabSelector: buildTabSelector()),
                    ),
            ),
          ),
          buildSocialFooter(),
        ],
      ),
    );

    return Scaffold(
      backgroundColor: colors.background,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isDesktop = constraints.maxWidth > AppDimensions.breakpointTablet;
          if (isDesktop) {
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppDimensions.maxWidthDesktop,
                  maxHeight: 700,
                ),
                child: Container(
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
                  clipBehavior: Clip.antiAlias,
                  child: Row(
                    children: [
                      Expanded(flex: 5, child: formContent),
                      const Expanded(flex: 6, child: AuthHeroPanel()),
                    ],
                  ),
                ),
              ),
            );
          }
          return Center(
            child: ConstrainedBox(
              constraints:
                  const BoxConstraints(maxWidth: AppDimensions.maxWidthCompact),
              child: formContent,
            ),
          );
        },
      ),
    );
  }

  Widget _buildTab({
    required BuildContext context,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    final colors = AppColors.of(context);

    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding:
              const EdgeInsets.symmetric(vertical: AppDimensions.space12),
          decoration: BoxDecoration(
            color: isSelected ? colors.surface : Colors.transparent,
            borderRadius: AppDimensions.borderRadiusMd,
            boxShadow: isSelected
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.04),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: AppTypography.labelLarge(context).copyWith(
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              color: isSelected ? colors.textHeading : colors.textMuted,
            ),
          ),
        ),
      ),
    );
  }
}
