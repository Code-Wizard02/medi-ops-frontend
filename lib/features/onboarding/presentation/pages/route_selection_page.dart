import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../auth/presentation/widgets/sign_in_layout.dart';
import '../../domain/entities/onboarding_status.dart';
import '../cubits/onboarding_cubit.dart';
import '../cubits/onboarding_state.dart';

/// ¿Cómo usarás MediOps? (propuesta P04, aprobada el 13-dic), en el marco de Ingresar.
///
/// Cinco opciones compactas en dos grupos; nada se envía hasta tocar «Continuar», que dice
/// qué se eligió. Abajo, con qué correo se entró y cómo cerrar la sesión.
class RouteSelectionPage extends StatelessWidget {
  const RouteSelectionPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => serviceLocator<OnboardingCubit>()..fetchStatus(),
      child: const _RouteSelectionView(),
    );
  }
}

/// Una ruta de alta: el valor que entiende el servidor y sus textos.
class _Route {
  const _Route(this.value, this.icon, this.title, this.help, this.action);

  final String value;
  final IconData icon;
  final String title;
  final String help;
  final String action;
}

class _RouteSelectionView extends StatefulWidget {
  const _RouteSelectionView();

  @override
  State<_RouteSelectionView> createState() => _RouteSelectionViewState();
}

class _RouteSelectionViewState extends State<_RouteSelectionView> {
  String? _selected;

  void _onState(BuildContext context, OnboardingState state) {
    final l10n = AppLocalizations.of(context)!;
    if (state is OnboardingFailureState) {
      showUiToast(
        context,
        l10n.routeErrorTitle,
        subtitle: state.message,
        icon: Icons.error_outline_rounded,
        tone: UiTone.error,
      );
    } else if (state is OnboardingRouteActionSuccess) {
      final step = state.status.currentStep;
      if (step == OnboardingSteps.routeSelected) {
        switch (state.status.selectedRoute) {
          case 'SOLO_DOCTOR':
            context.go('/onboarding/independent-doctor');
          case 'ORGANIZATION_OWNER':
            context.go('/onboarding/create-organization');
          case 'INVITED_STAFF':
            context.go('/onboarding/accept-invitation');
          case 'PATIENT' || 'GUARDIAN':
            context.read<OnboardingCubit>().advanceStep(
              expectedStep: 'ROUTE_SELECTED',
              nextStep: 'COMPLETED',
            );
          default:
            context.read<AuthCubit>().initialize();
        }
      } else if (step == OnboardingSteps.completed) {
        context.read<AuthCubit>().initialize();
      }
    } else if (state is OnboardingLoaded && state.status.currentStep == OnboardingSteps.completed) {
      context.read<AuthCubit>().initialize();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final ui = context.ui;
    final care = [
      _Route(
        'PATIENT',
        Icons.monitor_heart_outlined,
        l10n.routePatient,
        l10n.routePatientHelp,
        l10n.routeContinuePatient,
      ),
      _Route(
        'GUARDIAN',
        Icons.family_restroom_rounded,
        l10n.routeGuardian,
        l10n.routeGuardianHelp,
        l10n.routeContinueGuardian,
      ),
    ];
    final work = [
      _Route(
        'SOLO_DOCTOR',
        Icons.medical_services_outlined,
        l10n.routeDoctor,
        l10n.routeDoctorHelp,
        l10n.routeContinueDoctor,
      ),
      _Route(
        'ORGANIZATION_OWNER',
        Icons.domain_add_rounded,
        l10n.routeOrganization,
        l10n.routeOrganizationHelp,
        l10n.routeContinueOrganization,
      ),
      _Route(
        'INVITED_STAFF',
        Icons.drafts_outlined,
        l10n.routeInvited,
        l10n.routeInvitedHelp,
        l10n.routeContinueInvited,
      ),
    ];
    final chosen = [...care, ...work].where((r) => r.value == _selected).firstOrNull;
    final email = context.select<AuthCubit, String?>(
      (c) => switch (c.state) {
        OnboardingRequired(:final email) => email,
        _ => null,
      },
    );

    Widget group(String title, List<_Route> routes) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(title.toUpperCase(), style: ui.text.group),
        ),
        for (final (i, r) in routes.indexed) ...[
          if (i > 0) const SizedBox(height: 8),
          _RouteOption(
            route: r,
            selected: r.value == _selected,
            onTap: () => setState(() => _selected = r.value),
          ),
        ],
      ],
    );

    return BlocConsumer<OnboardingCubit, OnboardingState>(
      listener: _onState,
      builder: (context, state) {
        final loading = state is OnboardingLoading;
        return SignInLayout(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SignInHeading(
                icon: const UiIconBox(icon: Icons.explore_outlined, size: 56),
                title: l10n.routeTitle,
                help: Text(l10n.routeHelp),
              ),
              group(l10n.routeGroupCare, care),
              const SizedBox(height: 20),
              group(l10n.routeGroupWork, work),
              const SizedBox(height: 22),
              UiButton(
                label: chosen?.action ?? l10n.routeContinue,
                expand: true,
                loading: loading,
                onPressed: chosen == null || loading
                    ? null
                    : () => context.read<OnboardingCubit>().selectRoute(chosen.value),
                reason: chosen == null ? l10n.routePickOne : null,
              ),
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 4,
                children: [
                  if (email != null) Text(l10n.signedInAs(email), style: ui.text.meta),
                  UiPressable(
                    onTap: () => context.read<AuthCubit>().signOut(),
                    semanticLabel: l10n.signOutAction,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.logout_rounded, size: 14, color: ui.colors.primary),
                          const SizedBox(width: 4),
                          Text(
                            l10n.signOutAction,
                            style: ui.text.meta.copyWith(
                              color: ui.colors.primary,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Opción de una sola elección: icono, nombre, para qué sirve y el círculo a la derecha.
class _RouteOption extends StatelessWidget {
  const _RouteOption({required this.route, required this.selected, required this.onTap});

  final _Route route;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    return Semantics(
      selected: selected,
      inMutuallyExclusiveGroup: true,
      child: UiPressable(
        onTap: onTap,
        semanticLabel: '${route.title}. ${route.help}',
        focusRadius: BorderRadius.circular(18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.fromLTRB(10, 10, 14, 10),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: selected ? c.primary : c.border, width: selected ? 1.6 : 1),
          ),
          child: Row(
            children: [
              UiIconBox(icon: route.icon, size: 38, tone: selected ? UiTone.brand : UiTone.neutral),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(route.title, style: ui.text.item.copyWith(fontSize: 14.5)),
                    Text(route.help, style: ui.text.meta),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: selected ? c.primary : c.border,
                    width: selected ? 6 : 1.6,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
