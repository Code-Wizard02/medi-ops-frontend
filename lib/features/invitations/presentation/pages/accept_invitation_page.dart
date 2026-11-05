import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/app_loading.dart';
import '../../../../shared/widgets/app_scaffold.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../onboarding/presentation/cubits/onboarding_cubit.dart';
import '../../../onboarding/presentation/cubits/onboarding_state.dart';
import '../cubits/invitations_cubit.dart';
import '../cubits/invitations_state.dart';

class AcceptInvitationPage extends StatelessWidget {
  const AcceptInvitationPage({super.key, this.initialToken});

  final String? initialToken;

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(
          create: (_) =>
              serviceLocator<InvitationsCubit>()..fetchMyInvitations(),
        ),
        BlocProvider(create: (_) => serviceLocator<OnboardingCubit>()),
      ],
      child: _AcceptInvitationView(initialToken: initialToken),
    );
  }
}

class _AcceptInvitationView extends HookWidget {
  const _AcceptInvitationView({this.initialToken});

  final String? initialToken;

  @override
  Widget build(BuildContext context) {
    final formKey = useMemoized(() => GlobalKey<FormState>());
    final tokenController = useTextEditingController(text: initialToken);
    final colors = AppColors.of(context);

    return AppScaffold(
      title: 'Aceptar Invitación',
      showBackButton: true,
      onBackPressed: () => context.go('/onboarding/route-selection'),
      body: MultiBlocListener(
        listeners: [
          BlocListener<InvitationsCubit, InvitationsState>(
            listener: (context, state) {
              if (state is InvitationsFailureState) {
                ShadToaster.of(context).show(
                  ShadToast.destructive(
                    title: const Text('Error de invitación'),
                    description: Text(state.message),
                  ),
                );
              } else if (state is InvitationAccepted) {
                ShadToaster.of(context).show(
                  const ShadToast(
                    title: Text('¡Invitación Aceptada!'),
                    description: Text('Te has unido exitosamente al staff.'),
                  ),
                );
                context.read<OnboardingCubit>().advanceStep(
                      expectedStep: 'ROUTE_SELECTED',
                      nextStep: 'COMPLETED',
                    );
              }
            },
          ),
          BlocListener<OnboardingCubit, OnboardingState>(
            listener: (context, state) {
              if (state is OnboardingFailureState) {
                ShadToaster.of(context).show(
                  ShadToast.destructive(
                    title: const Text('Error al avanzar onboarding'),
                    description: Text(state.message),
                  ),
                );
              } else if (state is OnboardingLoaded) {
                if (state.status.currentStep == 'COMPLETED') {
                  context.read<AuthCubit>().initialize();
                }
              }
            },
          ),
        ],
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
            horizontal: AppDimensions.space24,
            vertical: AppDimensions.space32,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // HEADER
              const Icon(
                LucideIcons.mailOpen,
                size: 48,
              ),
              AppDimensions.gap16,
              Text(
                'Invitaciones Pendientes',
                style: AppTypography.heading3(context),
                textAlign: TextAlign.center,
              ),
              AppDimensions.gap8,
              Text(
                'Aquí aparecen las invitaciones enviadas a tu correo para unirte a una clínica.',
                style: AppTypography.bodyMedium(context).copyWith(
                  color: colors.textMuted,
                ),
                textAlign: TextAlign.center,
              ),
              AppDimensions.gap32,

              // INVITATION LIST
              BlocBuilder<InvitationsCubit, InvitationsState>(
                buildWhen: (previous, current) =>
                    current is InvitationsLoading ||
                    current is MyInvitationsLoaded ||
                    current is InvitationsFailureState,
                builder: (context, state) {
                  if (state is InvitationsLoading) {
                    return const Padding(
                      padding: EdgeInsets.all(AppDimensions.space32),
                      child: AppLoading(),
                    );
                  }

                  if (state is MyInvitationsLoaded) {
                    final invitations = state.invitations;

                    if (invitations.isEmpty) {
                      return Container(
                        padding: const EdgeInsets.all(AppDimensions.space24),
                        decoration: BoxDecoration(
                          color: colors.surfaceSubtle,
                          borderRadius: BorderRadius.circular(
                            AppDimensions.radiusLg,
                          ),
                          border: Border.all(color: colors.border),
                        ),
                        child: Column(
                          children: [
                            Icon(LucideIcons.inbox,
                                size: 32, color: colors.textMuted),
                            AppDimensions.gap16,
                            Text(
                              'No tienes invitaciones pendientes',
                              style: AppTypography.bodySmall(context).copyWith(
                                color: colors.textMuted,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      );
                    }

                    return ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: invitations.length,
                      separatorBuilder: (_, __) => AppDimensions.gap12,
                      itemBuilder: (context, index) {
                        final inv = invitations[index];
                        return Container(
                          padding: const EdgeInsets.all(AppDimensions.space16),
                          decoration: BoxDecoration(
                            color: colors.surface,
                            borderRadius: BorderRadius.circular(
                              AppDimensions.radiusLg,
                            ),
                            border: Border.all(color: colors.border),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.05),
                                blurRadius: 10,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Icon(LucideIcons.building,
                                      size: 16, color: colors.primary),
                                  AppDimensions.gap8,
                                  Expanded(
                                    child: Text(
                                      inv.organizationName ??
                                          inv.organizationId,
                                      style: AppTypography.bodyLarge(context)
                                          .copyWith(
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              AppDimensions.gap8,
                              Text(
                                'Rol asignado: ${inv.operationalRole}',
                                style:
                                    AppTypography.bodySmall(context).copyWith(
                                  color: colors.textMuted,
                                ),
                              ),
                              AppDimensions.gap16,
                              Container(
                                padding:
                                    const EdgeInsets.all(AppDimensions.space12),
                                decoration: BoxDecoration(
                                  color: colors.primaryContainer,
                                  borderRadius: AppDimensions.borderRadiusMd,
                                ),
                                child: Row(
                                  children: [
                                    Icon(LucideIcons.mail,
                                        size: 16, color: colors.primary),
                                    AppDimensions.hGap8,
                                    Expanded(
                                      child: Text(
                                        'Revisa tu correo electrónico para obtener el código secreto de acceso y escríbelo debajo.',
                                        style: AppTypography.bodySmall(context)
                                            .copyWith(
                                          color: colors.onPrimaryContainer,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  }

                  return const SizedBox.shrink();
                },
              ),

              AppDimensions.gap32,
              Divider(color: colors.border),
              AppDimensions.gap32,

              // MANUAL TOKEN INPUT
              Text(
                '¿Tienes un código manual?',
                style: AppTypography.heading2(context),
              ),
              AppDimensions.gap8,
              Text(
                'Si recibiste un token secreto, ingrésalo aquí.',
                style: AppTypography.bodySmall(context).copyWith(
                  color: colors.textMuted,
                ),
              ),
              AppDimensions.gap16,
              Form(
                key: formKey,
                child: Column(
                  children: [
                    ShadInputFormField(
                      id: 'token',
                      controller: tokenController,
                      placeholder: const Text('Ej. MED-XXXX-YYYY'),
                      validator: (v) {
                        if (v.isEmpty) return 'El código es requerido';
                        return null;
                      },
                    ),
                    AppDimensions.gap16,
                    BlocBuilder<InvitationsCubit, InvitationsState>(
                      builder: (context, state) {
                        final isLoading = state is InvitationsLoading ||
                            context.watch<OnboardingCubit>().state
                                is OnboardingLoading;
                        return isLoading
                            ? const AppLoading()
                            : ShadButton.outline(
                                onPressed: () {
                                  if (formKey.currentState!.validate()) {
                                    context
                                        .read<InvitationsCubit>()
                                        .acceptInvitation(
                                          tokenController.text.trim(),
                                        );
                                  }
                                },
                                width: double.infinity,
                                child: const Text('Verificar Código Manual'),
                              );
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
