import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../onboarding/presentation/cubits/onboarding_cubit.dart';
import '../../../privacy/presentation/cubits/privacy_config_cubit.dart';
import '../../infrastructure/federated/google_sign_in_service.dart';
import '../cubits/auth_cubit.dart';
import '../cubits/auth_state.dart';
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

    Future<void> onGooglePressed() async {
      final result = await serviceLocator<GoogleSignInService>().start();
      if (!context.mounted) return;
      // En el móvil el regreso llega aquí mismo; se procesa en la ruta de regreso.
      if (result case Success(value: final query?)) {
        context.go(
          Uri(path: GoogleSignInService.callbackPath, queryParameters: query)
              .toString(),
        );
        return;
      }
      if (result is FailureResult) {
        ShadToaster.of(context).show(
          const ShadToast.destructive(
            title: Text('No se pudo iniciar con Google'),
            description: Text('Revisa tu conexión y vuelve a intentarlo.'),
          ),
        );
      }
    }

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
                    ?currentChild,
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
          BlocBuilder<AuthCubit, AuthState>(
            builder: (context, authState) {
              if (authState is MfaChallengeRequired) {
                return const SizedBox.shrink();
              }
              return SocialSignInFooter(onGooglePressed: onGooglePressed);
            },
          ),
        ],
      ),
    );
  }
}