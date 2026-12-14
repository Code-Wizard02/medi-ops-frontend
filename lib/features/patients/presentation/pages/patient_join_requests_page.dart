import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../domain/directory_models.dart';
import '../../domain/patient_models.dart';
import '../../infrastructure/directory_repository.dart';
import '../../infrastructure/patients_repository.dart';
import '../components/join_request_sheets.dart';
import '../components/patient_dialogs.dart';

/// Solicitudes de alta de pacientes de la organización activa (HU-008d, AP-143, AP-145,
/// AP-146). Sólo con `patients.write`.
///
/// Subpantalla que vuelve a Pacientes. Una tarjeta por solicitud con quién la pide, cuándo,
/// los datos que trajo y su motivo; «Rechazar» y «Aprobar» del mismo tamaño. Aprobar y
/// rechazar van en hojas.
class PatientJoinRequestsPage extends StatefulWidget {
  const PatientJoinRequestsPage({super.key, this.now});

  /// Para pruebas: la hora «actual».
  final DateTime Function()? now;

  @override
  State<PatientJoinRequestsPage> createState() => _PatientJoinRequestsPageState();
}

class _PatientJoinRequestsPageState extends State<PatientJoinRequestsPage> {
  final _repo = serviceLocator<DirectoryRepository>();

  String? _org;
  bool _allowed = false;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  List<PatientJoinRequest> _requests = const [];
  String? _nextToken;

