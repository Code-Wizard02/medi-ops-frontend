import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/app_loading.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../cubits/invitations_cubit.dart';
import '../cubits/invitations_state.dart';

class InvitationResolutionPage extends StatelessWidget {
  const InvitationResolutionPage({super.key, required this.token});

  final String token;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) =>
          serviceLocator<InvitationsCubit>()..fetchInvitationDetails(token),
      child: _InvitationResolutionView(token: token),
    );
  }
}

class _InvitationResolutionView extends StatelessWidget {
  const _InvitationResolutionView({required this.token});

  final String token;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final authState = context.watch<AuthCubit>().state;
    final isLoggedIn = authState is Authenticated;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(
        title: Text(
          'Resolución de Invitación',
          style: AppTypography.heading3(context),
        ),
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: colors.border),
        ),
      ),
      body: SafeArea(
        child: BlocConsumer<InvitationsCubit, InvitationsState>(
          listener: (context, state) {
            if (state is InvitationAccepted) {
              ShadToaster.of(context).show(
                const ShadToast(
                  title: Text('¡Invitación aceptada!'),
                  description: Text('Ahora eres parte de la organización.'),
                ),
              );
              context.read<AuthCubit>().refreshProfile();
              context.go('/home');
            } else if (state is InvitationsFailureState) {
              ShadToaster.of(context).show(
                ShadToast.destructive(
                  title: const Text('Error'),
                  description: Text(state.message),
                ),
              );
            }
          },
          builder: (context, state) {
            if (state is InvitationsLoading) {
              return const AppLoading.page(
                  message: 'Verificando invitación...');
            }

            if (state is InvitationDetailsLoaded) {
              final inv = state.invitation;
              return Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                      maxWidth: AppDimensions.maxWidthForm),
                  child: Padding(
                    padding: AppDimensions.paddingPage,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          width: AppDimensions.iconHero + AppDimensions.space24,
                          height:
                              AppDimensions.iconHero + AppDimensions.space24,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: colors.primaryContainer,
                            borderRadius: AppDimensions.borderRadiusXl,
                          ),
                          child: Icon(
                            LucideIcons.mail,
                            size: AppDimensions.iconHero,
                            color: colors.primary,
                          ),
                        ),
                        AppDimensions.gap24,
                        Text(
                          'Has sido invitado a unirte a',
                          textAlign: TextAlign.center,
                          style: AppTypography.bodyMedium(context).copyWith(
                            color: colors.textMuted,
                          ),
                        ),
                        AppDimensions.gap8,
                        Text(
                          inv.organizationName ?? inv.organizationId,
                          textAlign: TextAlign.center,
                          style: AppTypography.heading1(context),
                        ),
                        AppDimensions.gap32,
                        if (!isLoggedIn) ...[
                          Container(
                            padding: AppDimensions.paddingCardCompact,
                            decoration: BoxDecoration(
                              color: colors.infoContainer,
                              borderRadius: AppDimensions.borderRadiusMd,
                            ),
                            child: Row(
                              children: [
                                Icon(LucideIcons.info,
                                    size: AppDimensions.iconMd,
                                    color: colors.info),
                                AppDimensions.hGap8,
                                Expanded(
                                  child: Text(
                                    'Debes iniciar sesión con la cuenta de correo invitada para poder aceptar.',
                                    style: AppTypography.bodySmall(context)
                                        .copyWith(color: colors.onInfo),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          AppDimensions.gap16,
                          ShadButton(
                            onPressed: () {
                              final encodedReturnTo =
                                  Uri.encodeComponent('/invitaciones/$token');
                              context.go('/?returnTo=$encodedReturnTo');
                            },
                            width: double.infinity,
                            child: const Text('Ir al Inicio de Sesión'),
                          ),
                        ] else ...[
                          ShadButton(
                            onPressed: () {
                              context
                                  .read<InvitationsCubit>()
                                  .acceptInvitation(token);
                            },
                            width: double.infinity,
                            child: const Text('Aceptar Invitación'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            }

            return Center(
              child: Padding(
                padding: AppDimensions.paddingPage,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(AppDimensions.space16),
                      decoration: BoxDecoration(
                        color: colors.warningContainer,
                        borderRadius: AppDimensions.borderRadiusXl,
                      ),
                      child: Icon(LucideIcons.alertTriangle,
                          color: colors.warning, size: AppDimensions.iconXl),
                    ),
                    AppDimensions.gap16,
                    Text(
                      'Invitación no encontrada',
                      style: AppTypography.heading3(context),
                    ),
                    AppDimensions.gap8,
                    Text(
                      'No se pudieron cargar los detalles. La invitación puede ser inválida o haber expirado.',
                      textAlign: TextAlign.center,
                      style: AppTypography.bodyMedium(context).copyWith(
                        color: colors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}