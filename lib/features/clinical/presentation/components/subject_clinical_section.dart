import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../patients/domain/patient_models.dart' show formatDate;
import '../../../patients/presentation/components/patient_dialogs.dart' show askReason, toast;
import '../../domain/clinical_models.dart';
import '../../infrastructure/clinical_repository.dart';
import 'clinical_dialogs.dart';

/// Lo clínico desde el lado del paciente o de su tutor (HU-019, HU-020).
///
/// [patientId] null es el propio expediente (el servidor lo saca del vínculo); con un
/// patientId es el de un representado, y el servidor exige el permiso del tutor.
class SubjectClinicalSection extends StatefulWidget {
  const SubjectClinicalSection({
    super.key,
    this.patientId,
    this.showHistory = true,
    this.showAccess = true,
  });

  final String? patientId;
  final bool showHistory;
  final bool showAccess;

  @override
  State<SubjectClinicalSection> createState() => _SubjectClinicalSectionState();
}

class _SubjectClinicalSectionState extends State<SubjectClinicalSection> {
  final _repo = serviceLocator<ClinicalRepository>();
  Future<AppResult<List<DoctorAccess>>>? _accesses;
  Future<AppResult<List<HistoryOrganization>>>? _history;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    if (widget.showAccess) _accesses = _repo.subjectAccesses(patientId: widget.patientId);
    if (widget.showHistory) _history = _repo.history(patientId: widget.patientId);
  }

  Future<void> _after(AppResult<Object?> result, String ok) async {
    if (!mounted) return;
    switch (result) {
      case Success():
        toast(context, ok);
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
    setState(_reload);
  }

  Future<void> _decide(DoctorAccess a) async {
    final decision = await DecideAccessDialog.show(context, a, reasonAlways: false);
    if (decision == null || !mounted) return;
    await _after(
      await _repo.decideAsSubject(a.organizationId, a.doctorUserId,
          grant: decision.grant,
          reason: decision.reason,
          days: decision.days,
          patientId: widget.patientId),
      decision.grant ? 'Acceso aprobado.' : 'Solicitud rechazada.',
    );
  }

  Future<void> _revoke(DoctorAccess a) async {
    final reason = await askReason(
      context,
      title: 'Revocar acceso de ${a.doctorLabel}',
      description: 'Dejará de ver el expediente desde su siguiente consulta.',
      confirm: 'Revocar',
      destructive: true,
    );
    if (reason == null || !mounted) return;
    await _after(
      await _repo.revokeAsSubject(a.organizationId, a.doctorUserId, reason,
          patientId: widget.patientId),
      'Acceso revocado.',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showAccess) ...[
          _Card(
            title: widget.patientId == null
                ? 'Médicos con acceso a tu expediente'
                : 'Médicos con acceso a su expediente',
            icon: LucideIcons.shieldCheck,
            child: FutureBuilder<AppResult<List<DoctorAccess>>>(
              future: _accesses,
              builder: (context, snapshot) => _accessList(context, snapshot.data),
            ),
          ),
          AppDimensions.gap16,
        ],
        if (widget.showHistory)
          _Card(
            title: 'Historial clínico',
            icon: LucideIcons.fileText,
            child: FutureBuilder<AppResult<List<HistoryOrganization>>>(
              future: _history,
              builder: (context, snapshot) => _historyList(context, snapshot.data),
            ),
          ),
      ],
    );
  }

  Widget _accessList(BuildContext context, AppResult<List<DoctorAccess>>? result) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    if (result == null) return const Center(child: CircularProgressIndicator());
    return switch (result) {
      FailureResult(failure: final f) => Text(f.message, style: muted),
      Success(value: final list) when list.isEmpty =>
        Text('Ningún médico ha solicitado acceso.', style: muted),
      Success(value: final list) => Column(
          children: [
            for (final a in list)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: AppDimensions.space8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Flexible(
                                child:
                                    Text(a.doctorLabel, style: AppTypography.labelLarge(context))),
                            AppDimensions.hGap8,
                            AccessStatusBadge(a.status),
                          ]),
                          Text(
                            '${a.organizationName} · ${accessScopeLabels[a.scope] ?? a.scope}'
                            '${a.isActive && a.expiresAt != null ? ' · hasta ${formatDate(a.expiresAt!)}' : ''}'
                            '${a.isPending ? ' · ${a.requestedDays} días' : ''}',
                            style: muted,
                          ),
                          if (a.isPending) Text('Motivo: ${a.reason}', style: muted),
                        ],
                      ),
                    ),
                    if (a.isPending)
                      ShadButton.outline(
                        size: ShadButtonSize.sm,
                        onPressed: () => _decide(a),
                        child: const Text('Resolver'),
                      )
                    else if (a.isActive)
                      ShadButton.ghost(
                        size: ShadButtonSize.sm,
                        onPressed: () => _revoke(a),
                        child: const Text('Revocar'),
                      ),
                  ],
                ),
              ),
          ],
        ),
    };
  }

  Widget _historyList(BuildContext context, AppResult<List<HistoryOrganization>>? result) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    if (result == null) return const Center(child: CircularProgressIndicator());
    return switch (result) {
      FailureResult(failure: final f) => Text(f.message, style: muted),
      Success(value: final orgs) when orgs.every((o) => o.notes.isEmpty) =>
        Text('Todavía no hay notas visibles en tu historial.', style: muted),
      Success(value: final orgs) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final o in orgs.where((o) => o.notes.isNotEmpty)) ...[
              Text(o.organizationName.isNotEmpty ? o.organizationName : o.organizationId,
                  style: AppTypography.labelLarge(context)),
              AppDimensions.gap8,
              for (final n in o.notes)
                Container(
                  margin: const EdgeInsets.only(bottom: AppDimensions.space8),
                  padding: const EdgeInsets.all(AppDimensions.space12),
                  decoration: BoxDecoration(
                    border: Border.all(color: colors.border),
                    borderRadius: AppDimensions.borderRadiusMd,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(n.title, style: AppTypography.labelLarge(context)),
                      Text(
                        '${formatDateTime(n.noteDate)} · ${n.authorName}'
                        '${n.version > 1 ? ' · versión ${n.version}' : ''}',
                        style: muted,
                      ),
                      AppDimensions.gap8,
                      SelectableText(n.content),
                      for (final a in n.attachments)
                        Row(
                          children: [
                            Icon(LucideIcons.paperclip, size: 14, color: colors.textMuted),
                            AppDimensions.hGap8,
                            Expanded(child: Text('${a.fileName} · ${a.sizeLabel}')),
                            ShadButton.ghost(
                              size: ShadButtonSize.sm,
                              onPressed: () => openSignedUrl(
                                context,
                                _repo.historyDownloadUrl(o.organizationId, n.noteId, a.attachmentId,
                                    patientId: widget.patientId),
                              ),
                              child: const Text('Descargar'),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              AppDimensions.gap8,
            ],
          ],
        ),
    };
  }
}

class _Card extends StatelessWidget {
  const _Card({required this.title, required this.icon, required this.child});

  final String title;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(AppDimensions.space16),
      decoration: BoxDecoration(
        border: Border.all(color: colors.border),
        borderRadius: AppDimensions.borderRadiusLg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Icon(icon, size: 18, color: colors.primary),
            AppDimensions.hGap8,
            Expanded(child: Text(title, style: AppTypography.labelLarge(context))),
          ]),
          AppDimensions.gap12,
          child,
        ],
      ),
    );
  }
}