  DateTime get _now => widget.now?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _org = activeOrganizationId(context);
    _allowed = _canWritePatients();
    if (_org != null && _allowed) {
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
          final items = page.items.where((r) => r.isPending).toList();
          _requests = append ? [..._requests, ...items] : items;
          _nextToken = page.nextToken;
          _error = null;
        case FailureResult(failure: final f):
          _error = f.message;
      }
    });
  }

  void _back() => context.canPop() ? context.pop() : context.go('/patients');

  Future<void> _approve(PatientJoinRequest req) async {
    final org = _org;
    if (org == null) return;
    final result = await ApproveJoinRequestSheet.show(
      context,
      organizationId: org,
      request: req,
      directory: _repo,
      patients: serviceLocator<PatientsRepository>(),
    );
    if (result == null || !mounted) return;
    setState(() => _requests = _requests.where((r) => r.userId != req.userId).toList());
    final similar = result.duplicateCandidates.length;
    showUiToast(
      context,
      'Aprobaste a ${req.fullName}',
      subtitle: similar == 0
          ? 'Ya está en Pacientes.'
          : 'Se parece a ${similar == 1 ? 'otra ficha' : '$similar fichas'}: revísalo en su ficha.',
      icon: Icons.how_to_reg_outlined,
      actionLabel: result.patientId.isEmpty ? null : 'Abrir ficha',
      onTap: result.patientId.isEmpty ? null : () => context.push('/patients/${result.patientId}'),
    );
  }

  Future<void> _reject(PatientJoinRequest req) async {
    final org = _org;
    if (org == null) return;
    final done = await RejectJoinRequestSheet.show(
      context,
      request: req,
      reject: (reason) async {
        final res = await _repo.rejectJoinRequest(org, req.userId, reason: reason);
        return switch (res) {
          Success() => null,
          FailureResult(failure: final f) => f.message,
        };
      },
    );
    if (done != true || !mounted) return;
    setState(() => _requests = _requests.where((r) => r.userId != req.userId).toList());
    showUiToast(
      context,
      'Rechazaste la solicitud de ${req.fullName}',
      subtitle: 'Le avisamos con tu motivo.',
      icon: Icons.close_rounded,
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = context.uiWide;
    final pad = context.uiPagePad;
    final count = _requests.length;
    final subtitle = !_allowed || _org == null
        ? null
        : (_loading || count == 0)
        ? 'Llegan desde el directorio de clínicas'
        : '$count${_nextToken != null ? '+' : ''} por revisar · llegan desde el directorio de clínicas';
    return RefreshIndicator(
      onRefresh: () => _allowed ? _load() : Future.value(),
      child: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          UiSubpageHeader(
            title: 'Solicitudes de alta',
            subtitle: subtitle,
            backLabel: 'Pacientes',
            onBack: _back,
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(pad, wide ? 20 : 8, pad, 0),
            child: Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: wide ? 980 : double.infinity),
                child: _body(wide),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _body(bool wide) {
    final ui = context.ui;
    if (_org == null) {
      return const UiEmptyState(
        icon: Icons.apartment_rounded,
        title: 'Elige una clínica',
        body: 'Las solicitudes se ven por clínica.',
      );
    }
    if (!_allowed) {
      return const UiEmptyState(
        icon: Icons.lock_outline_rounded,
        title: 'No puedes revisar solicitudes de alta',
        body:
            'Se necesita el permiso para registrar pacientes. Pídeselo a la titular de la '
            'clínica en Equipo.',
      );
    }
    if (_loading) {
      return Column(
        children: [
          for (var i = 0; i < 2; i++)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: SizedBox(height: 210, child: UiShimmer(radius: 22, repeat: true)),
            ),
        ],
      );
    }
    if (_error != null && _requests.isEmpty) {
      return UiNotice(
        tone: UiTone.error,
        icon: Icons.error_outline_rounded,
        title: 'No pudimos cargar las solicitudes',
        body: _error,
        action: UiButton(
          label: 'Reintentar',
          size: UiButtonSize.sm,
          variant: UiButtonVariant.secondary,
          onPressed: _load,
        ),
      );
    }
    if (_requests.isEmpty) {
      return const UiEmptyState(
        icon: Icons.inbox_outlined,
        title: 'No hay solicitudes por revisar',
        body: 'Cuando alguien pida atenderse aquí desde el directorio, aparecerá en esta lista.',
      );
    }
    final cards = [
      for (final r in _requests)
        _RequestCard(
          request: r,
          now: _now,
          onApprove: () => _approve(r),
          onReject: () => _reject(r),
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (wide)
          for (var i = 0; i < cards.length; i += 2)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: cards[i]),
                  const SizedBox(width: 16),
                  Expanded(child: i + 1 < cards.length ? cards[i + 1] : const SizedBox()),
                ],
              ),
            )
        else
          for (final c in cards) Padding(padding: const EdgeInsets.only(bottom: 12), child: c),
        if (_nextToken != null)
          Center(
            child: UiButton(
              label: 'Cargar más',
              variant: UiButtonVariant.secondary,
              loading: _loadingMore,
              onPressed: () => _load(append: true),
            ),
          ),
        const SizedBox(height: 8),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.verified_user_outlined, size: 15, color: ui.colors.textTertiary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Aprobar crea su ficha o usa la que ya tiene, pero no le da acceso a su '
                'expediente: eso se hace desde su ficha con «Vincular cuenta», después de '
                'verificar su identificación.',
                style: ui.text.meta,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// «Hoy a las 09:12», «Ayer a las 18:40» o «12 dic».
String requestedLabel(DateTime at, DateTime now) {
  final l = at.toLocal();
  final time = '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}';
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(l.year, l.month, l.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'hoy a las $time';
  if (diff == 1) return 'ayer a las $time';
  final label = birthLabel(l);
  return 'el ${l.year == now.year ? label.substring(0, label.lastIndexOf(' ')) : label}';
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({
    required this.request,
    required this.now,
    required this.onApprove,
    required this.onReject,
  });

  final PatientJoinRequest request;
  final DateTime now;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final r = request;
    final birth = DateTime.tryParse(r.birthDate);
    final data = [
      if (r.formattedDocument case final d?) (Icons.badge_outlined, d),
      if (r.phone?.trim().isNotEmpty ?? false) (Icons.phone_outlined, r.phone!.trim()),
      if (r.email?.trim().isNotEmpty ?? false) (Icons.mail_outline_rounded, r.email!.trim()),
    ];
    final motive = r.reason?.trim();
    return UiCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              UiAvatar(name: r.fullName, tone: UiTone.info),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.fullName, style: ui.text.item),
                    const SizedBox(height: 2),
                    Text(birth == null ? r.birthDate : bornLabel(birth), style: ui.text.support),
                    if (r.createdAt != null)
                      Text(
                        'Pidió el alta ${requestedLabel(r.createdAt!, now)}',
                        style: ui.text.meta,
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (data.isNotEmpty || (motive?.isNotEmpty ?? false))
            Padding(
              padding: const EdgeInsets.only(left: 52, top: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (icon, text) in data)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: [
                          Icon(icon, size: 15, color: ui.colors.textSecondary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              text,
                              style: ui.text.support.copyWith(color: ui.colors.text),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (motive?.isNotEmpty ?? false)
                    Container(
                      margin: const EdgeInsets.only(top: 4),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: ui.colors.surfaceAlt,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        '«$motive»',
                        style: ui.text.support.copyWith(color: ui.colors.text),
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: UiButton(
                  label: 'Rechazar',
                  variant: UiButtonVariant.secondary,
                  expand: true,
                  onPressed: onReject,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: UiButton(
                  label: 'Aprobar',
                  icon: Icons.check_rounded,
                  expand: true,
                  onPressed: onApprove,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
