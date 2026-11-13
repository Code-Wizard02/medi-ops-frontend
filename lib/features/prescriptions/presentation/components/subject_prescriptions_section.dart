import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../clinical/presentation/components/clinical_dialogs.dart' show openSignedUrl;
import '../../../scheduling/presentation/components/scheduling_widgets.dart' show SchedulingCard;
import '../../domain/prescription_models.dart';
import '../../infrastructure/prescriptions_repository.dart';
import 'prescription_widgets.dart';

/// Recetas del paciente o de su representado, por organización (HU-039).
///
/// [patientId] null es el propio expediente; con un patientId es el de un representado
/// y el servidor exige `viewPrescriptions` al tutor.
class SubjectPrescriptionsSection extends StatefulWidget {
  const SubjectPrescriptionsSection({super.key, this.patientId});

  final String? patientId;

  @override
  State<SubjectPrescriptionsSection> createState() => _SubjectPrescriptionsSectionState();
}

class _SubjectPrescriptionsSectionState extends State<SubjectPrescriptionsSection> {
  final _repo = serviceLocator<PrescriptionsRepository>();
  late final Future<AppResult<List<SubjectPrescriptionGroup>>> _future = _repo.forSubject(
    patientId: widget.patientId,
  );

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    return SchedulingCard(
      title: 'Recetas',
      icon: LucideIcons.pill,
      subtitle: 'Documento informativo, sin validez oficial.',
      child: FutureBuilder<AppResult<List<SubjectPrescriptionGroup>>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const Padding(
              padding: EdgeInsets.all(AppDimensions.space12),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          return switch (snapshot.data) {
            Success(value: final groups) when groups.any((g) => g.prescriptions.isNotEmpty) =>
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final g in groups.where((g) => g.prescriptions.isNotEmpty)) ...[
                    AppDimensions.gap12,
                    Text(
                      g.organizationName.isEmpty ? 'Organización' : g.organizationName,
                      style: AppTypography.labelMedium(context),
                    ),
                    AppDimensions.gap8,
                    for (final rx in g.prescriptions)
                      PrescriptionTile(
                        rx: rx,
                        actions: [
                          ShadButton.ghost(
                            size: ShadButtonSize.sm,
                            leading: const Icon(LucideIcons.fileDown, size: 14),
                            onPressed: () => openSignedUrl(
                              context,
                              _repo.subjectPdf(rx.prescriptionId, patientId: widget.patientId),
                            ),
                            child: const Text('PDF'),
                          ),
                        ],
                      ),
                  ],
                ],
              ),
            Success() => Text('Todavía no hay recetas.', style: muted),
            FailureResult(failure: final f) => Text(f.message, style: muted),
            null => const SizedBox.shrink(),
          };
        },
      ),
    );
  }
}
