import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';

import '../../../features/auth/presentation/cubits/auth_cubit.dart';
import '../../../features/auth/presentation/cubits/auth_state.dart';
import '../../../l10n/app_localizations.dart';
import '../../../ui/design_system/design_system.dart';
import '../widgets/splash_pulse_scene.dart';

/// Carga (propuesta de la etapa 26): el fondo de la app con su textura, el logo, «MediOps» y
/// el indicador de la variante elegida ([SplashPulseScene]).
///
/// Sin conexión (o con el servidor fallando) y con la sesión guardada lo dice, ofrece
/// reintentar (y reintenta sola cada 10 segundos) y no saca de la sesión.
class SplashPage extends StatelessWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final ui = context.ui;
    return Scaffold(
      backgroundColor: ui.colors.background,
      body: BlocBuilder<AuthCubit, AuthState>(
        builder: (context, state) {
          final offline = state is AuthOffline ? state : null;
          return SplashPulseScene(
            loading: offline == null,
            semanticLabel: offline == null ? l10n.splashLoading : null,
            below: offline == null
                ? null
                : _Offline(retrying: offline.retrying, serverDown: offline.serverDown),
          );
        },
      ),
    );
  }
}

const _autoRetry = Duration(seconds: 10);

class _Offline extends HookWidget {
  const _Offline({required this.retrying, required this.serverDown});

  final bool retrying;
  final bool serverDown;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final ui = context.ui;
    final auth = context.read<AuthCubit>();

    useEffect(() {
      final timer = Timer.periodic(_autoRetry, (_) => auth.retryConnection());
      return timer.cancel;
    }, const []);

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 340),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          UiIconBox(
            icon: serverDown ? Icons.cloud_off_rounded : Icons.wifi_off_rounded,
            tone: serverDown ? UiTone.warning : UiTone.neutral,
            size: 44,
          ),
          const SizedBox(height: 12),
          Text(
            serverDown ? l10n.splashServerTitle : l10n.offlineTitle,
            textAlign: TextAlign.center,
            style: ui.text.item,
          ),
          const SizedBox(height: 4),
          Text(
            serverDown ? l10n.splashServerBody : l10n.splashOfflineBody,
            textAlign: TextAlign.center,
            style: ui.text.support.copyWith(height: 1.45),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: 220,
            child: UiButton(
              label: l10n.retry,
              icon: Icons.refresh_rounded,
              expand: true,
              loading: retrying,
              onPressed: auth.retryConnection,
            ),
          ),
          const SizedBox(height: 10),
          Text(l10n.splashAutoRetry, textAlign: TextAlign.center, style: ui.text.meta),
        ],
      ),
    );
  }
}
