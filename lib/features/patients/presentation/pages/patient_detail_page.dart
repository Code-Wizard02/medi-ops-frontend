import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../../clinical/presentation/components/clinical_record_section.dart';
import '../../../clinical/presentation/components/vitals_widgets.dart';
import '../../../organizations/presentation/cubits/organizations_cubit.dart';
import '../../../organizations/presentation/cubits/organizations_state.dart';
import '../../../scheduling/presentation/components/patient_appointments_section.dart';
import '../../domain/patient_models.dart';
import '../components/patient_dialogs.dart';
import '../cubits/patient_record_cubit.dart';
import '../../../prescriptions/presentation/components/patient_prescriptions_section.dart';
import '../../../telemedicine/presentation/components/patient_referrals_section.dart';

/// Ficha administrativa del paciente (HU-009a) y sus acciones:
/// editar (HU-011), asociación (HU-011b), cuenta (HU-008b), representantes
/// (HU-012, HU-012a) y duplicados (HU-008c). Lo clínico vive aparte, en
/// [ClinicalRecordSection], que sólo aparece a quien tiene acceso o autoridad (Épica 3),
/// y en [VitalsSection], sólo para enfermería y médicos (Épica 4).
class PatientDetailPage extends StatelessWidget {
  const PatientDetailPage({super.key, required this.patientId});

  final String patientId;

  @override
  Widget build(BuildContext context) {
    // Al abrir la ficha desde un enlace la organización activa puede no estar resuelta.
    return BlocBuilder<OrganizationsCubit, OrganizationsState>(
      builder: (context, _) {
        final org = activeOrganizationId(context);
        if (org == null) return const Center(child: CircularProgressIndicator());
        return BlocProvider(
          key: ValueKey('$org/$patientId'),
          create: (_) => serviceLocator<PatientRecordCubit>()..load(org, patientId),
          child: const _DetailView(),
        );
      },
    );
  }
}

class _DetailView extends StatelessWidget {
  const _DetailView();

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return BlocBuilder<PatientRecordCubit, PatientRecordState>(
      builder: (context, state) {
        final record = state.record;
        final failure = state.failure;
        if (state.loading) return const Center(child: CircularProgressIndicator());
        if (record == null) {
          final canonical = failure?.extra['canonicalPatientId'] as String?;
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(failure?.message ?? 'No se encontró el paciente.',
                    style: AppTypography.bodyMedium(context)),
                AppDimensions.gap16,
                if (canonical != null)
                  ShadButton(
                    onPressed: () => context.go('/patients/$canonical'),
                    child: const Text('Abrir la ficha consolidada'),
                  )
                else
                  ShadButton.outline(
                    onPressed: () => context.go('/patients'),
                    child: const Text('Volver a pacientes'),
                  ),
              ],
            ),
          );
        }
        final p = record.patient;
        return SingleChildScrollView(
          padding: AppDimensions.paddingPage,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconButton(
                    icon: const Icon(LucideIcons.arrowLeft),
                    onPressed: () => context.go('/patients'),
                  ),
                  Expanded(child: Text(p.fullName, style: AppTypography.heading2(context))),
                  StatusBadge(
                    label: record.enrollment.isActive ? 'Asociación activa' : 'Asociación inactiva',
                    type: record.enrollment.isActive ? StatusType.success : StatusType.warning,
                  ),
                ],
              ),
              if (!record.enrollment.isActive) ...[
                AppDimensions.gap12,
                Container(
                  padding: const EdgeInsets.all(AppDimensions.space12),
                  decoration: BoxDecoration(
                    color: colors.warning.withValues(alpha: 0.12),
                    borderRadius: AppDimensions.borderRadiusMd,
                  ),
                  child: Text(
                    'La asociación con esta organización está inactiva'
                    '${record.enrollment.reason != null ? ' (${record.enrollment.reason})' : ''}. '
                    'No admite cambios hasta reactivarla.',
                  ),
                ),
              ],
              AppDimensions.gap24,
              _AdminCard(record: record),
              AppDimensions.gap16,
              ClinicalRecordSection(
                key: ValueKey('clinical/${p.patientId}'),
                organizationId: context.read<PatientRecordCubit>().organizationId,
                patientId: p.patientId,
                patientName: p.fullName,
                enrollmentActive: record.enrollment.isActive,
              ),
              AppDimensions.gap16,
              PatientAppointmentsSection(
                key: ValueKey('appointments/${p.patientId}'),
                organizationId: context.read<PatientRecordCubit>().organizationId,
                patientId: p.patientId,
                patientName: p.fullName,
                enrollmentActive: record.enrollment.isActive,
              ),
              PatientPrescriptionsSection(
                key: ValueKey('prescriptions/${p.patientId}'),
                organizationId: context.read<PatientRecordCubit>().organizationId,
                patientId: p.patientId,
                patientName: p.fullName,
                enrollmentActive: record.enrollment.isActive,
              ),
              PatientReferralsSection(
                key: ValueKey('referrals/${p.patientId}'),
                organizationId: context.read<PatientRecordCubit>().organizationId,
                patientId: p.patientId,
                patientName: p.fullName,
                enrollmentActive: record.enrollment.isActive,
              ),
              VitalsSection(
                key: ValueKey('vitals/${p.patientId}'),
                organizationId: context.read<PatientRecordCubit>().organizationId,
                patientId: p.patientId,
                enrollmentActive: record.enrollment.isActive,
              ),
              _EnrollmentCard(record: record),
              AppDimensions.gap16,
              _AccountCard(record: record),
              AppDimensions.gap16,
              _GuardiansCard(record: record),
              if (record.can(PatientCaps.manage)) ...[
                AppDimensions.gap16,
                _DuplicatesCard(record: record),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.action, this.icon});

  final String title;
  final Widget child;
  final Widget? action;
  final IconData? icon;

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
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: colors.primary),
                AppDimensions.hGap8,
              ],
              Expanded(child: Text(title, style: AppTypography.labelLarge(context))),
              ?action,
            ],
          ),
          AppDimensions.gap12,
          child,
        ],
      ),
    );
  }
}

