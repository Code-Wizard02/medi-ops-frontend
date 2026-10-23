import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../domain/patient_models.dart';
import '../../infrastructure/patients_repository.dart';

/// Pacientes que represento (HU-013): sólo relaciones activas y vigentes, cada una con
/// sus acciones habilitadas. Elegir un representado no evita la validación por recurso.
class RepresentedPage extends StatefulWidget {
  const RepresentedPage({super.key});

  @override
  State<RepresentedPage> createState() => _RepresentedPageState();
}

class _RepresentedPageState extends State<RepresentedPage> {
  late final Future<AppResult<List<Guardian>>> _future =
      serviceLocator<PatientsRepository>().represented();

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        backgroundColor: colors.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          icon: Icon(LucideIcons.arrowLeft, color: colors.textHeading),
          onPressed: () => context.canPop() ? context.pop() : context.go('/profile'),
        ),
        title: Text('Mis representados', style: AppTypography.heading3(context)),
      ),
      body: FutureBuilder<AppResult<List<Guardian>>>(
        future: _future,
        builder: (context, snapshot) {
          final result = snapshot.data;
          if (result == null) return const Center(child: CircularProgressIndicator());
          return switch (result) {
            FailureResult(failure: final f) => Center(child: Text(f.message)),
            Success(value: final list) when list.isEmpty => Center(
                child: Padding(
                  padding: AppDimensions.paddingPage,
                  child: Text(
                    'No representas a ningún paciente. La clínica registra la relación '
                    'con tu correo y define qué puedes hacer.',
                    textAlign: TextAlign.center,
                    style: AppTypography.bodyMedium(context).copyWith(color: colors.textMuted),
                  ),
                ),
              ),
            Success(value: final list) => ListView.separated(
                padding: AppDimensions.paddingPage,
                itemCount: list.length,
                separatorBuilder: (_, __) => AppDimensions.gap12,
                itemBuilder: (context, i) {
                  final g = list[i];
                  return Container(
                    padding: const EdgeInsets.all(AppDimensions.space16),
                    decoration: BoxDecoration(
                      border: Border.all(color: colors.border),
                      borderRadius: AppDimensions.borderRadiusLg,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(g.patientName, style: AppTypography.labelLarge(context)),
                        AppDimensions.gap4,
                        Text(
                          '${relationTypeLabels[g.relationType] ?? g.relationType}'
                          '${g.validUntil != null ? ' · vigente hasta ${formatDate(g.validUntil!)}' : ''}',
                          style: AppTypography.bodySmall(context).copyWith(color: colors.textMuted),
                        ),
                        AppDimensions.gap12,
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: g.enabledActions.isEmpty
                              ? [const Text('Sin acciones habilitadas todavía.')]
                              : [
                                  for (final a in g.enabledActions)
                                    ShadBadge(child: Text(guardianPermissionLabels[a] ?? a)),
                                ],
                        ),
                        if (g.enabledActions.contains('viewHistory') ||
                            g.enabledActions.contains('approveDoctorAccess')) ...[
                          AppDimensions.gap12,
                          ShadButton.outline(
                            size: ShadButtonSize.sm,
                            leading: const Icon(LucideIcons.fileText, size: 14),
                            onPressed: () =>
                                context.push('/profile/represented/${g.patientId}', extra: g),
                            child: const Text('Expediente y accesos'),
                          ),
                        ],
                      ],
                    ),
                  );
                },
              ),
          };
        },
      ),
    );
  }
}
