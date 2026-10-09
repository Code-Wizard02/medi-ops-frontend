import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../onboarding/presentation/cubits/onboarding_cubit.dart';
import '../../../privacy/presentation/cubits/privacy_config_cubit.dart';
import '../cubits/register_cubit.dart';
import '../widgets/auth_header_widget.dart';
import '../widgets/auth_page_layout.dart';
import '../widgets/auth_tab_selector.dart';
import '../widgets/login_form_widget.dart';
import '../widgets/register_form_widget.dart';
import '../widgets/social_sign_in_footer.dart';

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
    final l10n = AppLocalizations.of(context)!;

    final tabSelector = AuthTabSelector(
      selectedIndex: selectedTabIndex.value,
      onChanged: (index) => selectedTabIndex.value = index,
      labels: [l10n.signInTab, l10n.signUpTab],
    );

    void onGooglePressed() {}

    return AuthPageLayout(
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
                      child: LoginFormWidget(tabSelector: tabSelector),
                    )
                  : KeyedSubtree(
                      key: const ValueKey('register'),
                      child: RegisterFormWidget(tabSelector: tabSelector),
                    ),
            ),
          ),
          SocialSignInFooter(onGooglePressed: onGooglePressed),
        ],
      ),
    );
  }
}