Widget _field(BuildContext context, String label, String? value, {Widget? trailing}) {
  final colors = AppColors.of(context);
  return Padding(
    padding: const EdgeInsets.only(bottom: AppDimensions.space8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 170,
          child: Text(label,
              style: AppTypography.bodySmall(context).copyWith(color: colors.textMuted)),
        ),
        Expanded(child: Text(value == null || value.isEmpty ? '—' : value)),
        ?trailing,
      ],
    ),
  );
}

Future<void> _act(
  BuildContext context,
  Future<AppResult<Object?>> Function(dynamic repo) action, {
  required String ok,
}) async {
  final cubit = context.read<PatientRecordCubit>();
  final error = await cubit.run((repo) => action(repo));
  if (!context.mounted) return;
  toast(context, error ?? ok, error: error != null);
}

// ── HU-009a, HU-011 ──
class _AdminCard extends StatelessWidget {
  const _AdminCard({required this.record});

  final PatientRecord record;

  @override
  Widget build(BuildContext context) {
    final p = record.patient;
    final cubit = context.read<PatientRecordCubit>();
    final canEdit = record.can(PatientCaps.write) && record.enrollment.isActive;
    return _Section(
      title: 'Ficha administrativa',
      icon: LucideIcons.idCard,
      action: canEdit
          ? ShadButton.outline(
              size: ShadButtonSize.sm,
              leading: const Icon(LucideIcons.pencil, size: 14),
              onPressed: () async {
                final result = await EditPatientDialog.show(
                  context,
                  p,
                  canEditLegal: record.can(PatientCaps.manage),
                );
                if (result == null || !context.mounted) return;
                final (changes, reason) = result;
                if (changes.isEmpty) return;
                await _act(
                  context,
                  (repo) => cubit.repository.update(
                    cubit.organizationId,
                    p.patientId,
                    p.version,
                    changes,
                    reason: reason,
                  ),
                  ok: 'Ficha actualizada.',
                );
              },
              child: const Text('Editar'),
            )
          : null,
      child: Column(
        children: [
          _field(context, 'Nacimiento', '${formatDate(p.birthDate)} (${ageOf(p.birthDate)} años)'),
          _field(context, 'Sexo', sexLabels[p.sex]),
          _field(
            context,
            'Documento',
            p.document == null ? null : '${p.document!.type} ${p.document!.number}',
          ),
          if (p.contactsVisible) ...[
            _field(context, 'Teléfono', p.phone,
                trailing: p.phone == null ? null : _Verified(p.phoneVerified)),
            _field(context, 'Correo', p.email,
                trailing: p.email == null ? null : _Verified(p.emailVerified)),
            _field(context, 'Dirección', p.address),
          ] else
            _field(context, 'Contacto', 'Visible para recepción y administración'),
          _field(context, 'Versión de la ficha', '${p.version}'),
        ],
      ),
    );
  }
}

