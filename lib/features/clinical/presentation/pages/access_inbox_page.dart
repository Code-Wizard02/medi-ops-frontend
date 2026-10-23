import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../organizations/presentation/cubits/organizations_cubit.dart';
import '../../../organizations/presentation/cubits/organizations_state.dart';
import '../../../patients/presentation/components/patient_dialogs.dart'
    show activeOrganizationId, toast;
import '../../domain/clinical_models.dart';
import '../../infrastructure/clinical_repository.dart';
import '../components/clinical_dialogs.dart';

/// Bandeja de solicitudes de acceso de la organización (AP-59, HU-019).
///
/// Sólo para quien tiene `access.authorize`. Aprobar o rechazar exige motivo y queda
/// como EXCEPCION_AUDITADA; nadie aprueba su propia solicitud.
class AccessInboxPage extends StatefulWidget {
  const AccessInboxPage({super.key});

  @override
  State<AccessInboxPage> createState() => _AccessInboxPageState();
}

class _AccessInboxPageState extends State<AccessInboxPage> {
  final _repo = serviceLocator<ClinicalRepository>();
  Future<AppResult<List<DoctorAccess>>>? _future;
  String? _org;

  void _reload(String org) {
    _org = org;
    _future = _repo.inbox(org);
  }

  Future<void> _decide(DoctorAccess a) async {
    final decision = await DecideAccessDialog.show(context, a);
    if (decision == null || !mounted || _org == null) return;
    final result = await _repo.decideAsAuthority(_org!, a.patientId, a.doctorUserId,
        grant: decision.grant, reason: decision.reason, days: decision.days);
    if (!mounted) return;
    switch (result) {
      case Success():
        toast(context, decision.grant ? 'Acceso otorgado.' : 'Solicitud rechazada.');
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
    setState(() => _reload(_org!));
  }

  /// Mi id, salvo en una SOLO_PRACTICE, donde el médico dueño resuelve lo suyo.
  String? _ownId(String org) {
    final auth = context.read<AuthCubit>().state;
    if (auth is! Authenticated) return null;
    final solo =
        auth.profile.memberships.any((m) => m.organizationId == org && m.type == 'SOLO_PRACTICE');
    return solo ? null : auth.profile.id;
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return BlocBuilder<OrganizationsCubit, OrganizationsState>(
      builder: (context, _) {
        final org = activeOrganizationId(context);
        if (org == null) return const Center(child: CircularProgressIndicator());
        if (org != _org) _reload(org);
        final ownId = _ownId(org);
        return SingleChildScrollView(
          padding: AppDimensions.paddingPage,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Solicitudes de acceso', style: AppTypography.heading2(context)),
              AppDimensions.gap4,
              Text(
                'Médicos que piden ver un expediente. Resuélvelas cuando el paciente no tenga '
                'cuenta vinculada ni tutor que pueda hacerlo.',
                style: AppTypography.bodySmall(context).copyWith(color: colors.textMuted),
              ),
              AppDimensions.gap16,
              FutureBuilder<AppResult<List<DoctorAccess>>>(
                future: _future,
                builder: (context, snapshot) {
                  final result = snapshot.data;
                  if (result == null) return const Center(child: CircularProgressIndicator());
                  return switch (result) {
                    FailureResult(failure: final f) => Text(f.message),
                    Success(value: final list) when list.isEmpty => Text(
                        'No hay solicitudes pendientes.',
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
                              child: Padding(
                                padding: const EdgeInsets.all(AppDimensions.space12),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${a.doctorLabel} → '
                                            '${a.patientName.isNotEmpty ? a.patientName : a.patientId}',
                                            style: AppTypography.labelLarge(context),
                                          ),
                                          Text(
                                            '${accessScopeLabels[a.scope] ?? a.scope} · '
                                            '${a.requestedDays} días · '
                                            '${formatDateTime(a.requestedAt)}',
                                            style: AppTypography.bodySmall(context)
                                                .copyWith(color: colors.textMuted),
                                          ),
                                          AppDimensions.gap4,
                                          Text('Motivo: ${a.reason}'),
                                        ],
                                      ),
                                    ),
                                    ShadButton.ghost(
                                      size: ShadButtonSize.sm,
                                      onPressed: () => context.go('/patients/${a.patientId}'),
                                      child: const Text('Ficha'),
                                    ),
                                    if (a.doctorUserId == ownId)
                                      Text('Tu solicitud',
                                          style: AppTypography.bodySmall(context)
                                              .copyWith(color: colors.textMuted))
                                    else
                                      ShadButton.outline(
                                        size: ShadButtonSize.sm,
                                        onPressed: () => _decide(a),
                                        child: const Text('Resolver'),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                  };
                },
              ),
            ],
          ),
        );
      },
    );
  }
}
