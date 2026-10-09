import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../profile/domain/entities/organization_context.dart';
import '../cubits/organizations_cubit.dart';
import '../cubits/organizations_state.dart';

class ActiveOrganizationSelector extends StatelessWidget {
  const ActiveOrganizationSelector({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final authState = context.watch<AuthCubit>().state;

    if (authState is! Authenticated) return const SizedBox.shrink();

    // Sólo se puede activar una organización con membresía vigente (HU-006b).
    final memberships = authState.profile.memberships
        .where((m) => m.status == 'ACTIVE')
        .toList();

    if (memberships.isEmpty) {
      return const SizedBox.shrink();
    }

    return BlocBuilder<OrganizationsCubit, OrganizationsState>(
      buildWhen: (previous, current) => current is ActiveOrganizationLoaded,
      builder: (context, state) {
        String? activeId;
        if (state is ActiveOrganizationLoaded) {
          activeId = state.organizationId;
        }

        final activeMembership =
            memberships.cast<OrganizationContext?>().firstWhere(
                  (m) => m?.organizationId == activeId,
                  orElse: () => null,
                );

        return ShadSelect<OrganizationContext?>(
          placeholder: const Text('Seleccionar organización'),
          initialValue: activeMembership,
          onChanged: (OrganizationContext? selected) {
            if (selected == null) {
              // Option "Agregar nuevo consultorio"
              context.push('/onboarding/route-selection');
              return;
            }
            if (selected.organizationId != activeId) {
              context
                  .read<OrganizationsCubit>()
                  .setActiveOrganization(selected.organizationId);
            }
          },
          options: [
            ...memberships.map((m) {
              final isSelected = m.organizationId == activeId;
              return ShadOption<OrganizationContext?>(
                value: m,
                child: Row(
                  children: [
                    Icon(
                      LucideIcons.building,
                      size: 16,
                      color: isSelected ? colors.primary : colors.textHeading,
                    ),
                    AppDimensions.hGap8,
                    Expanded(
                      child: Text(
                        m.name,
                        style: AppTypography.bodySmall(context).copyWith(
                          fontWeight:
                              isSelected ? FontWeight.bold : FontWeight.normal,
                          color:
                              isSelected ? colors.primary : colors.textHeading,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (isSelected) ...[
                      AppDimensions.hGap8,
                      Icon(LucideIcons.checkCircle2,
                          size: 16, color: colors.primary),
                    ],
                  ],
                ),
              );
            }),
            const Divider(height: 1),
            ShadOption<OrganizationContext?>(
              value: null,
              child: Row(
                children: [
                  Icon(LucideIcons.plusCircle, size: 16, color: colors.primary),
                  AppDimensions.hGap8,
                  Expanded(
                    child: Text(
                      'Agregar un nuevo consultorio',
                      style: AppTypography.bodySmall(context).copyWith(
                        fontWeight: FontWeight.bold,
                        color: colors.primary,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ],
          selectedOptionBuilder: (context, value) {
            if (value == null) {
              return Text('Agregar un nuevo consultorio',
                  style: AppTypography.bodySmall(context));
            }
            return Row(
              children: [
                Icon(LucideIcons.building, size: 16, color: colors.primary),
                AppDimensions.hGap8,
                Expanded(
                  child: Text(
                    value.name,
                    style: AppTypography.bodySmall(context).copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}