class _Verified extends StatelessWidget {
  const _Verified(this.verified);

  final bool verified;

  @override
  Widget build(BuildContext context) => StatusBadge(
        label: verified ? 'Verificado' : 'Sin verificar',
        type: verified ? StatusType.success : StatusType.neutral,
        showDot: false,
      );
}

// ── HU-011b ──
class _EnrollmentCard extends StatelessWidget {
  const _EnrollmentCard({required this.record});

  final PatientRecord record;

  @override
  Widget build(BuildContext context) {
    final e = record.enrollment;
    final cubit = context.read<PatientRecordCubit>();
    final target = e.isActive ? 'INACTIVE' : 'ACTIVE';
    return _Section(
      title: 'Asociación con la organización',
      icon: LucideIcons.building2,
      action: record.can(PatientCaps.manage)
          ? ShadButton.outline(
              size: ShadButtonSize.sm,
              onPressed: () async {
                final reason = await askReason(
                  context,
                  title: e.isActive ? 'Desactivar asociación' : 'Reactivar asociación',
                  description: e.isActive
                      ? 'Sólo afecta a esta organización. No borra historial; impide nuevas operaciones.'
                      : 'Reutiliza la misma asociación.',
                  confirm: e.isActive ? 'Desactivar' : 'Reactivar',
                  destructive: e.isActive,
                );
                if (reason == null || !context.mounted) return;
                await _act(
                  context,
                  (repo) => cubit.repository.setEnrollmentStatus(
                      cubit.organizationId, cubit.patientId, target, reason),
                  ok: e.isActive ? 'Asociación desactivada.' : 'Asociación reactivada.',
                );
              },
              child: Text(e.isActive ? 'Desactivar' : 'Reactivar'),
            )
          : null,
      child: Column(
        children: [
          _field(context, 'Estado', e.isActive ? 'Activa' : 'Inactiva'),
          if (e.reason != null) _field(context, 'Motivo', e.reason),
          if (e.createdAt != null) _field(context, 'Desde', formatDate(e.createdAt!.toLocal())),
        ],
      ),
    );
  }
}

// ── HU-008b ──
class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.record});

  final PatientRecord record;

  Future<void> _link(BuildContext context) async {
    final cubit = context.read<PatientRecordCubit>();
    final controller = TextEditingController();
    final email = await showShadDialog<String>(
      context: context,
      builder: (dialogContext) => ShadDialog(
        title: const Text('Vincular cuenta del paciente'),
        description: const Text(
            'Hazlo sólo después de verificar su identificación en persona. Conocer el correo '
            'no basta para reclamar un expediente.'),
        actions: [
          ShadButton.outline(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancelar'),
          ),
          ShadButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text.trim()),
            child: const Text('Vincular'),
          ),
        ],
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppDimensions.space8),
          child: ShadInput(
            controller: controller,
            placeholder: const Text('Correo de la cuenta MediOps del paciente'),
          ),
        ),
      ),
    );
    if (email == null || email.isEmpty || !context.mounted) return;
    await _act(
      context,
      (repo) => cubit.repository.linkAccount(cubit.organizationId, cubit.patientId, email),
      ok: 'Cuenta vinculada: el paciente ya ve su expediente.',
    );
  }

  Future<void> _unlink(BuildContext context) async {
    final cubit = context.read<PatientRecordCubit>();
    final reason = await askReason(
      context,
      title: 'Desvincular cuenta',
      description: 'Desvinculación excepcional. Queda auditada con su motivo.',
      confirm: 'Desvincular',
      destructive: true,
    );
    if (reason == null || !context.mounted) return;
    await _act(
      context,
      (repo) => cubit.repository.unlinkAccount(cubit.organizationId, cubit.patientId, reason),
      ok: 'Cuenta desvinculada.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final linked = record.patient.hasLinkedAccount;
    final canLink = record.can(PatientCaps.write) && record.enrollment.isActive && !linked;
    final canUnlink = record.can(PatientCaps.manage) && linked;
    return _Section(
      title: 'Cuenta del paciente',
      icon: LucideIcons.userCheck,
      action: canLink
          ? ShadButton.outline(
              size: ShadButtonSize.sm, onPressed: () => _link(context), child: const Text('Vincular'))
          : canUnlink
              ? ShadButton.ghost(
                  size: ShadButtonSize.sm,
                  onPressed: () => _unlink(context),
                  child: const Text('Desvincular'))
              : null,
      child: Text(linked
          ? 'Vinculada: el paciente consulta su expediente y actualiza su contacto.'
          : 'Sin cuenta vinculada.'),
    );
  }
}

