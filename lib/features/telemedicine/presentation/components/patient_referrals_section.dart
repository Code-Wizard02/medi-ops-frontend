import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../scheduling/domain/scheduling_models.dart' show Doctor;
import '../../../scheduling/infrastructure/scheduling_repository.dart';
import '../../../scheduling/presentation/components/scheduling_widgets.dart' show SchedulingCard;
import '../../../scheduling/presentation/pages/agenda_page.dart' show StaffScope;
import '../../domain/telemedicine_models.dart';
import '../../infrastructure/telemedicine_repository.dart';
import 'referral_widgets.dart';

/// Interconsultas del paciente en esta organización, en su ficha (HU-036, HU-037, AP-88).
///
/// Las ve quien puede leer el expediente, con su conclusión. Pide una el médico con
/// acceso vigente; el receptor la acepta, rechaza o cierra desde aquí o desde su bandeja.
/// Pide una interconsulta a otro médico de la organización (HU-044).
Future<bool> requestReferralFor(
  BuildContext context, {
  required String organizationId,
  required String patientId,
  required String patientName,
  required String userId,
}) async {
  final catalog = await serviceLocator<SchedulingRepository>().catalog(organizationId);
  if (!context.mounted) return false;
  final doctors = switch (catalog) {
    Success(value: final c) => [
      for (final Doctor d in c.doctors)
        if (d.userId != userId) d,
    ],
    FailureResult() => const <Doctor>[],
  };
  return requestReferral(
    context,
    organizationId: organizationId,
    patientId: patientId,
    patientName: patientName,
    doctors: doctors,
  );
}

class PatientReferralsSection extends StatefulWidget {
  const PatientReferralsSection({
    super.key,
    required this.organizationId,
    required this.patientId,
    required this.patientName,
    required this.enrollmentActive,
  });

  final String organizationId;
  final String patientId;
  final String patientName;
  final bool enrollmentActive;

  @override
  State<PatientReferralsSection> createState() => _PatientReferralsSectionState();
}

class _PatientReferralsSectionState extends State<PatientReferralsSection> {
  final _repo = serviceLocator<TelemedicineRepository>();
  StaffScope? _scope;
  bool _loading = true;
  bool _canRead = false;
  List<Referral> _items = const [];

  String get _org => widget.organizationId;

  @override
  void initState() {
    super.initState();
    _scope = StaffScope.of(context, _org);
    _load();
  }

  Future<void> _load() async {
    final result = await _repo.forPatient(_org, widget.patientId);
    if (!mounted) return;
    setState(() {
      _loading = false;
      switch (result) {
        case Success(value: final page):
          _canRead = true;
          _items = page.items;
        case FailureResult():
          _canRead = false;
          _items = const [];
      }
    });
  }

  Future<void> _request(StaffScope scope) async {
    final created = await requestReferralFor(
      context,
      organizationId: _org,
      patientId: widget.patientId,
      patientName: widget.patientName,
      userId: scope.userId,
    );
    if (created && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final scope = _scope;
    if (scope == null || _loading) return const SizedBox.shrink();
    if (!_canRead && !scope.isDoctor) return const SizedBox.shrink();
    final muted = AppTypography.bodySmall(context).copyWith(color: AppColors.of(context).textMuted);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppDimensions.space16),
      child: SchedulingCard(
        title: 'Interconsultas',
        icon: LucideIcons.messagesSquare,
        subtitle: 'Segundas opiniones entre médicos de la organización.',
        action: scope.isDoctor && _canRead && widget.enrollmentActive
            ? ShadButton.outline(
                size: ShadButtonSize.sm,
                leading: const Icon(LucideIcons.plus, size: 14),
                onPressed: () => _request(scope),
                child: const Text('Solicitar'),
              )
            : null,
        child: !_canRead
            ? Text(
                'Necesitas un acceso vigente al expediente para ver y pedir interconsultas. '
                'Las que te piden están en tu bandeja de interconsultas.',
                style: muted,
              )
            : _items.isEmpty
            ? Text('Sin interconsultas en esta organización.', style: muted)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final r in _items)
                    ReferralTile(
                      referral: r,
                      actions: receiverActions(
                        context,
                        organizationId: _org,
                        referral: r,
                        userId: scope.userId,
                        onChanged: _load,
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
