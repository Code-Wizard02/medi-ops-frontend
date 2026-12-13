import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../organizations/presentation/cubits/organizations_cubit.dart';
import '../../../organizations/presentation/cubits/organizations_state.dart';
import '../../../patients/presentation/components/patient_dialogs.dart' show activeOrganizationId;
import '../../domain/clinical_models.dart';
import '../../infrastructure/clinical_repository.dart';
import '../components/clinical_dialogs.dart';

/// Mis pacientes (AP-62): expedientes con acceso vigente y mis solicitudes abiertas
/// (HU-014, HU-018), en dos segmentos con su cuenta.
///
/// Cada paciente dice qué puedo ver, hasta cuándo y de dónde viene el acceso; si vence en
/// una semana o menos, se avisa. Las solicitudes dicen qué pedí, cuándo y con qué motivo.
class MyPatientsPage extends StatelessWidget {
  const MyPatientsPage({super.key, this.now});

  /// Para pruebas: la hora «actual».
  final DateTime Function()? now;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<OrganizationsCubit, OrganizationsState>(
      builder: (context, _) {
        final org = activeOrganizationId(context);
        if (org == null) return const Center(child: CircularProgressIndicator());
        return _MyPatientsView(key: ValueKey(org), organizationId: org, now: now);
      },
    );
  }
}

enum _Segment { active, pending }

class _MyPatientsView extends StatefulWidget {
  const _MyPatientsView({super.key, required this.organizationId, this.now});

  final String organizationId;
  final DateTime Function()? now;

  @override
  State<_MyPatientsView> createState() => _MyPatientsViewState();
}

class _MyPatientsViewState extends State<_MyPatientsView> {
  final _repo = serviceLocator<ClinicalRepository>();
  _Segment _segment = _Segment.active;
  AppResult<List<DoctorAccess>>? _active;
  AppResult<List<DoctorAccess>>? _pending;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final org = widget.organizationId;
    final results = await Future.wait([
      _repo.myPatients(org, status: 'ACTIVE'),
      _repo.myPatients(org, status: 'PENDING'),
    ]);
    if (!mounted) return;
    setState(() {
      _active = results[0];
      _pending = results[1];
    });
  }

  Future<void> _open(DoctorAccess a) async {
    await context.push('/patients/${a.patientId}', extra: 'Mis pacientes');
    if (mounted) await _load();
  }

  static int? _count(AppResult<List<DoctorAccess>>? r) => switch (r) {
    Success(value: final l) => l.length,
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final wide = context.uiWide;
    final pad = context.uiPagePad;
    final active = _count(_active);
    final pending = _count(_pending);
    String label(String text, int? n) => n == null || n == 0 ? text : '$text · $n';
    final current = _segment == _Segment.active ? _active : _pending;
    Widget limit(Widget child) => Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: wide ? 860 : double.infinity),
        child: child,
      ),
    );
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.only(bottom: 40),
        children: [
          UiScreenHeader(
            title: 'Mis pacientes',
            subtitle: 'Expedientes que puedes consultar',
            titleSize: wide ? 28 : 24,
            actions: [
              if (wide)
                UiButton(
                  label: 'Buscar paciente',
                  icon: Icons.search_rounded,
                  variant: UiButtonVariant.secondary,
                  onPressed: () => context.go('/patients'),
                ),
            ],
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: wide ? 420 : double.infinity),
                    child: UiSegmentedToggle<_Segment>.raised(
                      segments: [
                        UiSegment(value: _Segment.active, label: label('Con acceso', active)),
                        UiSegment(value: _Segment.pending, label: label('Solicitudes', pending)),
                      ],
                      value: _segment,
                      onChanged: (s) => setState(() => _segment = s),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                limit(switch (current) {
                  null => const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                  FailureResult(failure: final f) => UiNotice(
                    tone: UiTone.error,
                    icon: Icons.error_outline_rounded,
                    title: 'No pudimos cargar tus pacientes',
                    body: f.message,
                    action: UiButton(
                      label: 'Reintentar',
                      size: UiButtonSize.sm,
                      variant: UiButtonVariant.secondary,
                      onPressed: _load,
                    ),
                  ),
                  Success(value: final list) when list.isEmpty => UiCard(
                    child: _segment == _Segment.active
                        ? UiEmptyState(
                            icon: Icons.folder_shared_outlined,
                            title: 'Todavía no tienes expedientes',
                            body: 'Abre un paciente desde Pacientes y pide acceso a su expediente.',
                            action: UiButton(
                              label: 'Ir a Pacientes',
                              icon: Icons.groups_outlined,
                              variant: UiButtonVariant.secondary,
                              onPressed: () => context.go('/patients'),
                            ),
                          )
                        : const UiEmptyState(
                            icon: Icons.mark_email_read_outlined,
                            title: 'Sin solicitudes abiertas',
                            body:
                                'Cuando pidas acceso a un expediente, la verás aquí hasta que '
                                'se resuelva.',
                          ),
                  ),
                  Success(value: final list) => UiItemList(
                    children: [
                      for (final a in list)
                        _segment == _Segment.active ? _activeItem(a) : _pendingItem(a),
                    ],
                  ),
                }),
                if (_segment == _Segment.pending) ...[
                  const SizedBox(height: 12),
                  limit(
                    Row(
                      children: [
                        Icon(Icons.schedule_rounded, size: 15, color: ui.colors.textTertiary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Las solicitudes las aprueba el paciente, su tutor o la autoridad '
                            'clínica.',
                            style: ui.text.meta,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  DateTime get _now => widget.now?.call() ?? DateTime.now();

  String _name(DoctorAccess a) => a.patientName.isNotEmpty ? a.patientName : 'Paciente';

  Widget _activeItem(DoctorAccess a) {
    final soon = expiresSoonLabel(a.expiresAt, _now);
    final source = a.source == 'INTERCONSULTA'
        ? 'Por interconsulta'
        : (accessSourceLabels[a.source] ?? '');
    return UiListItem(
      leading: UiAvatar(name: _name(a), size: 40),
      title: _name(a),
      detail:
          '${accessScopeLabels[a.scope] ?? a.scope}'
          '${isReadOnlyAccess(a) ? ' · sólo lectura' : ''}',
      meta: [
        if (a.expiresAt != null) 'Hasta el ${shortDate(a.expiresAt!)}',
        if (source.isNotEmpty) source,
      ].join(' · '),
      footer: [if (soon != null) UiStatusChip(soon, tone: UiTone.warning, dot: true)],
      chevron: true,
      onTap: () => _open(a),
    );
  }

  Widget _pendingItem(DoctorAccess a) {
    return UiListItem(
      leading: UiAvatar(name: _name(a), size: 40, tone: UiTone.neutral),
      title: _name(a),
      detail: '${accessScopeLabels[a.scope] ?? a.scope} · ${a.requestedDays} días',
      meta: [
        if (a.requestedAt != null) 'Pediste ${whenInSentence(a.requestedAt, _now)}',
        if (a.reason.isNotEmpty) '«${a.reason}»',
      ].join(' · '),
      trailing: const UiStatusChip('Pendiente', tone: UiTone.warning, dot: true),
      chevron: true,
      onTap: () => _open(a),
    );
  }
}