// ── HU-012, HU-012a ──
class _GuardiansCard extends StatelessWidget {
  const _GuardiansCard({required this.record});

  final PatientRecord record;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final cubit = context.read<PatientRecordCubit>();
    final canWrite = record.can(PatientCaps.write) && record.enrollment.isActive;
    return _Section(
      title: 'Representantes',
      icon: LucideIcons.users,
      action: canWrite
          ? ShadButton.outline(
              size: ShadButtonSize.sm,
              leading: const Icon(LucideIcons.plus, size: 14),
              onPressed: () async {
                final body = await GuardianFormDialog.show(context);
                if (body == null || !context.mounted) return;
                await _act(
                  context,
                  (repo) =>
                      cubit.repository.addGuardian(cubit.organizationId, cubit.patientId, body),
                  ok: 'Representante agregado.',
                );
              },
              child: const Text('Agregar'),
            )
          : null,
      child: record.guardians.isEmpty
          ? Text('Sin representantes.',
              style: AppTypography.bodySmall(context).copyWith(color: colors.textMuted))
          : Column(
              children: [
                for (final g in record.guardians)
                  _GuardianTile(guardian: g, canWrite: canWrite),
              ],
            ),
    );
  }
}

const _guardianStatus = {
  'PENDING': ('Pendiente', StatusType.warning),
  'ACTIVE': ('Activa', StatusType.success),
  'REVOKED': ('Revocada', StatusType.neutral),
  'EXPIRED': ('Vencida', StatusType.error),
};

class _GuardianTile extends StatelessWidget {
  const _GuardianTile({required this.guardian, required this.canWrite});

  final Guardian guardian;
  final bool canWrite;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final cubit = context.read<PatientRecordCubit>();
    final g = guardian;
    final (label, type) = _guardianStatus[g.status] ?? (g.status, StatusType.neutral);
    final granted = g.permissions.entries.where((e) => e.value).map((e) => e.key).toList();
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppDimensions.space8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Flexible(child: Text(g.guardianName, style: AppTypography.labelLarge(context))),
                  AppDimensions.hGap8,
                  StatusBadge(label: label, type: type, showDot: false),
                ]),
                Text(
                  '${relationTypeLabels[g.relationType] ?? g.relationType} · ${g.guardianEmail}'
                  '${g.validUntil != null ? ' · vigente hasta ${formatDate(g.validUntil!)}' : ''}',
                  style: AppTypography.bodySmall(context).copyWith(color: colors.textMuted),
                ),
                AppDimensions.gap4,
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: granted.isEmpty
                      ? [
                          Text('Sin permisos habilitados',
                              style: AppTypography.bodySmall(context)
                                  .copyWith(color: colors.textMuted))
                        ]
                      : [
                          if (g.status != 'ACTIVE')
                            Text('Al activarse:',
                                style: AppTypography.bodySmall(context)
                                    .copyWith(color: colors.textMuted)),
                          for (final k in granted)
                            ShadBadge.secondary(child: Text(guardianPermissionLabels[k] ?? k)),
                        ],
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Historial',
            icon: const Icon(LucideIcons.history, size: 18),
            onPressed: () async {
              final result = await cubit.repository
                  .guardianHistory(cubit.organizationId, cubit.patientId, g.guardianUserId);
              if (!context.mounted) return;
              switch (result) {
                case Success(value: final events):
                  await showGuardianHistory(context, events);
                case FailureResult(failure: final f):
                  toast(context, f.message, error: true);
              }
            },
          ),
          if (canWrite)
            IconButton(
              tooltip: 'Ajustar',
              icon: const Icon(LucideIcons.slidersHorizontal, size: 18),
              onPressed: () async {
                final body = await GuardianFormDialog.show(context, current: g);
                if (body == null || !context.mounted) return;
                await _act(
                  context,
                  (repo) => cubit.repository.updateGuardian(
                      cubit.organizationId, cubit.patientId, g.guardianUserId, body),
                  ok: 'Representación actualizada.',
                );
              },
            ),
        ],
      ),
    );
  }
}

