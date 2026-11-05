import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../cubits/members_cubit.dart';
import '../cubits/members_state.dart';

class MembersView extends StatelessWidget {
  const MembersView({
    super.key,
    required this.organizationId,
  });

  final String organizationId;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);

    return Column(
      children: [
        _MembersFilterBar(organizationId: organizationId),
        Expanded(child: _buildList(context, colors)),
      ],
    );
  }

  Widget _buildList(BuildContext context, AppColors colors) {
    return BlocBuilder<MembersCubit, MembersState>(
      builder: (context, state) {
        if (state is MembersInitial || state is MembersLoading) {
          return const Center(child: CircularProgressIndicator());
        }

        if (state is MembersFailureState) {
          return Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(state.message, style: AppTypography.bodyMedium(context)),
                AppDimensions.gap16,
                ShadButton(
                  onPressed: () {
                    context
                        .read<MembersCubit>()
                        .fetchMembers(organizationId: organizationId);
                  },
                  child: const Text('Reintentar'),
                ),
              ],
            ),
          );
        }

        if (state is MembersLoaded) {
          final items = state.paginatedList.items;
          final cubit = context.read<MembersCubit>();
          if (items.isEmpty && cubit.hasFilters) {
            return Center(
              child: Text('Ningún miembro coincide con los filtros.',
                  style: AppTypography.bodyMedium(context)
                      .copyWith(color: colors.textMuted)),
            );
          }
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
                        Icon(LucideIcons.users,
                            size: 48, color: colors.primary),
                        AppDimensions.gap16,
                        Text(
                          'Aún no hay miembros en tu equipo',
                          style: AppTypography.heading3(context),
                          textAlign: TextAlign.center,
                        ),
                        AppDimensions.gap8,
                        Text(
                          'Invita a doctores, administradores y otros miembros para empezar a colaborar. Así es como se verá tu equipo:',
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
                        _MockMemberTile(
                          name: 'Dra. Sarah Jenkins',
                          role: 'Médico (Atiende pacientes)',
                          status: 'Activo',
                          colors: colors,
                        ),
                        const Divider(),
                        _MockMemberTile(
                          name: 'Carlos Mendoza',
                          role: 'Administrador',
                          status: 'Activo',
                          colors: colors,
                        ),
                        const Divider(),
                        _MockMemberTile(
                          name: 'Lucía Fernández',
                          role: 'Recepcionista',
                          status: 'Invitado',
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
                        context
                            .read<MembersCubit>()
                            .loadMore(organizationId: organizationId);
                      },
                      child: const Text('Cargar más'),
                    ),
                  ),
                );
              }

              final member = items[index];
              return ListTile(
                leading: CircleAvatar(
                  backgroundColor: colors.primaryContainer,
                  child: Text(
                    member.fullName.isNotEmpty
                        ? member.fullName[0].toUpperCase()
                        : '?',
                    style: TextStyle(color: colors.primary),
                  ),
                ),
                title: Text(member.fullName),
                subtitle: Text(
                    '${member.governanceRole} • ${member.operationalRole}'),
                trailing: Text(
                  member.status,
                  style: TextStyle(
                    color: member.status == 'ACTIVE'
                        ? Colors.green
                        : colors.textMuted,
                  ),
                ),
                onTap: () => _showManageMemberDialog(context, member),
              );
            },
          );
        }

        return const SizedBox.shrink();
      },
    );
  }

  void _showManageMemberDialog(BuildContext context, dynamic member) {
    final cubit = context.read<MembersCubit>();
    final toaster = ShadToaster.of(context);

    Future<void> run(Future<String?> action, String successMessage) async {
      final error = await action;
      toaster.show(error == null
          ? ShadToast(title: Text(successMessage))
          : ShadToast.destructive(
              title: const Text('No se pudo aplicar el cambio'),
              description: Text(error),
            ));
    }

    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        String selectedGovernance = member.governanceRole;
        String selectedOperational = member.operationalRole;

        return StatefulBuilder(
          builder: (context, setState) {
            return ShadDialog(
              title: Text('Gestionar a ${member.fullName}'),
              description: const Text(
                  'Modifica los roles o cambia el estado de este miembro.'),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppDimensions.gap16,
                  ShadSelect<String>(
                    initialValue: selectedGovernance,
                    placeholder: const Text('Rol de Gobernanza'),
                    options: const [
                      ShadOption(
                          value: 'MEMBER', child: Text('Miembro regular')),
                      ShadOption(value: 'ADMIN', child: Text('Administrador')),
                      ShadOption(value: 'OWNER', child: Text('Propietario')),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setState(() => selectedGovernance = val);
                      }
                    },
                    selectedOptionBuilder: (context, value) => Text(value),
                  ),
                  AppDimensions.gap16,
                  ShadSelect<String>(
                    initialValue: selectedOperational,
                    placeholder: const Text('Rol Operativo'),
                    options: const [
                      ShadOption(
                          value: 'NONE', child: Text('Ninguno (Sólo gestión)')),
                      ShadOption(value: 'DOCTOR', child: Text('Médico')),
                      ShadOption(value: 'NURSE', child: Text('Enfermero/a')),
                      ShadOption(
                          value: 'RECEPTIONIST', child: Text('Recepcionista')),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setState(() => selectedOperational = val);
                      }
                    },
                    selectedOptionBuilder: (context, value) => Text(value),
                  ),
                  AppDimensions.gap24,
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      if (member.status == 'ACTIVE')
                        ShadButton.destructive(
                          onPressed: () {
                            Navigator.pop(dialogContext);
                            run(
                              cubit.updateMemberStatus(
                                organizationId: organizationId,
                                userId: member.userId,
                                status: 'SUSPENDED',
                              ),
                              'Membresía suspendida.',
                            );
                          },
                          child: const Text('Suspender'),
                        )
                      else if (member.status == 'SUSPENDED')
                        ShadButton.outline(
                          onPressed: () {
                            Navigator.pop(dialogContext);
                            run(
                              cubit.updateMemberStatus(
                                organizationId: organizationId,
                                userId: member.userId,
                                status: 'ACTIVE',
                              ),
                              'Membresía reactivada.',
                            );
                          },
                          child: const Text('Reactivar'),
                        )
                      else
                        const SizedBox.shrink(),
                      Row(
                        children: [
                          ShadButton.outline(
                            onPressed: () => Navigator.pop(dialogContext),
                            child: const Text('Cancelar'),
                          ),
                          AppDimensions.gap8,
                          ShadButton(
                            onPressed: () {
                              Navigator.pop(dialogContext);
                              final governanceChanged =
                                  selectedGovernance != member.governanceRole;
                              final operationalChanged =
                                  selectedOperational != member.operationalRole;
                              if (!governanceChanged && !operationalChanged) {
                                return;
                              }
                              run(
                                cubit.updateMemberRoles(
                                  organizationId: organizationId,
                                  userId: member.userId,
                                  governanceRole: governanceChanged
                                      ? selectedGovernance
                                      : null,
                                  operationalRole: operationalChanged
                                      ? selectedOperational
                                      : null,
                                ),
                                'Roles actualizados.',
                              );
                            },
                            child: const Text('Guardar'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

// Filtros de HU-007: estado de la membresía, rol de gobierno y rol operativo.
class _MembersFilterBar extends StatelessWidget {
  const _MembersFilterBar({required this.organizationId});

  final String organizationId;

  static const _statuses = {
    'ACTIVE': 'Activos',
    'SUSPENDED': 'Suspendidos',
    'PENDING': 'Pendientes',
  };
  static const _governance = {
    'OWNER': 'Propietarios',
    'ADMIN': 'Administradores',
    'MEMBER': 'Miembros',
  };
  static const _roles = {
    'DOCTOR': 'Médicos',
    'NURSE': 'Enfermería',
    'RECEPTIONIST': 'Recepción',
    'NONE': 'Sólo gestión',
  };

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<MembersCubit>();

    Widget select(
      String allLabel,
      Map<String, String> options,
      String? value,
      void Function(String?) onChanged,
    ) {
      return ShadSelect<String>(
        initialValue: value ?? '',
        minWidth: 170,
        options: [
          ShadOption(value: '', child: Text(allLabel)),
          for (final e in options.entries)
            ShadOption(value: e.key, child: Text(e.value)),
        ],
        selectedOptionBuilder: (context, v) =>
            Text(v.isEmpty ? allLabel : options[v] ?? v),
        onChanged: (v) => onChanged(v == null || v.isEmpty ? null : v),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(AppDimensions.space16,
          AppDimensions.space16, AppDimensions.space16, 0),
      child: Wrap(
        spacing: AppDimensions.space12,
        runSpacing: AppDimensions.space8,
        children: [
          select(
              'Todos los estados',
              _statuses,
              cubit.statusFilter,
              (v) => cubit.applyFilters(
                    organizationId: organizationId,
                    status: v,
                    governanceRole: cubit.governanceRoleFilter,
                    operationalRole: cubit.operationalRoleFilter,
                  )),
          select(
              'Toda la gobernanza',
              _governance,
              cubit.governanceRoleFilter,
              (v) => cubit.applyFilters(
                    organizationId: organizationId,
                    status: cubit.statusFilter,
                    governanceRole: v,
                    operationalRole: cubit.operationalRoleFilter,
                  )),
          select(
              'Todos los roles',
              _roles,
              cubit.operationalRoleFilter,
              (v) => cubit.applyFilters(
                    organizationId: organizationId,
                    status: cubit.statusFilter,
                    governanceRole: cubit.governanceRoleFilter,
                    operationalRole: v,
                  )),
        ],
      ),
    );
  }
}

class _MockMemberTile extends StatelessWidget {
  final String name;
  final String role;
  final String status;
  final AppColors colors;

  const _MockMemberTile({
    required this.name,
    required this.role,
    required this.status,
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
      subtitle: Text(role),
      trailing: Text(
        status,
        style: TextStyle(
          color: status == 'Activo' ? Colors.green : colors.textMuted,
        ),
      ),
    );
  }
}
