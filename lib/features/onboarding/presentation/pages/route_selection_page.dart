import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/app_card.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../domain/entities/onboarding_status.dart';
import '../cubits/onboarding_cubit.dart';
import '../cubits/onboarding_state.dart';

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

class _RouteSelectionView extends StatelessWidget {
  const _RouteSelectionView();

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: BlocConsumer<OnboardingCubit, OnboardingState>(
          listener: (context, state) {
            if (state is OnboardingFailureState) {
              ShadToaster.of(context).show(
                ShadToast.destructive(
                  title: const Text('Error al seleccionar ruta'),
                  description: Text(state.message),
                ),
              );
            } else if (state is OnboardingRouteActionSuccess) {
              final currentStep = state.status.currentStep;
              if (currentStep == OnboardingSteps.routeSelected) {
                final route = state.status.selectedRoute;
                if (route == 'SOLO_DOCTOR') {
                  context.go('/onboarding/independent-doctor');
                } else if (route == 'ORGANIZATION_OWNER') {
                  context.go('/onboarding/create-organization');
                } else if (route == 'APPLYING_DOCTOR') {
                  context.go('/onboarding/request-membership');
                } else if (route == 'INVITED_STAFF') {
                  context.go('/onboarding/accept-invitation');
                } else if (route == 'PATIENT' || route == 'GUARDIAN') {
                  context.read<OnboardingCubit>().advanceStep(
                        expectedStep: 'ROUTE_SELECTED',
                        nextStep: 'COMPLETED',
                      );
                } else {
                  context.read<AuthCubit>().initialize();
                }
              } else if (currentStep == OnboardingSteps.completed) {
                context.read<AuthCubit>().initialize();
              }
            } else if (state is OnboardingLoaded) {
              if (state.status.currentStep == OnboardingSteps.completed) {
                context.read<AuthCubit>().initialize();
              }
            }
          },
          builder: (context, state) {
            final isLoading = state is OnboardingLoading;

            return Center(
              child: ConstrainedBox(
                constraints:
                    const BoxConstraints(maxWidth: AppDimensions.maxWidthWide),
                child: Padding(
                  padding: AppDimensions.paddingPage,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // ── Hero Icon ──
                      Container(
                        width: AppDimensions.iconHero + AppDimensions.space24,
                        height: AppDimensions.iconHero + AppDimensions.space24,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: colors.primaryContainer,
                          borderRadius: AppDimensions.borderRadiusXl,
                        ),
                        child: Icon(
                          LucideIcons.compass,
                          size: AppDimensions.iconHero,
                          color: colors.primary,
                        ),
                      ),
                      AppDimensions.gap24,
                      Text(
                        '¿Cómo deseas usar MediOps?',
                        textAlign: TextAlign.center,
                        style: AppTypography.heading1(context),
                      ),
                      AppDimensions.gap8,
                      Text(
                        'Selecciona el perfil que mejor describa tu situación actual.',
                        textAlign: TextAlign.center,
                        style: AppTypography.bodyMedium(context).copyWith(
                          color: colors.textMuted,
                        ),
                      ),
                      AppDimensions.gap48,
                      Expanded(
                        child: SingleChildScrollView(
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final isMobile = constraints.maxWidth <=
                                  AppDimensions.breakpointMobile;
                              final cardWidth = isMobile
                                  ? constraints.maxWidth
                                  : (constraints.maxWidth -
                                          AppDimensions.space16) /
                                      2;

                              Widget buildCard(Widget card) {
                                return SizedBox(
                                  width: cardWidth,
                                  child: card,
                                );
                              }

                              return Wrap(
                                spacing: AppDimensions.space16,
                                runSpacing: AppDimensions.space16,
                                children: [
                                  buildCard(
                                    _RouteCard(
                                      title: 'Médico Independiente',
                                      description:
                                          'Quiero crear mi propia práctica médica, administrar mi agenda y pacientes.',
                                      icon: LucideIcons.stethoscope,
                                      isLoading: isLoading,
                                      onTap: () => context
                                          .read<OnboardingCubit>()
                                          .selectRoute('SOLO_DOCTOR'),
                                    ),
                                  ),
                                  buildCard(
                                    _RouteCard(
                                      title: 'Crear Clínica',
                                      description:
                                          'Quiero registrar una nueva organización médica para invitar a otros profesionales.',
                                      icon: LucideIcons.building2,
                                      isLoading: isLoading,
                                      onTap: () => context
                                          .read<OnboardingCubit>()
                                          .selectRoute('ORGANIZATION_OWNER'),
                                    ),
                                  ),
                                  buildCard(
                                    _RouteCard(
                                      title: 'Médico (Unirme a Clínica)',
                                      description:
                                          'Quiero aplicar y unirme al staff médico de una organización existente.',
                                      icon: LucideIcons.userPlus,
                                      isLoading: isLoading,
                                      onTap: () => context
                                          .read<OnboardingCubit>()
                                          .selectRoute('APPLYING_DOCTOR'),
                                    ),
                                  ),
                                  buildCard(
                                    _RouteCard(
                                      title: 'Staff Invitado',
                                      description:
                                          'He recibido una invitación de una clínica para unirme como personal.',
                                      icon: LucideIcons.mailOpen,
                                      isLoading: isLoading,
                                      onTap: () => context
                                          .read<OnboardingCubit>()
                                          .selectRoute('INVITED_STAFF'),
                                    ),
                                  ),
                                  buildCard(
                                    _RouteCard(
                                      title: 'Paciente',
                                      description:
                                          'Quiero gestionar mis citas, expedientes y comunicarme con mis médicos.',
                                      icon: LucideIcons.heartPulse,
                                      isLoading: isLoading,
                                      onTap: () => context
                                          .read<OnboardingCubit>()
                                          .selectRoute('PATIENT'),
                                    ),
                                  ),
                                  buildCard(
                                    _RouteCard(
                                      title: 'Tutor / Representante',
                                      description:
                                          'Soy padre o tutor y quiero gestionar la atención médica de un menor o dependiente.',
                                      icon: LucideIcons.users,
                                      isLoading: isLoading,
                                      onTap: () => context
                                          .read<OnboardingCubit>()
                                          .selectRoute('GUARDIAN'),
                                    ),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _RouteCard extends StatelessWidget {
  const _RouteCard({
    required this.title,
    required this.description,
    required this.icon,
    required this.isLoading,
    required this.onTap,
  });

  final String title;
  final String description;
  final IconData icon;
  final bool isLoading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return AppCard(
      onTap: isLoading ? null : onTap,
      padding: const EdgeInsets.all(AppDimensions.space20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(AppDimensions.space8),
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: AppDimensions.borderRadiusMd,
            ),
            child:
                Icon(icon, size: AppDimensions.iconLg, color: colors.primary),
          ),
          AppDimensions.gap12,
          Text(
            title,
            style: AppTypography.labelLarge(context).copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          AppDimensions.gap4,
          Text(
            description,
            style: AppTypography.bodySmall(context),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}