// ── HU-008c ──
class _DuplicatesCard extends StatefulWidget {
  const _DuplicatesCard({required this.record});

  final PatientRecord record;

  @override
  State<_DuplicatesCard> createState() => _DuplicatesCardState();
}

class _DuplicatesCardState extends State<_DuplicatesCard> {
  List<DuplicateCandidate>? _candidates;
  bool _loading = false;

  static const _reasons = {
    'MISMO_NOMBRE': 'mismo nombre',
    'MISMA_FECHA_NACIMIENTO': 'misma fecha de nacimiento',
    'MISMO_TELEFONO': 'mismo teléfono',
    'MISMO_CORREO': 'mismo correo',
  };

  Future<void> _find() async {
    final cubit = context.read<PatientRecordCubit>();
    setState(() => _loading = true);
    final result = await cubit.repository.duplicates(cubit.organizationId, cubit.patientId);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _candidates = switch (result) {
        Success(value: final list) => list,
        FailureResult() => const [],
      };
    });
    if (result case FailureResult(failure: final f)) toast(context, f.message, error: true);
  }

  Future<void> _merge(DuplicateCandidate c) async {
    final cubit = context.read<PatientRecordCubit>();
    final reason = await askReason(
      context,
      title: 'Consolidar en esta ficha',
      description: '«${c.fullName}» quedará consolidada en «${widget.record.patient.fullName}». '
          'Se reasocian organizaciones, representantes y cuenta. No se borra nada y no hay '
          'deshacer desde la interfaz.',
      confirm: 'Consolidar',
      destructive: true,
    );
    if (reason == null || !mounted) return;
    await _act(
      context,
      (repo) => cubit.repository.merge(cubit.organizationId, cubit.patientId, c.patientId, reason),
      ok: 'Pacientes consolidados.',
    );
    if (mounted) setState(() => _candidates = null);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return _Section(
      title: 'Posibles duplicados',
      icon: LucideIcons.copy,
      action: ShadButton.outline(
        size: ShadButtonSize.sm,
        onPressed: _loading ? null : _find,
        child: Text(_loading ? 'Buscando…' : 'Buscar'),
      ),
      child: _candidates == null
          ? Text('Busca fichas parecidas. La consolidación nunca es automática.',
              style: AppTypography.bodySmall(context).copyWith(color: colors.textMuted))
          : _candidates!.isEmpty
              ? const Text('No hay candidatos.')
              : Column(
                  children: [
                    for (final c in _candidates!)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(c.fullName),
                        subtitle: Text('${formatDate(c.birthDate)} · '
                            '${c.reasons.map((r) => _reasons[r] ?? r).join(', ')}'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            ShadButton.ghost(
                              size: ShadButtonSize.sm,
                              onPressed: () => context.go('/patients/${c.patientId}'),
                              child: const Text('Ver'),
                            ),
                            ShadButton.outline(
                              size: ShadButtonSize.sm,
                              onPressed: () => _merge(c),
                              child: const Text('Consolidar aquí'),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
    );
  }
}
