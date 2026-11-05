import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../organizations/presentation/cubits/organizations_cubit.dart';
import '../../../organizations/presentation/cubits/organizations_state.dart';
import '../../../patients/domain/patient_models.dart' show formatDate;
import '../../../patients/presentation/components/patient_dialogs.dart' show activeOrganizationId;
import '../../domain/clinical_models.dart';
import '../../infrastructure/clinical_repository.dart';
import '../components/clinical_dialogs.dart';

/// Mis pacientes (AP-62): con acceso vigente o con mi solicitud abierta (HU-014, HU-018).
class MyPatientsPage extends StatefulWidget {
  const MyPatientsPage({super.key});

  @override
  State<MyPatientsPage> createState() => _MyPatientsPageState();
}

class _MyPatientsPageState extends State<MyPatientsPage> {
  String _status = 'ACTIVE';

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return BlocBuilder<OrganizationsCubit, OrganizationsState>(
      builder: (context, _) {
        final org = activeOrganizationId(context);
        if (org == null) return const Center(child: CircularProgressIndicator());
        return SingleChildScrollView(
          padding: AppDimensions.paddingPage,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Mis pacientes', style: AppTypography.heading2(context)),
              AppDimensions.gap4,
              Text(
                'Pacientes cuyo expediente puedes consultar en esta organización. Para ver otro, '
                'ábrelo desde Pacientes y solicita acceso.',
                style: AppTypography.bodySmall(context).copyWith(color: colors.textMuted),
              ),
              AppDimensions.gap16,
              Wrap(
                spacing: AppDimensions.space8,
                children: [
                  for (final (value, label) in const [
                    ('ACTIVE', 'Con acceso vigente'),
                    ('PENDING', 'Solicitudes abiertas'),
                  ])
                    value == _status
                        ? ShadButton.secondary(
                            size: ShadButtonSize.sm, onPressed: () {}, child: Text(label))
                        : ShadButton.ghost(
                            size: ShadButtonSize.sm,
                            onPressed: () => setState(() => _status = value),
                            child: Text(label),
                          ),
                ],
              ),
              AppDimensions.gap16,
              _AccessList(
                key: ValueKey('$org/$_status'),
                load: () => serviceLocator<ClinicalRepository>().myPatients(org, status: _status),
                empty: _status == 'ACTIVE'
                    ? 'Todavía no tienes acceso a ningún expediente.'
                    : 'No tienes solicitudes abiertas.',
              ),
            ],
          ),
        );
      },
    );
  }
}

class _AccessList extends StatefulWidget {
  const _AccessList({super.key, required this.load, required this.empty});

  final Future<AppResult<List<DoctorAccess>>> Function() load;
  final String empty;

  @override
  State<_AccessList> createState() => _AccessListState();
}

class _AccessListState extends State<_AccessList> {
  late final Future<AppResult<List<DoctorAccess>>> _future = widget.load();

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return FutureBuilder<AppResult<List<DoctorAccess>>>(
      future: _future,
      builder: (context, snapshot) {
        final result = snapshot.data;
        if (result == null) return const Center(child: CircularProgressIndicator());
        return switch (result) {
          FailureResult(failure: final f) => Text(f.message),
          Success(value: final list) when list.isEmpty => Text(widget.empty,
              style: AppTypography.bodyMedium(context).copyWith(color: colors.textMuted)),
          Success(value: final list) => Column(
              children: [
                for (final a in list)
                  Card(
                    margin: const EdgeInsets.only(bottom: AppDimensions.space8),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      side: BorderSide(color: colors.border),
                      borderRadius: AppDimensions.borderRadiusMd,
                    ),
                    child: ListTile(
                      title: Text(a.patientName.isNotEmpty ? a.patientName : a.patientId),
                      subtitle: Text(a.isActive
                          ? '${accessScopeLabels[a.scope] ?? a.scope} · hasta '
                              '${a.expiresAt != null ? formatDate(a.expiresAt!) : '—'}'
                          : 'Solicitado el ${formatDateTime(a.requestedAt)} · ${a.reason}'),
                      trailing: AccessStatusBadge(a.status),
                      onTap: () => context.go('/patients/${a.patientId}'),
                    ),
                  ),
              ],
            ),
        };
      },
    );
  }
}
