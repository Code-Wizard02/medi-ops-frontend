import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../domain/errors/auth_failure.dart';
import '../../infrastructure/federated/google_sign_in_service.dart';
import '../cubits/auth_cubit.dart';
import '../widgets/login_form_widget.dart' show GoogleSignInButton;
import '../widgets/sign_in_layout.dart';

/// En qué quedó el regreso de Google. Cada uno tiene su mensaje y su salida.
enum GoogleSignInOutcome {
  /// Confirmando la cuenta con el servidor.
  loading,

  /// El servidor unió Google a la cuenta con contraseña del mismo correo; se vuelve a
  /// Google sola para terminar.
  linking,

  /// Cerró la ventana de Google: no es un error.
  cancelled,

  /// Ya hay una cuenta con contraseña de ese correo sin verificar (`CUENTA_SIN_VERIFICAR`).
  pendingAccount,

  /// Google no confirmó el correo de esa cuenta (`CORREO_NO_VERIFICADO`).
  otherGoogleAccount,

  /// El correo es de otro perfil (`CUENTA_EXISTENTE`).
  accountExists,

  /// Cuenta desactivada o suspendida.
  disabled,
  offline,
  error,
}

/// Regreso del Hosted UI de Cognito tras elegir la cuenta de Google (HU-001a), con el
/// marco de Ingresar (propuesta de la etapa 26).
class AuthCallbackPage extends StatefulWidget {
  const AuthCallbackPage({super.key, required this.query});

  final Map<String, String> query;

  /// Qué dice el regreso de Cognito antes de pedir la sesión: `null` si trae un código
  /// para canjear. Los motivos los pone el trigger Pre sign-up en `error_description`.
  @visibleForTesting
  static GoogleSignInOutcome? outcomeForQuery(Map<String, String> query) {
    final description = query['error_description'] ?? '';
    final error = query['error'] ?? '';
    final text = '$error $description';
    if (text.contains('CUENTA_VINCULADA')) return GoogleSignInOutcome.linking;
    if (text.contains('CORREO_NO_VERIFICADO')) return GoogleSignInOutcome.otherGoogleAccount;
    if (text.contains('CUENTA_SIN_VERIFICAR')) return GoogleSignInOutcome.pendingAccount;
    if (text.contains('CUENTA_DESHABILITADA')) return GoogleSignInOutcome.disabled;
    if (text.contains('access_denied')) return GoogleSignInOutcome.cancelled;
    if (error.isNotEmpty || description.isNotEmpty) return GoogleSignInOutcome.error;
    if (query['code'] == null) return GoogleSignInOutcome.error;
    return null;
  }

  /// Qué decir cuando el servidor no entrega la sesión.
  @visibleForTesting
  static GoogleSignInOutcome outcomeForFailure(Object failure) => switch (failure) {
    NetworkFailure() => GoogleSignInOutcome.offline,
    FederatedSignInFailure(code: 'CORREO_NO_VERIFICADO') => GoogleSignInOutcome.otherGoogleAccount,
    FederatedSignInFailure(code: 'CUENTA_EXISTENTE') => GoogleSignInOutcome.accountExists,
    FederatedSignInFailure(code: 'CUENTA_DESACTIVADA' || 'CUENTA_SUSPENDIDA') =>
      GoogleSignInOutcome.disabled,
    _ => GoogleSignInOutcome.error,
  };

  @override
  State<AuthCallbackPage> createState() => _AuthCallbackPageState();
}

class _AuthCallbackPageState extends State<AuthCallbackPage> {
  final _service = serviceLocator<GoogleSignInService>();
  GoogleSignInOutcome _outcome = GoogleSignInOutcome.loading;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _handle(widget.query));
  }

  void _show(GoogleSignInOutcome outcome) {
    if (mounted) setState(() => _outcome = outcome);
  }

  Future<void> _handle(Map<String, String> query) async {
    final early = AuthCallbackPage.outcomeForQuery(query);
    if (early == GoogleSignInOutcome.linking) {
      // Sólo se reintenta una vez; si vuelve a pedirlo, algo más falla.
      if (!_service.shouldRetryAfterLink(query['error_description'] ?? query['error'])) {
        _show(GoogleSignInOutcome.error);
        return;
      }
      _show(GoogleSignInOutcome.linking);
      await _restart();
      return;
    }
    if (early != null) {
      _show(early);
      return;
    }

    _show(GoogleSignInOutcome.loading);
    final result = await _service.complete(code: query['code']!, state: query['state']);
    if (!mounted) return;
    await result.fold((session) async {
      await context.read<AuthCubit>().completeExternalSignIn(session);
      if (mounted) context.go('/home');
    }, (failure) async => _show(AuthCallbackPage.outcomeForFailure(failure)));
  }

  /// Vuelve a Google. En la web el navegador sale de la app; en el móvil el regreso llega
  /// aquí mismo.
  Future<void> _restart() async {
    final result = await _service.start();
    if (!mounted) return;
    switch (result) {
      case FailureResult():
        _show(GoogleSignInOutcome.error);
      case Success(value: final query?):
        await _handle(query);
      case Success():
        // Cerró la pestaña de Google en el móvil; en la web el navegador ya salió.
        if (!kIsWeb) _show(GoogleSignInOutcome.cancelled);
    }
  }

  Future<void> _retryWithGoogle() async {
    _show(GoogleSignInOutcome.loading);
    await _restart();
  }

  @override
  Widget build(BuildContext context) {
    return SignInLayout(
      child: GoogleOutcomeView(
        outcome: _outcome,
        onGoogle: _retryWithGoogle,
        onEmail: () => context.go('/'),
        onForgot: () => context.go('/forgot-password'),
      ),
    );
  }
}

