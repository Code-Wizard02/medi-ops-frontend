import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../core/result/app_result.dart';
import '../../domain/errors/auth_failure.dart';
import '../../infrastructure/federated/google_sign_in_service.dart';
import '../cubits/auth_cubit.dart';
import '../utils/auth_failure_mapper.dart';
import '../widgets/auth_page_layout.dart';

/// Regreso del Hosted UI de Cognito tras elegir la cuenta de Google (HU-001a).
class AuthCallbackPage extends StatefulWidget {
  const AuthCallbackPage({super.key, required this.query});

  final Map<String, String> query;

  @override
  State<AuthCallbackPage> createState() => _AuthCallbackPageState();
}

class _AuthCallbackPageState extends State<AuthCallbackPage> {
  final _service = serviceLocator<GoogleSignInService>();
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _handle(widget.query));
  }

  Future<void> _handle(Map<String, String> query) async {
    final errorDescription = query['error_description'];
    final error = query['error'];
    final code = query['code'];

    if (_service.shouldRetryAfterLink(errorDescription)) {
      final retry = await _service.start();
      if (!mounted) return;
      switch (retry) {
        case FailureResult():
          setState(() => _error = _genericError);
        // En el móvil el segundo regreso llega aquí mismo.
        case Success(value: final retryQuery?):
          await _handle(retryQuery);
        case Success():
          // Cerró la pestaña de Google en el móvil; en la web el navegador ya salió.
          if (!kIsWeb) context.go('/');
      }
      return;
    }
    if (error != null || errorDescription != null) {
      setState(() => _error = _messageFor(errorDescription ?? error!));
      return;
    }
    if (code == null) {
      setState(() => _error = _genericError);
      return;
    }

    final result = await _service.complete(
      code: code,
      state: query['state'],
    );
    if (!mounted) return;
    await result.fold(
      (session) async {
        await context.read<AuthCubit>().completeExternalSignIn(session);
        if (mounted) context.go('/home');
      },
      (failure) async {
        setState(() {
          _error = failure is AuthFailure
              ? failure.toUserFriendlyMessage()
              : failure.message;
        });
      },
    );
  }

  static const _genericError =
      'No pudimos iniciar sesión con Google. Vuelve a intentarlo.';

  String _messageFor(String description) {
    if (description.contains('CORREO_NO_VERIFICADO')) {
      return 'Google no confirmó tu correo. Usa otra cuenta de Google.';
    }
    if (description.contains('CUENTA_SIN_VERIFICAR')) {
      return 'Ya tienes una cuenta con este correo sin verificar. '
          'Verifica tu correo o entra con tu contraseña.';
    }
    if (description.contains('CUENTA_DESHABILITADA')) {
      return 'Tu cuenta está desactivada. Contacta a soporte.';
    }
    if (description.contains('CUENTA_VINCULADA')) {
      return 'Vinculamos Google con tu cuenta. Vuelve a intentarlo.';
    }
    if (description.contains('access_denied')) {
      return 'Cancelaste el inicio con Google.';
    }
    return _genericError;
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final error = _error;
    return AuthPageLayout(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (error == null) ...[
            CircularProgressIndicator(
              valueColor: AlwaysStoppedAnimation<Color>(colors.primary),
            ),
            AppDimensions.gap24,
            Text(
              'Entrando con Google…',
              style: AppTypography.bodyLarge(context),
              textAlign: TextAlign.center,
            ),
          ] else ...[
            Icon(Icons.error_outline, color: colors.error, size: 48),
            AppDimensions.gap16,
            Text(
              error,
              style: AppTypography.bodyLarge(context),
              textAlign: TextAlign.center,
            ),
            AppDimensions.gap24,
            ShadButton(
              onPressed: () => context.go('/'),
              child: const Text('Volver a iniciar sesión'),
            ),
          ],
        ],
      ),
    );
  }
}
