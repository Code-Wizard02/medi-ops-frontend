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
import '../../../patients/presentation/components/patient_dialogs.dart' show activeOrganizationId;
import '../../domain/telemedicine_models.dart';
import '../../infrastructure/telemedicine_repository.dart';
import '../components/referral_widgets.dart';

/// Bandeja de interconsultas del médico receptor en la organización activa (HU-037, AP-85).
///
/// Pendientes y aceptadas. Al aceptar puede abrir el expediente, sólo para leer, hasta que
/// cierre con su conclusión o la interconsulta venza.
class ReferralsInboxPage extends StatefulWidget {
  const ReferralsInboxPage({super.key});

  @override
  State<ReferralsInboxPage> createState() => _ReferralsInboxPageState();
}

class _ReferralsInboxPageState extends State<ReferralsInboxPage> {
  final _repo = serviceLocator<TelemedicineRepository>();
  String? _org;
  Future<AppResult<ReferralPage>>? _future;

  void _load(String org) {
    _org = org;
    _future = _repo.inbox(org);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    final auth = context.read<AuthCubit>().state;
    final userId = auth is Authenticated ? auth.profile.id : '';
    return BlocBuilder<OrganizationsCubit, OrganizationsState>(
      builder: (context, _) {
        final org = activeOrganizationId(context);
        if (org == null) return const Center(child: CircularProgressIndicator());
        if (org != _org) _load(org);
        return SingleChildScrollView(
          padding: AppDimensions.paddingPage,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Interconsultas', style: AppTypography.heading2(context)),
              AppDimensions.gap4,
              Text(
                'Las que te pidieron en esta organización. Hasta aceptar no ves el expediente; '
                'después, sólo lo lees hasta cerrar o hasta que venza.',
                style: muted,
              ),
              AppDimensions.gap16,
              FutureBuilder<AppResult<ReferralPage>>(
                future: _future,
                builder: (context, snapshot) =>
                    switch (snapshot.connectionState == ConnectionState.done
                    ? snapshot.data
                    : null) {
                      null => const Center(child: CircularProgressIndicator()),
                      FailureResult(failure: final f) => Text(f.message, style: muted),
                      Success(value: final page) when page.items.isEmpty => Text(
                        'No tienes interconsultas abiertas.',
                        style: muted,
                      ),
                      Success(value: final page) => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final r in page.items)
                            ReferralTile(
                              referral: r,
                              showPatient: true,
                              actions: [
                                if (r.isAccepted)
                                  ShadButton.ghost(
                                    size: ShadButtonSize.sm,
                                    leading: const Icon(LucideIcons.folderOpen, size: 14),
                                    onPressed: () => context.go('/patients/${r.patientId}'),
                                    child: const Text('Ver expediente'),
                                  ),
                                ...receiverActions(
                                  context,
                                  organizationId: org,
                                  referral: r,
                                  userId: userId,
                                  onChanged: () => setState(() => _load(org)),
                                ),
                              ],
                            ),
                        ],
                      ),
                    },
              ),
            ],
          ),
        );
      },
    );
  }
}
