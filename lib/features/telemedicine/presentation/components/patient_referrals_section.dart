import 'package:flutter/material.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../scheduling/domain/scheduling_models.dart' show Doctor;
import '../../../scheduling/infrastructure/scheduling_repository.dart';
import '../../domain/telemedicine_models.dart';
import '../../infrastructure/telemedicine_repository.dart';
import 'referral_widgets.dart';

/// Pide una interconsulta a otro médico de la organización (HU-036). Devuelve true si se
/// creó.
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

/// Interconsultas del paciente en esta organización, en la pestaña «Tratamiento»
/// (HU-036, HU-037, AP-88).
///
/// Las ve quien puede leer el expediente, con su desenlace. Pide una el médico con acceso
/// que no sea de sólo lectura; el receptor la acepta, rechaza o cierra desde aquí o desde
/// su bandeja.
class PatientReferralsSection extends StatefulWidget {
  const PatientReferralsSection({
    super.key,
    required this.organizationId,
    required this.patientId,
    required this.patientName,
    required this.userId,
    required this.canRequest,
    this.now,
    this.onCount,
  });

  final String organizationId;
  final String patientId;
  final String patientName;
  final String userId;
  final bool canRequest;
  final DateTime Function()? now;

  /// Cuántas hay, al cargar; para el segmento del teléfono.
  final ValueChanged<int>? onCount;

  @override
  State<PatientReferralsSection> createState() => _PatientReferralsSectionState();
}

class _PatientReferralsSectionState extends State<PatientReferralsSection> {
  final _repo = serviceLocator<TelemedicineRepository>();
  bool _loading = true;
  bool _canRead = false;
  List<Referral> _items = const [];

  String get _org => widget.organizationId;

  @override
  void initState() {
    super.initState();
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
    widget.onCount?.call(_items.length);
  }

  Future<void> _request() async {
    final created = await requestReferralFor(
      context,
      organizationId: _org,
      patientId: widget.patientId,
      patientName: widget.patientName,
      userId: widget.userId,
    );
    if (created && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final now = widget.now?.call() ?? DateTime.now();
    final Widget child;
    if (_loading) {
      child = const UiCard(
        child: Center(
          child: SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      );
    } else if (!_canRead) {
      child = const UiNotice(
        tone: UiTone.neutral,
        icon: Icons.lock_outline_rounded,
        body:
            'Necesitas un acceso vigente al expediente para ver las interconsultas. Las que te '
            'piden están en tu bandeja de interconsultas.',
      );
    } else if (_items.isEmpty) {
      child = UiCard(
        child: UiEmptyState(
          icon: Icons.forum_outlined,
          title: 'Sin interconsultas',
          body: 'Pide una segunda opinión a otro médico de la clínica; su respuesta queda aquí.',
          action: widget.canRequest
              ? UiButton(
                  label: 'Solicitar interconsulta',
                  icon: Icons.add_rounded,
                  variant: UiButtonVariant.secondary,
                  onPressed: _request,
                )
              : null,
        ),
      );
    } else {
      child = UiItemList(
        children: [
          for (final r in _items)
            ReferralItem(
              referral: r,
              now: now,
              userId: widget.userId,
              actions: receiverActions(
                context,
                organizationId: _org,
                referral: r,
                userId: widget.userId,
                onChanged: _load,
              ),
            ),
        ],
      );
    }
    return UiSection(
      title: 'Interconsultas',
      bare: true,
      action: widget.canRequest && _canRead && _items.isNotEmpty
          ? UiButton(
              label: 'Solicitar',
              icon: Icons.add_rounded,
              variant: UiButtonVariant.text,
              size: UiButtonSize.sm,
              onPressed: _request,
            )
          : null,
      child: child,
    );
  }
}
