import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/network/idempotency_key.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/app_card.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../organizations/presentation/cubits/organizations_cubit.dart';
import '../../../organizations/presentation/cubits/organizations_state.dart';
import '../../domain/directory_models.dart';
import '../../domain/patient_models.dart';
import '../../infrastructure/directory_repository.dart';
import '../components/patient_dialogs.dart'
    show activeOrganizationId, documentTypes, toast;

/// Bandeja de solicitudes de alta de pacientes de la organización activa
/// (HU-008d, AP-143, AP-145, AP-146). Gated estrictamente por `patients.write`.
class PatientJoinRequestsPage extends StatefulWidget {
  const PatientJoinRequestsPage({super.key});

  @override
  State<PatientJoinRequestsPage> createState() =>
      _PatientJoinRequestsPageState();
}

class _PatientJoinRequestsPageState extends State<PatientJoinRequestsPage> {
  final _repo = serviceLocator<DirectoryRepository>();

  String? _org;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  List<PatientJoinRequest> _requests = const [];
  String? _nextToken;

  @override
  void initState() {
    super.initState();
    _org = activeOrganizationId(context);
    if (_org != null && _canWritePatients()) {
      _load();
    } else {
      _loading = false;
    }
  }

  /// Verifica estrictamente la capacidad `patients.write` en la organización activa (D-03/D-07).
  bool _canWritePatients() {
    final auth = context.read<AuthCubit>().state;
    if (auth is! Authenticated || _org == null) return false;
    final m = auth.profile.memberships
        .where((m) => m.organizationId == _org && m.status == 'ACTIVE')
        .firstOrNull;
    return m?.effectiveCapabilities.contains(PatientCaps.write) ?? false;
  }

