import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../domain/entities/invitation.dart';
import '../cubits/invitations_cubit.dart';
import '../cubits/invitations_state.dart';

/// Invitaciones recibidas, disponibles también después del alta (HU-005, HU-007a).
///
/// La lista no trae el token: el enlace del correo lo lleva. Pegar el enlace o el
/// código abre la invitación, que se acepta desde su propia pantalla.
class MyInvitationsPage extends StatelessWidget {
  const MyInvitationsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => serviceLocator<InvitationsCubit>()..fetchMyInvitations(),
      child: const _MyInvitationsView(),
    );
  }
}

class _MyInvitationsView extends HookWidget {
  const _MyInvitationsView();

  static const _roles = {
    'DOCTOR': 'Médico',
    'NURSE': 'Enfermería',
    'RECEPTIONIST': 'Recepción',
    'NONE': 'Sólo gestión',
  };
  static const _governance = {
    'ADMIN': 'Administrador',
    'MEMBER': 'Miembro',
  };

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final codeController = useTextEditingController();

    void openInvitation() {
      final raw = codeController.text.trim();
      if (raw.isEmpty) return;
      // Acepta el enlace completo (…/#/invitaciones/<token>) o sólo el código.
      final token = raw.split('/').where((s) => s.isNotEmpty).last;
      context.push('/invitaciones/$token');
    }

    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(LucideIcons.arrowLeft, color: colors.textHeading),
          onPressed: () => context.pop(),
        ),
        title: Text('Mis invitaciones', style: AppTypography.heading3(context)),
      ),
      body: SingleChildScrollView(
        padding: AppDimensions.paddingPage,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BlocBuilder<InvitationsCubit, InvitationsState>(
              builder: (context, state) {
                if (state is InvitationsInitial ||
                    state is InvitationsLoading) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (state is InvitationsFailureState) {
                  return Text(state.message,
                      style: TextStyle(color: colors.error));
                }
                if (state is MyInvitationsLoaded) {
                  if (state.invitations.isEmpty) {
                    return Text(
                      'No tienes invitaciones pendientes.',
                      style: AppTypography.bodyMedium(context)
                          .copyWith(color: colors.textMuted),
                    );
                  }
                  return Column(
                    children: [
                      for (final inv in state.invitations) ...[
                        _InvitationTile(invitation: inv),
                        AppDimensions.gap12,
                      ],
                    ],
                  );
                }
                return const SizedBox.shrink();
              },
            ),
            AppDimensions.gap32,
            Text('¿Tienes el enlace o el código?',
                style: AppTypography.labelLarge(context)),
            AppDimensions.gap8,
            Text(
              'Pégalo aquí para ver la invitación y aceptarla.',
              style: AppTypography.bodySmall(context)
                  .copyWith(color: colors.textMuted),
            ),
            AppDimensions.gap12,
            ShadInput(
              controller: codeController,
              placeholder: const Text('Enlace o código de invitación'),
              onSubmitted: (_) => openInvitation(),
            ),
            AppDimensions.gap12,
            ShadButton(
              onPressed: openInvitation,
              child: const Text('Ver invitación'),
            ),
          ],
        ),
      ),
    );
  }
}

class _InvitationTile extends StatelessWidget {
  const _InvitationTile({required this.invitation});

  final Invitation invitation;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final inv = invitation;
    final expires = inv.expiresAt.toLocal();
    return Container(
      padding: const EdgeInsets.all(AppDimensions.space16),
      decoration: BoxDecoration(
        border: Border.all(color: colors.border),
        borderRadius: AppDimensions.borderRadiusLg,
      ),
      child: Row(
        children: [
          Icon(LucideIcons.building, color: colors.primary),
          AppDimensions.hGap12,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(inv.organizationName ?? inv.organizationId,
                    style: AppTypography.labelLarge(context)),
                AppDimensions.gap4,
                Text(
                  '${_MyInvitationsView._governance[inv.governanceRole] ?? inv.governanceRole} · '
                  '${_MyInvitationsView._roles[inv.operationalRole] ?? inv.operationalRole}',
                  style: AppTypography.bodySmall(context)
                      .copyWith(color: colors.textMuted),
                ),
                AppDimensions.gap4,
                Text(
                  'Vence el ${expires.day.toString().padLeft(2, '0')}/'
                  '${expires.month.toString().padLeft(2, '0')}/${expires.year}',
                  style: AppTypography.bodySmall(context)
                      .copyWith(color: colors.textMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
