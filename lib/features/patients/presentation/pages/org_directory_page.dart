import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/errors/backend_error_code.dart';
import '../../../../core/network/idempotency_key.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/app_card.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../domain/directory_models.dart';
import '../../domain/patient_models.dart';
import '../../infrastructure/directory_repository.dart';
import '../components/patient_dialogs.dart'
    show documentTypes, toast, validateBirthDate;

/// Directorio público de organizaciones y solicitudes de alta del usuario
/// (HU-008d, AP-140, AP-142, AP-144, AP-146).
class OrgDirectoryPage extends StatefulWidget {
  const OrgDirectoryPage({super.key});

  @override
  State<OrgDirectoryPage> createState() => _OrgDirectoryPageState();
}

class _OrgDirectoryPageState extends State<OrgDirectoryPage> {
  final _repo = serviceLocator<DirectoryRepository>();
  final _searchCtrl = TextEditingController();
  Timer? _debounce;

  int _tab = 0; // 0 = Directorio, 1 = Mis solicitudes

  // Estado de búsqueda
  String _lastQuery = '';
  bool _searching = false;
  bool _loadingMoreOrgs = false;
  String? _searchError;
  List<DirectoryOrganization> _orgs = const [];
  String? _orgsNextToken;

  // Estado de mis solicitudes
  bool _loadingMine = true;
  bool _loadingMoreMine = false;
  String? _mineError;
  List<PatientJoinRequest> _myRequests = const [];
  String? _mineNextToken;
  String? _cancellingOrgId;

