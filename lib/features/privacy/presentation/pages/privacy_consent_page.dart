import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../domain/entities/privacy_config.dart';
import '../cubits/privacy_config_cubit.dart';
import '../cubits/privacy_config_state.dart';
import '../cubits/privacy_consent_cubit.dart';
import '../cubits/privacy_consent_state.dart';
import '../widgets/privacy_notice_view.dart';

/// Aceptar el aviso de privacidad (propuesta P05, aprobada el 13-dic).
///
/// La ve quien entra con Google o cuando cambia la versión del aviso. El texto va a ancho
/// de lectura; mientras no se llega al final el botón dice qué falta, y ya al final aparece
/// la salida «Ahora no, cerrar sesión».
class PrivacyConsentPage extends StatelessWidget {
  const PrivacyConsentPage({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => serviceLocator<PrivacyConfigCubit>()..fetchCurrentConfig()),
        BlocProvider(create: (_) => serviceLocator<PrivacyConsentCubit>()),
      ],
      child: const _ConsentView(),
    );
  }
}

class _ConsentView extends StatefulWidget {
  const _ConsentView();

  @override
  State<_ConsentView> createState() => _ConsentViewState();
}

class _ConsentViewState extends State<_ConsentView> {
  final _scroll = ScrollController();
  bool _atEnd = false;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Llegó al final (o el texto cabe completo): ya se puede aceptar.
  bool _check(ScrollMetrics m) {
    if (!_atEnd && m.extentAfter < 40) setState(() => _atEnd = true);
    return false;
  }

  void _accept(PrivacyConfig config) => context.read<PrivacyConsentCubit>().acceptConsent(
    version: config.version,
    mecanismo: 'APP_SCROLL_BUTTON',
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final ui = context.ui;
    final c = ui.colors;
    final wide = context.uiWide;

    return BlocListener<PrivacyConsentCubit, PrivacyConsentState>(
      listener: (context, state) {
        if (state is PrivacyConsentFailure) {
          showUiToast(
            context,
            l10n.consentErrorTitle,
            subtitle: state.message,
            icon: Icons.error_outline_rounded,
            tone: UiTone.error,
          );
        } else if (state is PrivacyConsentAccepted) {
          context.read<AuthCubit>().initialize();
        }
      },
      child: BlocBuilder<PrivacyConfigCubit, PrivacyConfigState>(
        builder: (context, configState) {
          final config = configState is PrivacyConfigLoaded ? configState.config : null;
          final accepting = context.select<PrivacyConsentCubit, bool>(
            (cubit) => cubit.state is PrivacyConsentLoading,
          );

          final heading = Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              UiIconBox(icon: Icons.verified_user_outlined, size: wide ? 48 : 44),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.consentTitle,
                      style: ui.text.screen.copyWith(fontSize: wide ? 24 : 22),
                    ),
                    const SizedBox(height: 4),
                    Text(l10n.consentHelp, style: ui.text.body.copyWith(color: c.textSecondary)),
                  ],
                ),
              ),
            ],
          );

          final Widget content = switch (configState) {
            PrivacyConfigLoaded(:final config) => NotificationListener<ScrollMetricsNotification>(
              // Solo el desplazamiento del aviso: el texto seleccionable trae los suyos.
              onNotification: (n) => n.depth == 0 && _check(n.metrics),
              child: NotificationListener<ScrollUpdateNotification>(
                onNotification: (n) => n.depth == 0 && _check(n.metrics),
                child: Scrollbar(
                  controller: _scroll,
                  thumbVisibility: true,
                  child: SingleChildScrollView(
                    controller: _scroll,
                    padding: EdgeInsets.fromLTRB(wide ? 32 : 18, 18, wide ? 32 : 18, 22),
                    child: _FirstLayout(
                      onLaidOut: () {
                        if (_scroll.hasClients) _check(_scroll.position);
                      },
                      child: PrivacyNoticeText(config: config),
                    ),
                  ),
                ),
              ),
            ),
            PrivacyConfigFailure(:final message) => Center(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: UiNotice(
                  tone: UiTone.warning,
                  icon: Icons.warning_amber_rounded,
                  title: l10n.privacyLoadErrorTitle,
                  body: message,
                  action: UiButton(
                    label: l10n.retry,
                    variant: UiButtonVariant.text,
                    size: UiButtonSize.sm,
                    onPressed: context.read<PrivacyConfigCubit>().fetchCurrentConfig,
                  ),
                ),
              ),
            ),
            _ => const Center(child: CircularProgressIndicator()),
          };

          final body = Stack(
            children: [
              Positioned.fill(child: content),
              // El borde de abajo se desvanece mientras falta texto por leer.
              if (config != null && !_atEnd)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  height: 56,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [c.surface.withValues(alpha: 0), c.surface],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );

          final accept = UiButton(
            label: l10n.consentAccept,
            icon: _atEnd ? Icons.verified_user_outlined : null,
            expand: !wide,
            loading: accepting,
            onPressed: config != null && _atEnd && !accepting ? () => _accept(config) : null,
            reason: config != null && !_atEnd ? l10n.consentScrollReason : null,
          );
          final signOut = UiButton(
            label: l10n.consentSignOut,
            icon: Icons.logout_rounded,
            variant: UiButtonVariant.text,
            expand: !wide,
            onPressed: accepting ? null : () => context.read<AuthCubit>().signOut(),
          );
          final divider = BorderSide(color: uiSubtleBorder(c));

          if (wide) {
            return Scaffold(
              backgroundColor: c.background,
              body: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(32, 24, 32, 24),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 760),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              const UiBrandMark(size: 34),
                              const SizedBox(width: 10),
                              Text('MediOps', style: ui.text.section.copyWith(color: c.primary)),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Expanded(
                            child: UiCard(
                              padding: EdgeInsets.zero,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.fromLTRB(32, 26, 32, 18),
                                    decoration: BoxDecoration(border: Border(bottom: divider)),
                                    child: heading,
                                  ),
                                  Expanded(child: body),
                                  Container(
                                    padding: const EdgeInsets.fromLTRB(32, 16, 32, 20),
                                    decoration: BoxDecoration(border: Border(top: divider)),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        if (_atEnd) ...[
                                          Flexible(child: signOut),
                                          const SizedBox(width: 12),
                                        ],
                                        Flexible(
                                          child: SizedBox(
                                            width: _atEnd ? null : 320,
                                            child: accept,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          }

          return Scaffold(
            backgroundColor: c.background,
            body: SafeArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(padding: const EdgeInsets.fromLTRB(20, 24, 20, 16), child: heading),
                  Expanded(
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 12),
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        color: c.surface,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: c.border),
                      ),
                      child: body,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        accept,
                        if (_atEnd) ...[const SizedBox(height: 4), signOut],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Avisa tras el primer dibujo: si el texto cabe completo no habrá desplazamiento que
/// lo diga.
class _FirstLayout extends StatefulWidget {
  const _FirstLayout({required this.child, required this.onLaidOut});

  final Widget child;
  final VoidCallback onLaidOut;

  @override
  State<_FirstLayout> createState() => _FirstLayoutState();
}

class _FirstLayoutState extends State<_FirstLayout> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onLaidOut();
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
