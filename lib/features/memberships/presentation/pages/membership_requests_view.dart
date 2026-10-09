import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:uuid/uuid.dart';

import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../cubits/membership_requests_cubit.dart';
import '../cubits/membership_requests_state.dart';

class MembershipRequestsView extends StatelessWidget {
  const MembershipRequestsView({
    super.key,
    required this.organizationId,
  });

  final String organizationId;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return BlocBuilder<MembershipRequestsCubit, MembershipRequestsState>(
      builder: (context, state) {
        if (state is MembershipRequestsInitial ||
            state is MembershipRequestsLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        if (state is MembershipRequestsFailureState) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(state.message, style: AppTypography.bodyMedium(context)),
                AppDimensions.gap16,
                ShadButton(
                  onPressed: () {
                    context
                        .read<MembershipRequestsCubit>()
                        .fetchRequests(organizationId: organizationId);
                  },
                  child: const Text('Reintentar'),
                ),
              ],
            ),
          );
        }

        if (state is MembershipRequestsLoaded) {
          final items = state.paginatedList.items;
          if (items.isEmpty) {
            return SingleChildScrollView(
              padding: AppDimensions.paddingPage,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(AppDimensions.space32),
                    decoration: BoxDecoration(
                      color: colors.primaryContainer.withValues(alpha: 0.3),
                      borderRadius: AppDimensions.borderRadiusLg,
                      border: Border.all(
                        color: colors.primary.withValues(alpha: 0.2),
                        style: BorderStyle.solid,
                      ),
                    ),
                    child: Column(
                      children: [
                        Icon(LucideIcons.inbox,
                            size: 48, color: colors.primary),
                        AppDimensions.gap16,
                        Text(
                          'No hay solicitudes pendientes',
                          style: AppTypography.heading3(context),
                          textAlign: TextAlign.center,
                        ),
                        AppDimensions.gap8,
                        Text(
                          'Cuando doctores u otros miembros soliciten unirse a tu equipo, aparecerán aquí para que puedas aprobarlos o rechazarlos.',
                          style: AppTypography.bodyMedium(context)
                              .copyWith(color: colors.textMuted),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                  AppDimensions.gap32,
                  Text('Vista previa',
                      style: AppTypography.labelLarge(context)),
                  AppDimensions.gap12,
                  Opacity(
                    opacity: 0.5,
                    child: Column(
                      children: [
                        _MockRequestTile(
                          name: 'Dr. Roberto Sánchez',
                          specialty: 'Cardiología',
                          colors: colors,
                        ),
                        const Divider(),
                        _MockRequestTile(
                          name: 'Elena Martínez',
                          specialty: 'No especificada',
                          colors: colors,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }

          return ListView.separated(
            padding: AppDimensions.paddingPage,
            itemCount:
                items.length + (state.paginatedList.nextToken != null ? 1 : 0),
            separatorBuilder: (context, index) => const Divider(),
            itemBuilder: (context, index) {
              if (index == items.length) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16.0),
                    child: ShadButton.outline(
                      onPressed: () {
                        context.read<MembershipRequestsCubit>().loadMore();
                      },
                      child: const Text('Cargar más'),
                    ),
                  ),
                );
              }

              final request = items[index];
              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: colors.primaryContainer,
                  child: Text(
                    request.fullName.isNotEmpty
                        ? request.fullName[0].toUpperCase()
                        : '?',
                    style: TextStyle(color: colors.primary),
                  ),
                ),
                title: Text(request.fullName),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                        'Especialidad: ${request.specialty ?? 'No especificada'}'),
                    if (request.reason != null) ...[
                      AppDimensions.gap4,
                      Text('Motivo: ${request.reason}',
                          style: const TextStyle(fontStyle: FontStyle.italic)),
                    ]
                  ],
                ),
                isThreeLine: request.reason != null,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Rechazar',
                      icon: const Icon(LucideIcons.x, color: Colors.red),
                      onPressed: () =>
                          _resolveRequest(context, request.userId, 'REJECTED'),
                    ),
                    IconButton(
                      tooltip: 'Aprobar',
                      icon: const Icon(LucideIcons.check, color: Colors.green),
                      onPressed: () =>
                          _resolveRequest(context, request.userId, 'APPROVED'),
                    ),
                  ],
                ),
              );
            },
          );
        }

        return const SizedBox.shrink();
      },
    );
  }

  void _resolveRequest(BuildContext context, String userId, String decision) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final reasonController = TextEditingController();
        return ShadDialog(
          title: Text(decision == 'APPROVED'
              ? 'Aprobar Solicitud'
              : 'Rechazar Solicitud'),
          description: const Text(
              'Por favor, ingresa un motivo para la decisión (opcional).'),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AppDimensions.gap16,
              ShadInput(
                controller: reasonController,
                placeholder: const Text('Motivo'),
              ),
              AppDimensions.gap24,
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  ShadButton.outline(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: const Text('Cancelar'),
                  ),
                  AppDimensions.gap8,
                  ShadButton(
                    onPressed: () {
                      Navigator.pop(dialogContext);
                      context.read<MembershipRequestsCubit>().resolveRequest(
                            organizationId: organizationId,
                            userId: userId,
                            decision: decision,
                            reason: reasonController.text.trim(),
                            idempotencyKey: const Uuid().v4(),
                          );
                    },
                    child: const Text('Confirmar'),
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

class _MockRequestTile extends StatelessWidget {
  final String name;
  final String specialty;
  final AppColors colors;

  const _MockRequestTile({
    required this.name,
    required this.specialty,
    required this.colors,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      leading: CircleAvatar(
        backgroundColor: colors.primaryContainer,
        child: Text(
          name[0],
          style: TextStyle(color: colors.primary),
        ),
      ),
      title: Text(name),
      subtitle: Text('Especialidad: $specialty'),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(LucideIcons.x, color: colors.error, size: 20),
          AppDimensions.hGap16,
          Icon(LucideIcons.check, color: Colors.green, size: 20),
        ],
      ),
    );
  }
}