  @override
  void initState() {
    super.initState();
    _loadMyRequests();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _lastQuery = '';
        _orgs = const [];
        _orgsNextToken = null;
        _searchError = null;
      });
      return;
    }
    if (trimmed.length < 2) {
      setState(() {
        _searchError = 'Escribe al menos 2 caracteres para buscar.';
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(trimmed));
  }

  Future<void> _search(String query, {bool append = false}) async {
    final trimmed = query.trim();
    if (trimmed.length < 2) {
      setState(() {
        _searchError = 'Escribe al menos 2 caracteres para buscar.';
      });
      return;
    }
    setState(() {
      if (append) {
        _loadingMoreOrgs = true;
      } else {
        _searching = true;
        _searchError = null;
        _lastQuery = trimmed;
      }
    });
    final result = await _repo.searchDirectory(
      trimmed,
      nextToken: append ? _orgsNextToken : null,
    );
    if (!mounted) return;
    setState(() {
      _searching = false;
      _loadingMoreOrgs = false;
      switch (result) {
        case Success(value: final page):
          _orgs = append ? [..._orgs, ...page.items] : page.items;
          _orgsNextToken = page.nextToken;
          _searchError = null;
        case FailureResult(failure: final f):
          final code = f is PatientsFailure ? f.code : null;
          _searchError = code == BackendErrorCode.searchTooShort
              ? 'Escribe al menos 2 caracteres para buscar.'
              : f.message;
      }
    });
  }

  Future<void> _loadMyRequests({bool append = false}) async {
    setState(() {
      if (append) {
        _loadingMoreMine = true;
      } else {
        _loadingMine = true;
        _mineError = null;
      }
    });
    final result = await _repo.listMyJoinRequests(
      nextToken: append ? _mineNextToken : null,
    );
    if (!mounted) return;
    setState(() {
      _loadingMine = false;
      _loadingMoreMine = false;
      switch (result) {
        case Success(value: final page):
          _myRequests = append ? [..._myRequests, ...page.items] : page.items;
          _mineNextToken = page.nextToken;
          _mineError = null;
        case FailureResult(failure: final f):
          _mineError = f.message;
      }
    });
  }

  Future<void> _openJoinRequestDialog(DirectoryOrganization org) async {
    final auth = context.read<AuthCubit>().state;
    final profile = auth is Authenticated ? auth.profile : null;

    final fullName = TextEditingController(text: profile?.fullName ?? '');
    final birthDate = TextEditingController();
    final phone = TextEditingController(text: profile?.phoneNumber ?? '');
    final email = TextEditingController(text: profile?.email ?? '');
    final docNumber = TextEditingController();
    final reason = TextEditingController();
    String? docType;
    String? formError;
    var submitting = false;
    final idempotencyKey = IdempotencyKey.generate();

    final created = await showShadDialog<PatientJoinRequest>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          final colors = AppColors.of(dialogContext);

          Future<void> submit() async {
            final nameVal = fullName.text.trim();
            final birthErr = validateBirthDate(birthDate.text);
            if (nameVal.length < 3) {
              setDialogState(
                () => formError = 'Ingresa tu nombre completo.',
              );
              return;
            }
            if (birthErr != null) {
              setDialogState(() => formError = birthErr);
              return;
            }
            if (docNumber.text.trim().isNotEmpty &&
                (docType == null || docType!.isEmpty)) {
              setDialogState(
                () => formError = 'Selecciona el tipo de documento.',
              );
              return;
            }
            setDialogState(() {
              submitting = true;
              formError = null;
            });

            final res = await _repo.submitJoinRequest(
              CreateJoinRequestInput(
                organizationId: org.organizationId,
                fullName: nameVal,
                birthDate: birthDate.text.trim(),
                phone: phone.text,
                email: email.text,
                documentType: docType,
                documentNumber: docNumber.text,
                reason: reason.text,
              ),
              idempotencyKey: idempotencyKey,
            );
            if (!dialogContext.mounted) return;
            switch (res) {
              case Success(value: final req):
                Navigator.of(dialogContext).pop(req);
              case FailureResult(failure: final f):
                final code = f is PatientsFailure ? f.code : null;
                setDialogState(() {
                  submitting = false;
                  formError = code == BackendErrorCode.patientAlreadyEnrolled
                      ? 'Ya estás asociado como paciente en esta organización.'
                      : f.message;
                });
            }
          }

          return ShadDialog(
            title: Text('Solicitar alta en ${org.displayName}'),
            description: const Text(
              'El personal de la clínica revisará tu solicitud para crear o '
              'asociar tu expediente. La vinculación de tu cuenta se completa '
              'por separado al verificar tu identidad.',
            ),
            actions: [
              ShadButton.outline(
                onPressed: submitting
                    ? null
                    : () => Navigator.of(dialogContext).pop(),
                child: const Text('Cancelar'),
              ),
              ShadButton(
                onPressed: submitting ? null : submit,
                child: Text(submitting ? 'Enviando...' : 'Enviar solicitud'),
              ),
            ],
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppDimensions.gap8,
                  ShadInput(
                    controller: fullName,
                    placeholder: const Text('Nombre completo *'),
                  ),
                  AppDimensions.gap12,
                  ShadInput(
                    controller: birthDate,
                    placeholder: const Text('Fecha de nacimiento (AAAA-MM-DD) *'),
                  ),
                  AppDimensions.gap12,
                  ShadInput(
                    controller: phone,
                    placeholder: const Text('Teléfono (opcional)'),
                    keyboardType: TextInputType.phone,
                  ),
                  AppDimensions.gap12,
                  ShadInput(
                    controller: email,
                    placeholder: const Text('Correo electrónico (opcional)'),
                    keyboardType: TextInputType.emailAddress,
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
                          controller: docNumber,
                          placeholder: const Text('Número (opcional)'),
                        ),
                      ),
                    ],
                  ),
                  AppDimensions.gap12,
                  ShadInput(
                    controller: reason,
                    placeholder: const Text('Motivo o comentarios (opcional)'),
                    maxLines: 2,
                  ),
                  if (formError != null) ...[
                    AppDimensions.gap12,
                    Text(
                      formError!,
                      style: AppTypography.bodySmall(dialogContext).copyWith(
                        color: colors.error,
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

    fullName.dispose();
    birthDate.dispose();
    phone.dispose();
    email.dispose();
    docNumber.dispose();
    reason.dispose();

    if (created != null && mounted) {
      toast(context, 'Solicitud enviada a ${org.displayName}.');
      setState(() => _tab = 1);
      await _loadMyRequests();
    }
  }

  Future<void> _cancelRequest(PatientJoinRequest req) async {
    final confirmed = await showShadDialog<bool>(
      context: context,
      builder: (dialogContext) => ShadDialog(
        title: const Text('Cancelar solicitud'),
        description: Text(
          '¿Deseas cancelar tu solicitud de alta en ${req.displayOrganizationName}?',
        ),
        actions: [
          ShadButton.outline(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Mantener'),
          ),
          ShadButton.destructive(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Cancelar solicitud'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _cancellingOrgId = req.organizationId);
    final res = await _repo.cancelMyJoinRequest(req.organizationId);
    if (!mounted) return;
    setState(() => _cancellingOrgId = null);

    switch (res) {
      case Success():
        toast(context, 'Solicitud cancelada.');
        await _loadMyRequests();
      case FailureResult(failure: final f):
        final code = f is PatientsFailure ? f.code : null;
        toast(
          context,
          code == BackendErrorCode.requestAlreadyResolved
              ? 'La solicitud ya fue resuelta por la organización.'
              : f.message,
          error: true,
        );
        await _loadMyRequests();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Padding(
      padding: AppDimensions.paddingPage,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Directorio de clínicas', style: AppTypography.heading2(context)),
          AppDimensions.gap4,
          Text(
            'Busca una clínica o centro médico visible en el directorio y solicita tu alta como paciente.',
            style: AppTypography.bodySmall(context)
                .copyWith(color: colors.textMuted),
          ),
          AppDimensions.gap16,
          Wrap(
            spacing: AppDimensions.space8,
            runSpacing: AppDimensions.space8,
            children: [
              _tab == 0
                  ? ShadButton.secondary(
                      size: ShadButtonSize.sm,
                      onPressed: () {},
                      child: const Text('Buscar organizaciones'),
                    )
                  : ShadButton.outline(
                      size: ShadButtonSize.sm,
                      onPressed: () => setState(() => _tab = 0),
                      child: const Text('Buscar organizaciones'),
                    ),
              _tab == 1
                  ? ShadButton.secondary(
                      size: ShadButtonSize.sm,
                      onPressed: () {},
                      child: Text('Mis solicitudes (${_myRequests.length})'),
                    )
                  : ShadButton.outline(
                      size: ShadButtonSize.sm,
                      onPressed: () {
                        setState(() => _tab = 1);
                        _loadMyRequests();
                      },
                      child: Text('Mis solicitudes (${_myRequests.length})'),
                    ),
            ],
          ),
          AppDimensions.gap16,
          Expanded(
            child: _tab == 0
                ? _buildSearchTab(context)
                : _buildMyRequestsTab(context),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchTab(BuildContext context) {
    final colors = AppColors.of(context);
    final pendingOrgIds = _myRequests
        .where((r) => r.isPending)
        .map((r) => r.organizationId)
        .toSet();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: ShadInput(
                controller: _searchCtrl,
                placeholder:
                    const Text('Nombre de clínica o ciudad (mín. 2 caracteres)'),
                leading: const Icon(LucideIcons.search, size: 16),
                onChanged: _onSearchChanged,
                onSubmitted: (v) => _search(v),
              ),
            ),
            AppDimensions.hGap8,
            ShadButton.outline(
              onPressed: _searching ? null : () => _search(_searchCtrl.text),
              child: const Text('Buscar'),
            ),
          ],
        ),
        if (_searchError != null) ...[
          AppDimensions.gap8,
          Text(
            _searchError!,
            style: AppTypography.bodySmall(context).copyWith(color: colors.error),
          ),
        ],
        AppDimensions.gap16,
        Expanded(
          child: _searching
              ? const Center(child: CircularProgressIndicator())
              : _lastQuery.isEmpty
                  ? Center(
                      child: Text(
                        'Escribe al menos 2 caracteres para buscar clínicas disponibles.',
                        textAlign: TextAlign.center,
                        style: AppTypography.bodyMedium(context)
                            .copyWith(color: colors.textMuted),
                      ),
                    )
                  : _orgs.isEmpty
                      ? Center(
                          child: Text(
                            'No se encontraron organizaciones para "$_lastQuery".',
                            textAlign: TextAlign.center,
                            style: AppTypography.bodyMedium(context)
                                .copyWith(color: colors.textMuted),
                          ),
                        )
                      : ListView.separated(
                          itemCount:
                              _orgs.length + (_orgsNextToken != null ? 1 : 0),
                          separatorBuilder: (_, _) => AppDimensions.gap12,
                          itemBuilder: (context, index) {
                            if (index == _orgs.length) {
                              return Center(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: AppDimensions.space8,
                                  ),
                                  child: ShadButton.outline(
                                    onPressed: _loadingMoreOrgs
                                        ? null
                                        : () =>
                                            _search(_lastQuery, append: true),
                                    child: Text(
                                      _loadingMoreOrgs
                                          ? 'Cargando...'
                                          : 'Cargar más',
                                    ),
                                  ),
                                ),
                              );
                            }
                            final org = _orgs[index];
                            final hasPending =
                                pendingOrgIds.contains(org.organizationId);
                            return AppCard(
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(
                                      AppDimensions.space10,
                                    ),
                                    decoration: BoxDecoration(
                                      color: colors.primaryContainer,
                                      borderRadius:
                                          AppDimensions.borderRadiusMd,
                                    ),
                                    child: Icon(
                                      LucideIcons.building2,
                                      color: colors.primary,
                                      size: 20,
                                    ),
                                  ),
                                  AppDimensions.hGap12,
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          org.displayName,
                                          style:
                                              AppTypography.labelLarge(context),
                                        ),
                                        AppDimensions.gap4,
                                        Text(
                                          [
                                            organizationTypeLabel(org.type),
                                            if (org.city != null &&
                                                org.city!.isNotEmpty)
                                              org.city!,
                                          ].join(' · '),
                                          style: AppTypography.bodySmall(context)
                                              .copyWith(color: colors.textMuted),
                                        ),
                                      ],
                                    ),
                                  ),
                                  AppDimensions.hGap12,
                                  if (hasPending)
                                    const StatusBadge(
                                      label: 'Pendiente',
                                      type: StatusType.warning,
                                    )
                                  else
                                    ShadButton(
                                      size: ShadButtonSize.sm,
                                      onPressed: () =>
                                          _openJoinRequestDialog(org),
                                      child: const Text('Solicitar alta'),
                                    ),
                                ],
                              ),
                            );
                          },
                        ),
        ),
      ],
    );
  }

  Widget _buildMyRequestsTab(BuildContext context) {
    final colors = AppColors.of(context);
    if (_loadingMine && _myRequests.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_mineError != null && _myRequests.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_mineError!, style: TextStyle(color: colors.error)),
            AppDimensions.gap12,
            ShadButton.outline(
              onPressed: _loadMyRequests,
              child: const Text('Reintentar'),
            ),
          ],
        ),
      );
    }
    if (_myRequests.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Aún no has enviado solicitudes de alta.',
              style: AppTypography.bodyMedium(context)
                  .copyWith(color: colors.textMuted),
            ),
            AppDimensions.gap12,
            ShadButton.outline(
              onPressed: () => setState(() => _tab = 0),
              child: const Text('Buscar organizaciones'),
            ),
          ],
        ),
      );
    }

    return ListView.separated(
      itemCount: _myRequests.length + (_mineNextToken != null ? 1 : 0),
      separatorBuilder: (_, _) => AppDimensions.gap12,
      itemBuilder: (context, index) {
        if (index == _myRequests.length) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppDimensions.space8),
              child: ShadButton.outline(
                onPressed: _loadingMoreMine
                    ? null
                    : () => _loadMyRequests(append: true),
                child: Text(_loadingMoreMine ? 'Cargando...' : 'Cargar más'),
              ),
            ),
          );
        }

        final req = _myRequests[index];
        final badgeType = switch (req.status) {
          JoinRequestStatus.approved => StatusType.success,
          JoinRequestStatus.rejected => StatusType.error,
          JoinRequestStatus.pending => StatusType.warning,
          _ => StatusType.neutral,
        };

        return AppCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      req.displayOrganizationName,
                      style: AppTypography.labelLarge(context),
                    ),
                  ),
                  StatusBadge(
                    label: joinRequestStatusLabel(req.status),
                    type: badgeType,
                  ),
                ],
              ),
              AppDimensions.gap8,
              Text(
                '${req.fullName} · Nacimiento: ${req.formattedBirthDate}',
                style: AppTypography.bodySmall(context)
                    .copyWith(color: colors.textMuted),
              ),
              if (req.createdAt != null) ...[
                AppDimensions.gap4,
                Text(
                  'Enviada el ${formatDate(req.createdAt!.toLocal())}',
                  style: AppTypography.bodySmall(context)
                      .copyWith(color: colors.textMuted),
                ),
              ],
              if (req.resolutionReason != null &&
                  req.resolutionReason!.isNotEmpty) ...[
                AppDimensions.gap8,
                Text(
                  'Motivo: ${req.resolutionReason}',
                  style: AppTypography.bodySmall(context).copyWith(
                    color: req.isRejected ? colors.error : colors.textMuted,
                  ),
                ),
              ],
              if (req.isApproved) ...[
                AppDimensions.gap8,
                Text(
                  'Tu expediente quedó registrado en la organización. Para ver tu '
                  'historial desde esta cuenta, pide al personal vincularla tras '
                  'verificar tu identificación.',
                  style: AppTypography.bodySmall(context)
                      .copyWith(color: colors.textMuted),
                ),
              ],
              if (req.isPending) ...[
                AppDimensions.gap12,
                Align(
                  alignment: Alignment.centerRight,
                  child: ShadButton.outline(
                    size: ShadButtonSize.sm,
                    onPressed: _cancellingOrgId == req.organizationId
                        ? null
                        : () => _cancelRequest(req),
                    child: Text(
                      _cancellingOrgId == req.organizationId
                          ? 'Cancelando...'
                          : 'Cancelar solicitud',
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