/// Lo que se ve en cada [GoogleSignInOutcome]: icono del paso, título, explicación y salida.
class GoogleOutcomeView extends StatelessWidget {
  const GoogleOutcomeView({
    super.key,
    required this.outcome,
    required this.onGoogle,
    required this.onEmail,
    required this.onForgot,
  });

  final GoogleSignInOutcome outcome;
  final VoidCallback onGoogle;
  final VoidCallback onEmail;
  final VoidCallback onForgot;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final ui = context.ui;

    Widget heading(Widget icon, String title, String help) =>
        SignInHeading(icon: icon, title: title, help: Text(help));

    Widget waiting(Widget icon, String title, String help, String foot) => Column(
      key: ValueKey(outcome),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading(icon, title, help),
        Center(
          child: SizedBox(
            width: 32,
            height: 32,
            child: CircularProgressIndicator(strokeWidth: 3.5, color: ui.colors.primary),
          ),
        ),
        const SizedBox(height: 12),
        Text(foot, textAlign: TextAlign.center, style: ui.text.meta),
      ],
    );

    Widget result({
      required IconData icon,
      required UiTone tone,
      required String title,
      required String help,
      required Widget primary,
      Widget? secondary,
    }) => Column(
      key: ValueKey(outcome),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        heading(UiIconBox(icon: icon, tone: tone, size: 56), title, help),
        primary,
        if (secondary != null) ...[const SizedBox(height: 10), secondary],
      ],
    );

    final google = GoogleSignInButton(onTap: onGoogle, label: l10n.googleRetry);
    final withEmail = UiButton(
      label: l10n.googleWithEmail,
      variant: UiButtonVariant.text,
      expand: true,
      onPressed: onEmail,
    );

    final child = switch (outcome) {
      GoogleSignInOutcome.loading => waiting(
        const _GoogleBox(),
        l10n.googleLoadingTitle,
        l10n.googleLoadingBody,
        l10n.googleLoadingFoot,
      ),
      GoogleSignInOutcome.linking => waiting(
        const UiIconBox(icon: Icons.link_rounded, size: 56),
        l10n.googleLinkingTitle,
        l10n.googleLinkingBody,
        l10n.googleLinkingFoot,
      ),
      GoogleSignInOutcome.cancelled => result(
        icon: Icons.info_outline_rounded,
        tone: UiTone.neutral,
        title: l10n.googleCancelledTitle,
        help: l10n.googleCancelledBody,
        primary: google,
        secondary: withEmail,
      ),
      GoogleSignInOutcome.pendingAccount => result(
        icon: Icons.unsubscribe_outlined,
        tone: UiTone.warning,
        title: l10n.googlePendingTitle,
        help: l10n.googlePendingBody,
        primary: UiButton(
          label: l10n.googleWithPassword,
          icon: Icons.mail_outline_rounded,
          expand: true,
          onPressed: onEmail,
        ),
        secondary: UiButton(
          label: l10n.forgotPasswordLink,
          variant: UiButtonVariant.text,
          expand: true,
          onPressed: onForgot,
        ),
      ),
      GoogleSignInOutcome.otherGoogleAccount => result(
        icon: Icons.person_outline_rounded,
        tone: UiTone.warning,
        title: l10n.googleOtherTitle,
        help: l10n.googleOtherBody,
        primary: GoogleSignInButton(onTap: onGoogle, label: l10n.googleChooseOther),
        secondary: withEmail,
      ),
      GoogleSignInOutcome.accountExists => result(
        icon: Icons.person_outline_rounded,
        tone: UiTone.info,
        title: l10n.googleExistsTitle,
        help: l10n.googleExistsBody,
        primary: UiButton(
          label: l10n.googleWithPassword,
          icon: Icons.mail_outline_rounded,
          expand: true,
          onPressed: onEmail,
        ),
        secondary: UiButton(
          label: l10n.forgotPasswordLink,
          variant: UiButtonVariant.text,
          expand: true,
          onPressed: onForgot,
        ),
      ),
      GoogleSignInOutcome.disabled => result(
        icon: Icons.block_rounded,
        tone: UiTone.error,
        title: l10n.googleDisabledTitle,
        help: l10n.googleDisabledBody,
        primary: UiButton(
          label: l10n.forgotBack,
          variant: UiButtonVariant.secondary,
          expand: true,
          onPressed: onEmail,
        ),
      ),
      GoogleSignInOutcome.offline => result(
        icon: Icons.wifi_off_rounded,
        tone: UiTone.neutral,
        title: l10n.offlineTitle,
        help: l10n.googleOfflineBody,
        primary: google,
        secondary: withEmail,
      ),
      GoogleSignInOutcome.error => result(
        icon: Icons.warning_amber_rounded,
        tone: UiTone.error,
        title: l10n.googleErrorTitle,
        help: l10n.googleErrorBody,
        primary: google,
        secondary: withEmail,
      ),
    };

    return AnimatedSwitcher(duration: const Duration(milliseconds: 220), child: child);
  }
}

/// Icono del paso con el logo de Google: una caja clara con la «G».
class _GoogleBox extends StatelessWidget {
  const _GoogleBox();

  @override
  Widget build(BuildContext context) {
    final c = context.ui.colors;
    return Container(
      width: 56,
      height: 56,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: c.border),
      ),
      child: Image.asset(
        'assets/images/google_logo.png',
        width: 28,
        height: 28,
        errorBuilder: (_, _, _) => Icon(Icons.language_rounded, size: 28, color: c.text),
      ),
    );
  }
}