  Future<void> _load({bool append = false}) async {
    final org = _org;
    if (org == null) return;
    setState(() {
      if (append) {
        _loadingMore = true;
      } else {
        _loading = true;
        _error = null;
      }
    });
    final res = await _repo.listOrganizationJoinRequests(
      org,
      nextToken: append ? _nextToken : null,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      _loadingMore = false;
      switch (res) {
        case Success(value: final page):
          _requests = append ? [..._requests, ...page.items] : page.items;
          _nextToken = page.nextToken;
          _error = null;
        case FailureResult(failure: final f):
          _error = f.message;
      }
    });
  }

  Future<void> _approve(PatientJoinRequest req) async {
    final org = _org;
    if (org == null) return;

    final existingIdCtrl = TextEditingController();
    final docNumCtrl = TextEditingController(text: req.documentNumber ?? '');
    String? docType = req.documentType;
    var submitting = false;
    String? dialogError;
    List<DuplicateCandidate> candidates = const [];

    final approved = await showShadDialog<ApproveJoinRequestResult>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final colors = AppColors.of(dialogContext);

          Future<void> runApprove({String? selectedPatientId}) async {
            final targetExistingId =
                selectedPatientId ?? existingIdCtrl.text.trim();
            if (docNumCtrl.text.trim().isNotEmpty &&
                (docType == null || docType!.isEmpty)) {
              setDialogState(
                () => dialogError = 'Selecciona el tipo de documento.',
              );
              return;
            }
            setDialogState(() {
              submitting = true;
              dialogError = null;
            });

            final res = await _repo.approveJoinRequest(
              org,
              req.userId,
              input: ApproveJoinRequestInput(
                existingPatientId:
                    targetExistingId.isEmpty ? null : targetExistingId,
                documentType: docType,
                documentNumber: docNumCtrl.text,
              ),
              idempotencyKey: IdempotencyKey.generate(),
            );
            if (!dialogContext.mounted) return;
            switch (res) {
              case Success(value: final result):
                Navigator.of(dialogContext).pop(result);
              case FailureResult(failure: final f):
                final extra =
                    f is PatientsFailure ? f.extra : const <String, dynamic>{};
                final rawCandidates = (extra['duplicateCandidates'] ??
                        extra['candidates']) as List<dynamic>? ??
                    const [];
                final parsed = rawCandidates
                    .whereType<Map<String, dynamic>>()
                    .map(DuplicateCandidate.fromJson)
                    .toList();
                setDialogState(() {
                  submitting = false;
                  dialogError = f.message;
                  if (parsed.isNotEmpty) candidates = parsed;
                });
            }
          }

          return ShadDialog(
            title: Text('Aprobar solicitud de ${req.fullName}'),
            description: const Text(
              'Al aprobar se creará un expediente nuevo o se asociará a uno '
              'existente. La vinculación de la cuenta del usuario al expediente '
              '(HU-008b) sigue siendo un paso separado tras verificar identidad.',
            ),
            actions: [
              ShadButton.outline(
                onPressed: submitting
                    ? null
                    : () => Navigator.of(dialogContext).pop(),
                child: const Text('Cancelar'),
              ),
              ShadButton(
                onPressed: submitting ? null : () => runApprove(),
                child: Text(submitting ? 'Aprobando...' : 'Aprobar'),
              ),
            ],
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppDimensions.gap8,
                  Text(
                    'Nacimiento: ${req.formattedBirthDate}',
                    style: AppTypography.bodySmall(dialogContext)
                        .copyWith(color: colors.textMuted),
                  ),
                  AppDimensions.gap12,
                  ShadInput(
                    controller: existingIdCtrl,
                    placeholder: const Text(
                      'ID de expediente existente (opcional, dejar vacío para crear)',
                    ),
                  ),
                  AppDimensions.gap12,
                  Row(
                    children: [
                      SizedBox(
                        width: 140,
                        child: ShadSelect<String>(
                          initialValue: docType ?? '',
                          options: [
                            const ShadOption(value: '', child: Text('Documento')),
                            for (final e in documentTypes.entries)
                              ShadOption(value: e.key, child: Text(e.value)),
                          ],
                          selectedOptionBuilder: (context, v) => Text(
                            v.isEmpty ? 'Documento' : documentTypes[v] ?? v,
                          ),
                          onChanged: (v) => setDialogState(
                            () => docType = (v == null || v.isEmpty) ? null : v,
                          ),
                        ),
                      ),
                      AppDimensions.hGap8,
                      Expanded(
                        child: ShadInput(
                          controller: docNumCtrl,
                          placeholder: const Text('Número de documento (opcional)'),
                        ),
                      ),
                    ],
                  ),
                  if (dialogError != null) ...[
                    AppDimensions.gap12,
                    Text(
                      dialogError!,
                      style: AppTypography.bodySmall(dialogContext)
                          .copyWith(color: colors.error),
                    ),
                  ],
                  if (candidates.isNotEmpty) ...[
                    AppDimensions.gap12,
                    Text(
                      'Posibles expedientes duplicados',
                      style: AppTypography.labelLarge(dialogContext),
                    ),
                    AppDimensions.gap8,
                    for (final c in candidates)
                      Padding(
                        padding: const EdgeInsets.only(
                          bottom: AppDimensions.space8,
                        ),
                        child: AppCard(
                          padding: const EdgeInsets.all(AppDimensions.space12),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      c.fullName,
                                      style: AppTypography.labelMedium(
                                        dialogContext,
                                      ),
                                    ),
                                    Text(
                                      '${formatDate(c.birthDate)} · ${c.reasons.join(', ')}',
                                      style: AppTypography.bodySmall(
                                        dialogContext,
                                      ).copyWith(color: colors.textMuted),
                                    ),
                                  ],
                                ),
                              ),
                              ShadButton.outline(
                                size: ShadButtonSize.sm,
                                onPressed: submitting
                                    ? null
                                    : () => runApprove(
                                          selectedPatientId: c.patientId,
                                        ),
                                child: const Text('Usar éste'),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );

    existingIdCtrl.dispose();
    docNumCtrl.dispose();

    if (approved == null || !mounted) return;
    await _showApprovalOutcome(approved);
    await _load();
  }

  Future<void> _showApprovalOutcome(ApproveJoinRequestResult result) async {
    await showShadDialog<void>(
      context: context,
      builder: (dialogContext) => ShadDialog(
        title: const Text('Solicitud aprobada'),
        description: Text(
          'Se asoció el expediente ${result.patientId}. Recuerda que la '
          'vinculación de la cuenta de usuario (HU-008b) se realiza aparte '
          'desde la ficha del paciente tras verificar su identificación.',
        ),
        actions: [
          ShadButton.outline(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cerrar'),
          ),
          if (result.patientId.isNotEmpty)
            ShadButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                context.go('/patients/${result.patientId}');
              },
              child: const Text('Abrir expediente'),
            ),
        ],
        child: result.duplicateCandidates.isEmpty
            ? const SizedBox.shrink()
            : Padding(
                padding: const EdgeInsets.only(top: AppDimensions.space12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Se detectaron posibles expedientes similares para revisar:',
                      style: AppTypography.labelMedium(dialogContext),
                    ),
                    AppDimensions.gap8,
                    for (final c in result.duplicateCandidates)
                      Padding(
                        padding: const EdgeInsets.only(
                          bottom: AppDimensions.space4,
                        ),
                        child: Text(
                          '• ${c.fullName} (${formatDate(c.birthDate)}) — ${c.reasons.join(', ')}',
                          style: AppTypography.bodySmall(dialogContext),
                        ),
                      ),
                  ],
                ),
              ),
      ),
    );
  }

  Future<void> _reject(PatientJoinRequest req) async {
    final org = _org;
    if (org == null) return;

    final reasonCtrl = TextEditingController();
    final reason = await showShadDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final len = reasonCtrl.text.trim().length;
          final valid = len >= 5 && len <= 500;
          return ShadDialog(
            title: Text('Rechazar solicitud de ${req.fullName}'),
            description: const Text(
              'Indica el motivo del rechazo (entre 5 y 500 caracteres). '
              'El solicitante podrá consultar este motivo.',
            ),
            actions: [
              ShadButton.outline(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Cancelar'),
              ),
              ShadButton.destructive(
                onPressed: valid
                    ? () =>
                        Navigator.of(dialogContext).pop(reasonCtrl.text.trim())
                    : null,
                child: const Text('Rechazar'),
              ),
            ],
            child: Padding(
              padding: const EdgeInsets.symmetric(
                vertical: AppDimensions.space8,
              ),
              child: ShadInput(
                controller: reasonCtrl,
                placeholder: const Text('Motivo obligatorio (mín. 5 caracteres)'),
                maxLines: 3,
                maxLength: 500,
                onChanged: (_) => setDialogState(() {}),
              ),
            ),
          );
        },
      ),
    );
    reasonCtrl.dispose();
    if (reason == null || !mounted) return;

    final res = await _repo.rejectJoinRequest(org, req.userId, reason: reason);
    if (!mounted) return;
    switch (res) {
      case Success():
        toast(context, 'Solicitud rechazada.');
        await _load();
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return BlocListener<OrganizationsCubit, OrganizationsState>(
      listenWhen: (a, b) => b is ActiveOrganizationLoaded,
      listener: (context, state) {
        final next = activeOrganizationId(context);
        if (next != null && next != _org) {
          setState(() => _org = next);
          if (_canWritePatients()) _load();
        }
      },
      child: Padding(
        padding: AppDimensions.paddingPage,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconButton(
                  icon: Icon(LucideIcons.arrowLeft, color: colors.textHeading),
                  onPressed: () => context.canPop()
                      ? context.pop()
                      : context.go('/patients'),
                ),
                AppDimensions.hGap8,
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Solicitudes de alta de pacientes',
                        style: AppTypography.heading2(context),
                      ),
                      Text(
                        'Revisa solicitudes recibidas desde el directorio público.',
                        style: AppTypography.bodySmall(context)
                            .copyWith(color: colors.textMuted),
                      ),
                    ],
                  ),
                ),
                ShadButton.outline(
                  size: ShadButtonSize.sm,
                  leading: const Icon(LucideIcons.refreshCw, size: 14),
                  onPressed: _canWritePatients() ? () => _load() : null,
                  child: const Text('Actualizar'),
                ),
              ],
            ),
            AppDimensions.gap16,
            Expanded(child: _buildBody(context)),
          ],
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    final colors = AppColors.of(context);
    if (_org == null) {
      return const Center(child: Text('Selecciona una organización activa.'));
    }
    if (!_canWritePatients()) {
      return const Center(
        child: Text(
          'No cuentas con permiso (patients.write) para gestionar solicitudes de alta.',
          textAlign: TextAlign.center,
        ),
      );
    }
    if (_loading && _requests.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _requests.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, style: TextStyle(color: colors.error)),
            AppDimensions.gap12,
            ShadButton.outline(
              onPressed: _load,
              child: const Text('Reintentar'),
            ),
          ],
        ),
      );
    }
    if (_requests.isEmpty) {
      return Center(
        child: Text(
          'No hay solicitudes de alta pendientes en esta organización.',
          style: AppTypography.bodyMedium(context)
              .copyWith(color: colors.textMuted),
        ),
      );
    }

    return ListView.separated(
      itemCount: _requests.length + (_nextToken != null ? 1 : 0),
      separatorBuilder: (_, _) => AppDimensions.gap12,
      itemBuilder: (context, index) {
        if (index == _requests.length) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppDimensions.space8),
              child: ShadButton.outline(
                onPressed: _loadingMore ? null : () => _load(append: true),
                child: Text(_loadingMore ? 'Cargando...' : 'Cargar más'),
              ),
            ),
          );
        }

        final req = _requests[index];
        return AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      req.fullName,
                      style: AppTypography.labelLarge(context),
                    ),
                  ),
                  StatusBadge(
                    label: joinRequestStatusLabel(req.status),
                    type: req.isPending
                        ? StatusType.warning
                        : StatusType.neutral,
                  ),
                ],
              ),
              AppDimensions.gap8,
              Wrap(
                spacing: AppDimensions.space16,
                runSpacing: AppDimensions.space4,
                children: [
                  Text(
                    'Nacimiento: ${req.formattedBirthDate}',
                    style: AppTypography.bodySmall(context)
                        .copyWith(color: colors.textMuted),
                  ),
                  if (req.formattedDocument != null)
                    Text(
                      'Documento: ${req.formattedDocument}',
                      style: AppTypography.bodySmall(context)
                          .copyWith(color: colors.textMuted),
                    ),
                  if (req.phone != null && req.phone!.isNotEmpty)
                    Text(
                      'Teléfono: ${req.phone}',
                      style: AppTypography.bodySmall(context)
                          .copyWith(color: colors.textMuted),
                    ),
                  if (req.email != null && req.email!.isNotEmpty)
                    Text(
                      'Correo: ${req.email}',
                      style: AppTypography.bodySmall(context)
                          .copyWith(color: colors.textMuted),
                    ),
                ],
              ),
              if (req.reason != null && req.reason!.isNotEmpty) ...[
                AppDimensions.gap8,
                Text(
                  'Motivo: ${req.reason}',
                  style: AppTypography.bodySmall(context),
                ),
              ],
              if (req.isPending) ...[
                AppDimensions.gap12,
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    ShadButton.outline(
                      size: ShadButtonSize.sm,
                      onPressed: () => _reject(req),
                      child: const Text('Rechazar'),
                    ),
                    AppDimensions.hGap8,
                    ShadButton(
                      size: ShadButtonSize.sm,
                      onPressed: () => _approve(req),
                      child: const Text('Aprobar'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
