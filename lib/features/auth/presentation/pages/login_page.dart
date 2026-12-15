import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../onboarding/presentation/cubits/onboarding_cubit.dart';
import '../../../privacy/presentation/cubits/privacy_config_cubit.dart';
import '../../infrastructure/federated/google_sign_in_service.dart';
import '../cubits/auth_cubit.dart';
import '../cubits/auth_state.dart';
import '../cubits/register_cubit.dart';
import '../widgets/login_form_widget.dart';
import '../widgets/mfa_challenge_form.dart';
import '../widgets/register_form_widget.dart';
import '../widgets/sign_in_layout.dart';

/// Ingresar (propuesta M01, aprobada el 12-dic).
///
/// Registrarse ya no es una pestaña: es un enlace abajo («¿Primera vez en MediOps?») que
/// cambia el formulario en la misma pantalla. Cuando el servidor pide el segundo paso, la
/// pantalla muestra la verificación con la flecha para usar otra cuenta.
class LoginPage extends StatelessWidget {
  const LoginPage({
    super.key,
    this.register = false,
    this.verifiedEmail,
    this.passwordChangedEmail,
  });

  /// Abre directo en «Crear cuenta» (p. ej. desde el enlace de una invitación).
  final bool register;

  /// Recién verificado: el correo ya va escrito, con el aviso «Correo verificado».
  final String? verifiedEmail;

  /// Recién cambiada la contraseña: el correo ya va escrito, con el aviso «Listo».
  final String? passwordChangedEmail;

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => serviceLocator<RegisterCubit>()),
        BlocProvider(create: (_) => serviceLocator<OnboardingCubit>()),
        BlocProvider(create: (_) => serviceLocator<PrivacyConfigCubit>()..fetchCurrentConfig()),
      ],
      child: _SignInView(
        register: register,
        verifiedEmail: verifiedEmail,
        passwordChangedEmail: passwordChangedEmail,
      ),
    );
  }
}

class _SignInView extends HookWidget {
  const _SignInView({this.register = false, this.verifiedEmail, this.passwordChangedEmail});

  final bool register;
  final String? verifiedEmail;
  final String? passwordChangedEmail;

  @override
  Widget build(BuildContext context) {
    final registering = useState(register);
    final l10n = AppLocalizations.of(context)!;

    Future<void> onGoogle() async {
      final result = await serviceLocator<GoogleSignInService>().start();
      if (!context.mounted) return;
      // En el móvil el regreso llega aquí mismo; se procesa en la ruta de regreso.
      if (result case Success(value: final query?)) {
        context.go(Uri(path: GoogleSignInService.callbackPath, queryParameters: query).toString());
        return;
      }
      if (result is FailureResult) {
        showUiToast(
          context,
          l10n.googleSignInFailedTitle,
          subtitle: l10n.googleSignInFailedBody,
          icon: Icons.error_outline_rounded,
          tone: UiTone.error,
        );
      }
    }

    return BlocBuilder<AuthCubit, AuthState>(
      buildWhen: (a, b) =>
          (a is MfaChallengeRequired) != (b is MfaChallengeRequired) || b is MfaChallengeRequired,
      builder: (context, state) {
        if (state is MfaChallengeRequired) {
          return SignInLayout(
            onBack: state.isSubmitting ? null : context.read<AuthCubit>().cancelMfaChallenge,
            backLabel: l10n.mfaUseAnotherAccount,
            child: MfaChallengeForm(state: state),
          );
        }
        return SignInLayout(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: registering.value
                ? Column(
                    key: const ValueKey('registro'),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const RegisterFormWidget(),
                      SignInAlternatives(
                        onGoogle: onGoogle,
                        prompt: l10n.haveAccountPrompt,
                        linkLabel: l10n.signInTab,
                        onLink: () => registering.value = false,
                      ),
                    ],
                  )
                : LoginFormWidget(
                    key: const ValueKey('ingreso'),
                    onGoogle: onGoogle,
                    onCreateAccount: () => registering.value = true,
                    verifiedEmail: verifiedEmail,
                    passwordChangedEmail: passwordChangedEmail,
                  ),
          ),
        );
      },
    );
  }
}

/// `extra` de la ruta `/` al terminar de verificar el correo.
class VerifiedEmail {
  const VerifiedEmail(this.email);

  final String email;
}

/// `extra` de la ruta `/` al terminar de crear la contraseña nueva.
class PasswordChanged {
  const PasswordChanged(this.email);

  final String email;
}
