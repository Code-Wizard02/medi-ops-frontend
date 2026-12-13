import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show ShadButton, ShadDialog, ShadInput, showShadDialog;

import '../../../../app/di/service_locator.dart';
import '../../../../core/domain/entities/paginated_list.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../clinical/domain/clinical_models.dart';
import '../../../clinical/infrastructure/clinical_repository.dart';
import '../../../clinical/presentation/components/clinical_dialogs.dart' show isReadOnlyAccess;
import '../../../clinical/presentation/components/clinical_record_section.dart';
import '../../../clinical/presentation/components/vitals_widgets.dart';
import '../../../organizations/presentation/cubits/organizations_cubit.dart';
import '../../../organizations/presentation/cubits/organizations_state.dart';
import '../../../prescriptions/presentation/components/patient_prescriptions_section.dart';
import '../../../scheduling/presentation/components/patient_appointments_section.dart';
import '../../../scheduling/presentation/pages/agenda_page.dart' show StaffScope;
import '../../../telemedicine/presentation/components/patient_referrals_section.dart';
import '../../domain/patient_models.dart';
import '../components/patient_dialogs.dart';
import '../cubits/patient_record_cubit.dart';

/// Ficha del paciente: encabezado con su identidad y estados, las acciones que el permiso
/// real deja hacer y pestañas por tema según el rol.
///
/// - Médico con acceso: Resumen · Expediente · Signos · Citas · Tratamiento (recetas e
///   interconsultas).
/// - Médico sin acceso, pendiente o revocado: Datos · Citas, con un aviso que dice qué sigue.
/// - Enfermería: Signos · Citas · Datos. Recepción y administración: Datos · Citas.
/// - La autoridad clínica suma «Accesos» para resolver y revocar los de los médicos.
///
/// En el teléfono es una subpantalla completa (flecha arriba o retroceso nativo); en la
/// ventana ancha las acciones van como botones junto al nombre.
class PatientDetailPage extends StatelessWidget {
  const PatientDetailPage({super.key, required this.patientId, this.backLabel, this.now});

  final String patientId;

  /// Nombre de la pantalla a la que se regresa («Mis pacientes»); por omisión, Pacientes.
  final String? backLabel;

  /// Para pruebas: la hora «actual».
  final DateTime Function()? now;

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
          child: _DetailView(backLabel: backLabel ?? 'Pacientes', now: now),
        );
      },
    );
  }
}

enum _Tab { resumen, expediente, signos, citas, tratamiento, datos, accesos }

const _tabLabels = {
  _Tab.resumen: 'Resumen',
  _Tab.expediente: 'Expediente',
  _Tab.signos: 'Signos',
  _Tab.citas: 'Citas',
  _Tab.tratamiento: 'Tratamiento',
  _Tab.datos: 'Datos',
  _Tab.accesos: 'Accesos',
};

/// Lo que el usuario puede hacer con este paciente, según su membresía y su acceso.
class _Perms {
  _Perms({
    required this.scope,
    required this.caps,
    required this.isNurse,
    required this.view,
    required this.canReadNotes,
    required this.record,
    required this.soloPractice,
  });

  final StaffScope? scope;
  final Set<String> caps;
  final bool isNurse;
  final PatientAccessView? view;
  final bool canReadNotes;
  final PatientRecord record;
  final bool soloPractice;

  bool get isDoctor => view?.isDoctor ?? scope?.isDoctor ?? false;
  DoctorAccess? get mine => view?.mine;
  bool get active => record.enrollment.isActive;
  bool get hasAccess => isDoctor && (mine?.isActive ?? false);
  bool get readOnly => isReadOnlyAccess(mine);
  bool get hasAgenda => scope?.hasAgenda ?? false;
  bool get canAuthorize => view?.canAuthorize ?? false;

  bool get canVitals =>
      caps.contains(ClinicalCaps.vitalsCreate) &&
      (isNurse || (isDoctor && (mine?.coversVitals ?? false)));
  bool get canRecordVitals => canVitals && active && !readOnly;
  bool get canWriteNotes =>
      isDoctor &&
      caps.contains(ClinicalCaps.notesWrite) &&
      (mine?.coversNotes ?? false) &&
      !readOnly &&
      active;
  bool get canPrescribe => canWriteNotes;
  bool get canEditData => record.can(PatientCaps.write) && active;

  /// Un médico que aún no tiene acceso vigente puede pedirlo.
  bool get canRequest =>
      isDoctor &&
      active &&
      (mine == null || const {'REJECTED', 'REVOKED', 'EXPIRED'}.contains(mine!.status));

  List<_Tab> get tabs {
    if (isDoctor && hasAccess) {
      return [
        _Tab.resumen,
        if (canReadNotes) _Tab.expediente,
        if (canVitals) _Tab.signos,
        if (hasAgenda) _Tab.citas,
        if (canReadNotes) _Tab.tratamiento,
        if (canAuthorize) _Tab.accesos,
      ];
    }
    if (isDoctor) {
      return [_Tab.datos, if (hasAgenda) _Tab.citas, if (canAuthorize) _Tab.accesos];
    }
    return [
      if (canVitals) _Tab.signos,
      if (canVitals && hasAgenda) _Tab.citas,
      _Tab.datos,
      if (!canVitals && hasAgenda) _Tab.citas,
      if (canReadNotes) ...[_Tab.expediente, _Tab.tratamiento],
      if (canAuthorize) _Tab.accesos,
    ];
  }
}

class _DetailView extends StatefulWidget {
  const _DetailView({required this.backLabel, this.now});

  final String backLabel;
  final DateTime Function()? now;

  @override
  State<_DetailView> createState() => _DetailViewState();
}

class _DetailViewState extends State<_DetailView> {
  final _clinical = serviceLocator<ClinicalRepository>();
  bool _clinicalLoaded = false;
  PatientAccessView? _view;
  List<ClinicalNote> _notes = const [];
  String? _nextToken;
  bool _canReadNotes = false;
  _Tab? _tab;

  /// Qué lista de «Tratamiento» se ve en el teléfono.
  _Treatment _treatment = _Treatment.prescriptions;

  /// Sube al cambiar algo desde el encabezado, para que la pestaña vuelva a cargar.
  int _rev = 0;

  PatientRecordCubit get _cubit => context.read<PatientRecordCubit>();
  String get _org => _cubit.organizationId;
  String get _pid => _cubit.patientId;
  DateTime get _now => widget.now?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _loadClinical();
  }

  Future<void> _loadClinical() async {
    final results = await Future.wait([
      _clinical.accessView(_org, _pid),
      _clinical.notes(_org, _pid),
    ]);
    if (!mounted) return;
    final view = results[0] as AppResult<PatientAccessView>;
    final notes = results[1] as AppResult<PaginatedList<ClinicalNote>>;
    setState(() {
      _clinicalLoaded = true;
      _view = switch (view) {
        Success(value: final v) => v,
        FailureResult() => null,
      };
      switch (notes) {
        case Success(value: final page):
          _canReadNotes = true;
          _notes = page.items;
          _nextToken = page.nextToken;
        case FailureResult():
          _canReadNotes = false;
          _notes = const [];
          _nextToken = null;
      }
    });
  }

  Future<void> _moreNotes() async {
    final result = await _clinical.notes(_org, _pid, nextToken: _nextToken);
    if (!mounted) return;
    switch (result) {
      case Success(value: final page):
        setState(() {
          _notes = [..._notes, ...page.items];
          _nextToken = page.nextToken;
        });
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
  }

  void _back() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/patients');
    }
  }

  _Perms _perms(PatientRecord record) {
    final auth = context.read<AuthCubit>().state;
    final membership = auth is Authenticated
        ? auth.profile.memberships
              .where((m) => m.organizationId == _org && m.status == 'ACTIVE')
              .firstOrNull
        : null;
    return _Perms(
      scope: StaffScope.of(context, _org),
      caps: {...?membership?.effectiveCapabilities},
      isNurse: membership?.operationalRole == 'NURSE',
      view: _view,
      canReadNotes: _canReadNotes,
      record: record,
      soloPractice: membership?.type == 'SOLO_PRACTICE',
    );
  }

  /* ── acciones del encabezado ── */

  Future<void> _after(
    bool changed,
    _Tab tab, {
    bool clinical = false,
    _Treatment? treatment,
  }) async {
    if (!changed || !mounted) return;
    setState(() {
      _tab = tab;
      if (treatment != null) _treatment = treatment;
      _rev++;
    });
    if (clinical) await _loadClinical();
  }

  Future<void> _newNote(PatientRecord r) async => _after(
    await createNoteFor(
      context,
      organizationId: _org,
      patientId: _pid,
      patientName: r.patient.fullName,
    ),
    _Tab.expediente,
    clinical: true,
  );

  Future<void> _vitals(PatientRecord r) async => _after(
    await recordVitalsFor(
      context,
      organizationId: _org,
      patientId: _pid,
      patientName: r.patient.fullName,
    ),
    _Tab.signos,
  );

  Future<void> _prescribe(PatientRecord r) async => _after(
    await issuePrescriptionFor(
      context,
      organizationId: _org,
      patientId: _pid,
      patientName: r.patient.fullName,
    ),
    _Tab.tratamiento,
    treatment: _Treatment.prescriptions,
  );

  Future<void> _book(PatientRecord r, StaffScope scope) async => _after(
    await bookAppointmentFor(
      context,
      organizationId: _org,
      patientId: _pid,
      patientName: r.patient.fullName,
      scope: scope,
    ),
    _Tab.citas,
  );

  Future<void> _referral(PatientRecord r, StaffScope scope) async => _after(
    await requestReferralFor(
      context,
      organizationId: _org,
      patientId: _pid,
      patientName: r.patient.fullName,
      userId: scope.userId,
    ),
    _Tab.tratamiento,
    treatment: _Treatment.referrals,
  );

  Future<void> _requestAccess(PatientRecord r) async {
    final sent = await requestAccessFor(
      context,
      organizationId: _org,
      patientId: _pid,
      patientName: r.patient.fullName,
    );
    if (sent && mounted) await _loadClinical();
  }

  List<_Action> _actions(_Perms p) {
    final r = p.record;
    final scope = p.scope;
    if (p.isDoctor) {
      if (!p.hasAccess) return const [];
      return [
        if (p.canWriteNotes)
          _Action('Nota', 'Nueva nota', Icons.note_add_outlined, () => _newNote(r)),
        if (p.canRecordVitals)
          _Action('Signos', 'Signos', Icons.monitor_heart_outlined, () => _vitals(r)),
        if (p.canPrescribe)
          _Action('Receta', 'Receta', Icons.medication_outlined, () => _prescribe(r)),
        if (p.hasAgenda && p.active && scope != null)
          _Action('Cita', 'Cita', Icons.edit_calendar_outlined, () => _book(r, scope)),
        if (p.canPrescribe && scope != null)
          _Action('2ª opinión', 'Interconsulta', Icons.forum_outlined, () => _referral(r, scope)),
      ];
    }
    return [
      if (p.canRecordVitals)
        _Action(
          'Registrar signos',
          'Registrar signos',
          Icons.monitor_heart_outlined,
          () => _vitals(r),
        ),
      if (p.canEditData && !p.isNurse)
        _Action(
          'Editar datos',
          'Editar datos',
          Icons.edit_outlined,
          () => _editPatient(context, r),
        ),
      if (p.hasAgenda && p.active && scope != null)
        _Action(
          'Agendar cita',
          'Agendar cita',
          Icons.edit_calendar_outlined,
          () => _book(r, scope),
        ),
      if (p.canEditData && !p.isNurse)
        _Action(
          'Representante',
          'Agregar representante',
          Icons.person_add_alt_outlined,
          () => _addGuardian(context),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<PatientRecordCubit, PatientRecordState>(
      builder: (context, state) {
        final record = state.record;
        if (state.loading || (record != null && !_clinicalLoaded)) {
          return const Center(child: CircularProgressIndicator());
        }
        if (record == null) return _NotFound(failure: state.failure, onBack: _back);
        final p = _perms(record);
        final tabs = p.tabs;
        final tab = tabs.contains(_tab) ? _tab! : tabs.first;
        final wide = context.uiWide;
        final pad = context.uiPagePad;
        final actions = _actions(p);
        return CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: _Header(
                record: record,
                perms: p,
                backLabel: widget.backLabel,
                onBack: _back,
                actions: wide ? actions : const [],
              ),
            ),
            if (!wide && actions.isNotEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(pad, 0, pad, 16),
                  child: _ActionTiles(actions: actions, primaryFirst: p.isDoctor || p.isNurse),
                ),
              ),
            if (tabs.length > 1)
              SliverPersistentHeader(
                pinned: true,
                delegate: _TabsDelegate(
                  color: context.ui.colors.background,
                  tabs: UiTabs<_Tab>(
                    tabs: [
                      for (final t in tabs)
                        UiTabItem(
                          id: t,
                          label: _tabLabels[t]!,
                          count: t == _Tab.expediente && _notes.isNotEmpty ? _notes.length : null,
                        ),
                    ],
                    active: tab,
                    onChanged: (t) => setState(() => _tab = t),
                  ),
                ),
              ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(pad, tabs.length > 1 ? (wide ? 24 : 18) : 4, pad, 40),
              sliver: SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ..._notices(p, record),
                    KeyedSubtree(key: ValueKey('$tab/$_rev'), child: _content(tab, p, record)),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  List<Widget> _notices(_Perms p, PatientRecord record) {
    final wide = context.uiWide;
    Widget box(Widget child) => Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: wide ? 860 : double.infinity),
          child: child,
        ),
      ),
    );
    final e = record.enrollment;
    return [
      if (!e.isActive)
        box(
          UiNotice(
            tone: UiTone.warning,
            icon: Icons.link_off_rounded,
            title: 'Asociación inactiva',
            body:
                'La asociación con esta clínica está inactiva'
                '${e.reason != null ? ' (${e.reason})' : ''}. No admite cambios hasta reactivarla.',
          ),
        ),
      if (p.isDoctor && !(p.hasAccess && !p.readOnly))
        box(
          DoctorAccessNotice(
            access: p.mine,
            canRequest: p.canRequest,
            onRequest: () => _requestAccess(record),
            now: _now,
          ),
        ),
      if (!p.isDoctor && !p.canReadNotes && !p.canVitals)
        box(
          const UiNotice(
            tone: UiTone.neutral,
            icon: Icons.lock_outline_rounded,
            body:
                'El expediente clínico sólo lo ve el personal médico con acceso. Aquí gestionas '
                'datos, representantes y citas.',
          ),
        ),
    ];
  }

  Widget _content(_Tab tab, _Perms p, PatientRecord record) {
    final wide = context.uiWide;
    final name = record.patient.fullName;
    Widget narrow(Widget child) => Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: wide ? 860 : double.infinity),
        child: child,
      ),
    );
    switch (tab) {
      case _Tab.resumen:
        final clinical = [
          if (p.canVitals)
            UiSection(
              title: 'Signos vitales',
              bare: true,
              action: _link('Ver todo', () => setState(() => _tab = _Tab.signos)),
              child: LatestVitalsCard(organizationId: _org, patientId: _pid),
            ),
          if (p.canReadNotes)
            UiSection(
              title: 'Última nota',
              bare: true,
              action: _link('Expediente', () => setState(() => _tab = _Tab.expediente)),
              child: _notes.isEmpty
                  ? UiCard(
                      padding: const EdgeInsets.all(16),
                      child: Text('Sin notas todavía.', style: context.ui.text.support),
                    )
                  : ClinicalNotesList(
                      notes: _notes.take(1).toList(),
                      organizationId: _org,
                      patientId: _pid,
                      patientName: name,
                      canEdit: (_) => false,
                      onChanged: _loadClinical,
                      onOpen: () => setState(() => _tab = _Tab.expediente),
                    ),
            ),
        ];
        final agenda = [
          if (p.hasAgenda)
            PatientAppointmentsSection(
              organizationId: _org,
              patientId: _pid,
              patientName: name,
              enrollmentActive: p.active,
              nextOnly: true,
              now: widget.now,
            ),
        ];
        final datos = _DataSections(record: record, editable: false);
        if (wide) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 5, child: _stack(clinical)),
              const SizedBox(width: 28),
              Expanded(flex: 4, child: _stack([...agenda, datos])),
            ],
          );
        }
        return _stack([...clinical.take(1), ...agenda, ...clinical.skip(1), datos]);
      case _Tab.expediente:
        return narrow(
          _stack([
            if (_notes.isEmpty)
              UiCard(
                child: UiEmptyState(
                  icon: Icons.description_outlined,
                  title: 'Sin notas todavía',
                  body: 'Las notas del expediente quedan aquí, con su historial de versiones.',
                  action: p.canWriteNotes
                      ? UiButton(
                          label: 'Nueva nota',
                          icon: Icons.note_add_outlined,
                          variant: UiButtonVariant.secondary,
                          onPressed: () => _newNote(record),
                        )
                      : null,
                ),
              )
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ClinicalNotesList(
                    notes: _notes,
                    organizationId: _org,
                    patientId: _pid,
                    patientName: name,
                    expandFirst: true,
                    canEdit: (n) => p.canWriteNotes && n.createdBy == p.scope?.userId,
                    onChanged: _loadClinical,
                  ),
                  if (_nextToken != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: UiButton(
                          label: 'Cargar más notas',
                          variant: UiButtonVariant.text,
                          size: UiButtonSize.sm,
                          onPressed: _moreNotes,
                        ),
                      ),
                    ),
                ],
              ),
          ]),
        );
      case _Tab.signos:
        return VitalsSection(
          organizationId: _org,
          patientId: _pid,
          enrollmentActive: p.active,
          patientName: p.record.patient.fullName,
        );
      case _Tab.citas:
        return narrow(
          PatientAppointmentsSection(
            organizationId: _org,
            patientId: _pid,
            patientName: name,
            enrollmentActive: p.active,
            now: widget.now,
          ),
        );
      case _Tab.tratamiento:
        return _TreatmentTab(
          initial: _treatment,
          onView: (v) => _treatment = v,
          prescriptions: (onCount) => PatientPrescriptionsSection(
            organizationId: _org,
            patientId: _pid,
            patientName: name,
            userId: p.scope?.userId ?? '',
            canIssue: p.canPrescribe,
            now: widget.now,
            onCount: onCount,
          ),
          referrals: (onCount) => PatientReferralsSection(
            organizationId: _org,
            patientId: _pid,
            patientName: name,
            userId: p.scope?.userId ?? '',
            canRequest: p.canWriteNotes,
            now: widget.now,
            onCount: onCount,
          ),
        );
      case _Tab.datos:
        return _DataSections(record: record, editable: true, columns: wide);
      case _Tab.accesos:
        return narrow(
          AuthorityAccessPanel(
            accesses: _view?.accesses ?? const [],
            // En una SOLO_PRACTICE el médico dueño resuelve su propia solicitud.
            ownUserId: p.soloPractice ? null : p.mine?.doctorUserId,
            organizationId: _org,
            patientId: _pid,
            onChanged: _loadClinical,
          ),
        );
    }
  }

  Widget _link(String label, VoidCallback onTap) => UiButton(
    label: label,
    variant: UiButtonVariant.text,
    size: UiButtonSize.sm,
    onPressed: onTap,
  );
}

Widget _stack(List<Widget> children) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  children: [
    for (final (i, c) in children.indexed) ...[if (i > 0) const SizedBox(height: 24), c],
  ],
);

class _NotFound extends StatelessWidget {
  const _NotFound({required this.failure, required this.onBack});

  final dynamic failure;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final canonical = (failure?.extra as Map?)?['canonicalPatientId'] as String?;
    return Center(
      child: Padding(
        padding: EdgeInsets.all(context.uiPagePad),
        child: UiEmptyState(
          icon: Icons.person_search_outlined,
          title: canonical != null ? 'Esta ficha se consolidó' : 'No se encontró el paciente',
          body: (failure?.message as String?) ?? 'Puede que ya no esté en esta clínica.',
          action: canonical != null
              ? UiButton(
                  label: 'Abrir la ficha consolidada',
                  onPressed: () => context.go('/patients/$canonical'),
                )
              : UiButton(
                  label: 'Volver a pacientes',
                  variant: UiButtonVariant.secondary,
                  onPressed: onBack,
                ),
        ),
      ),
    );
  }
}

/* ───────────── Encabezado ───────────── */

class _Action {
  const _Action(this.shortLabel, this.label, this.icon, this.onTap);

  /// En la tira del teléfono, donde caben 5.
  final String shortLabel;
  final String label;
  final IconData icon;
  final VoidCallback onTap;
}

class _Header extends StatelessWidget {
  const _Header({
    required this.record,
    required this.perms,
    required this.backLabel,
    required this.onBack,
    required this.actions,
  });

  final PatientRecord record;
  final _Perms perms;
  final String backLabel;
  final VoidCallback onBack;
  final List<_Action> actions;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final wide = context.uiWide;
    final pad = context.uiPagePad;
    final p = record.patient;
    final chips = Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        record.enrollment.isActive
            ? const UiStatusChip('Asociación activa', tone: UiTone.success)
            : const UiStatusChip('Asociación inactiva', tone: UiTone.warning),
        p.hasLinkedAccount
            ? const UiStatusChip('Usa la app', tone: UiTone.brand)
            : const UiStatusChip('Sin cuenta en la app'),
        if (perms.isDoctor) doctorAccessChip(perms.mine),
      ],
    );
    final back = wide
        ? Transform.translate(
            offset: const Offset(-6, 0),
            child: UiPressable(
              onTap: onBack,
              semanticLabel: backLabel,
              focusRadius: ui.shape.pillRadius,
              child: SizedBox(
                height: 34,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.chevron_left_rounded, size: 22, color: ui.colors.primary),
                    const SizedBox(width: 2),
                    Text(
                      backLabel,
                      style: ui.text.support.copyWith(
                        color: ui.colors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                ),
              ),
            ),
          )
        : Transform.translate(
            offset: const Offset(-10, 0),
            child: UiPressable(
              onTap: onBack,
              scale: 0.9,
              semanticLabel: '${MaterialLocalizations.of(context).backButtonTooltip}: $backLabel',
              focusRadius: BorderRadius.circular(22),
              child: SizedBox(
                width: 44,
                height: 44,
                child: Icon(Icons.arrow_back_rounded, size: 24, color: ui.colors.text),
              ),
            ),
          );
    final identity = [
      '${ageOf(p.birthDate)} años',
      if (p.document != null) '${p.document!.type} ${p.document!.number}',
    ].join(' · ');
    return Padding(
      padding: EdgeInsets.fromLTRB(pad, wide ? 10 : 4, pad, wide ? 20 : 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(alignment: Alignment.centerLeft, child: back),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              UiAvatar(name: p.fullName, size: wide ? 68 : 56),
              SizedBox(width: wide ? 18 : 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        p.fullName,
                        style: ui.text.screen.copyWith(fontSize: wide ? 26 : 21),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(identity, style: ui.text.support),
                    if (wide) ...[const SizedBox(height: 10), chips],
                  ],
                ),
              ),
            ],
          ),
          if (wide && actions.isNotEmpty) ...[
            const SizedBox(height: 16),
            Padding(
              // Alineadas con el nombre, en una sola fila; la principal al final.
              padding: const EdgeInsets.only(left: 68 + 18),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final (i, a) in [...actions.skip(1), actions.first].indexed)
                    UiButton(
                      label: a.label,
                      icon: a.icon,
                      size: UiButtonSize.sm,
                      variant: i == actions.length - 1
                          ? UiButtonVariant.primary
                          : UiButtonVariant.secondary,
                      onPressed: a.onTap,
                    ),
                ],
              ),
            ),
          ],
          if (!wide) ...[const SizedBox(height: 12), chips],
        ],
      ),
    );
  }
}

/// La tira de acciones del teléfono: icono y etiqueta corta; caben 5 en una fila.
class _ActionTiles extends StatelessWidget {
  const _ActionTiles({required this.actions, required this.primaryFirst});

  final List<_Action> actions;
  final bool primaryFirst;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    return Row(
      children: [
        for (final (i, a) in actions.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Builder(
              builder: (context) {
                final primary = primaryFirst && i == 0;
                return UiPressable(
                  onTap: a.onTap,
                  scale: 0.96,
                  semanticLabel: a.label,
                  focusRadius: BorderRadius.circular(18),
                  child: ExcludeSemantics(
                    child: Container(
                      height: 66,
                      decoration: BoxDecoration(
                        color: primary ? c.primary : c.surface,
                        borderRadius: BorderRadius.circular(18),
                        border: primary ? null : Border.all(color: c.border),
                        boxShadow: primary
                            ? [
                                BoxShadow(
                                  color: c.primary.withValues(alpha: 0.28),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                ),
                              ]
                            : null,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(a.icon, size: 21, color: primary ? c.onPrimary : c.primary),
                          const SizedBox(height: 6),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                a.shortLabel,
                                maxLines: 1,
                                textAlign: TextAlign.center,
                                style: ui.typography.strong(
                                  12,
                                  weight: FontWeight.w700,
                                  color: primary ? c.onPrimary : c.text,
                                  height: 1.1,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }
}

class _TabsDelegate extends SliverPersistentHeaderDelegate {
  _TabsDelegate({required this.tabs, required this.color});

  final Widget tabs;
  final Color color;

  @override
  double get minExtent => 48;

  @override
  double get maxExtent => 48;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => SizedBox(
    height: maxExtent,
    child: ColoredBox(
      color: color,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.end,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [tabs],
      ),
    ),
  );

  @override
  bool shouldRebuild(_TabsDelegate old) => true;
}

/* ───────────── Datos ───────────── */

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

// HU-011
Future<void> _editPatient(BuildContext context, PatientRecord record) async {
  final cubit = context.read<PatientRecordCubit>();
  final p = record.patient;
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
}

// HU-012
Future<void> _addGuardian(BuildContext context) async {
  final cubit = context.read<PatientRecordCubit>();
  final body = await GuardianFormDialog.show(context);
  if (body == null || !context.mounted) return;
  await _act(
    context,
    (repo) => cubit.repository.addGuardian(cubit.organizationId, cubit.patientId, body),
    ok: 'Representante agregado.',
  );
}

String? _phone(String? t) {
  if (t == null) return null;
  final m = RegExp(r'^\+52(\d{2})(\d{4})(\d{4})$').firstMatch(t);
  return m == null ? t : '+52 ${m[1]} ${m[2]} ${m[3]}';
}

/// Datos administrativos y representantes; con [editable], también la asociación, la
/// cuenta y los duplicados, cada uno con lo que el permiso deja hacer.
class _DataSections extends StatelessWidget {
  const _DataSections({required this.record, required this.editable, this.columns = false});

  final PatientRecord record;
  final bool editable;
  final bool columns;

  @override
  Widget build(BuildContext context) {
    final admin = _AdminSection(record: record, editable: editable);
    final rest = [
      _GuardiansSection(record: record, editable: editable),
      if (editable) _EnrollmentSection(record: record),
      if (editable) _AccountSection(record: record),
      if (editable && record.can(PatientCaps.manage)) _DuplicatesSection(record: record),
    ];
    if (columns) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: admin),
          const SizedBox(width: 28),
          Expanded(child: _stack(rest)),
        ],
      );
    }
    return _stack([admin, ...rest]);
  }
}

// HU-009a
class _AdminSection extends StatelessWidget {
  const _AdminSection({required this.record, required this.editable});

  final PatientRecord record;
  final bool editable;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final p = record.patient;
    final canEdit = editable && record.can(PatientCaps.write) && record.enrollment.isActive;
    UiStatusChip verified(bool v) => v
        ? const UiStatusChip('Verificado', tone: UiTone.success)
        : const UiStatusChip('Sin verificar', tone: UiTone.warning);
    return UiSection(
      title: 'Datos administrativos',
      bare: true,
      action: canEdit
          ? UiButton(
              label: 'Editar',
              icon: Icons.edit_outlined,
              variant: UiButtonVariant.text,
              size: UiButtonSize.sm,
              onPressed: () => _editPatient(context, record),
            )
          : null,
      child: UiCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            UiDataGrid(
              children: [
                UiDatum(label: 'Nacimiento', value: formatDate(p.birthDate)),
                UiDatum(label: 'Sexo', value: sexLabels[p.sex]),
                UiDatum(
                  label: 'Documento',
                  value: p.document == null ? null : '${p.document!.type} ${p.document!.number}',
                  wide: true,
                ),
                if (p.contactsVisible) ...[
                  UiDatum(
                    label: 'Teléfono',
                    value: _phone(p.phone),
                    extra: p.phone == null ? null : verified(p.phoneVerified),
                    wide: true,
                  ),
                  UiDatum(
                    label: 'Correo',
                    value: p.email,
                    extra: p.email == null ? null : verified(p.emailVerified),
                    wide: true,
                  ),
                  UiDatum(label: 'Dirección', value: p.address, wide: true),
                ] else
                  const UiDatum(
                    label: 'Contacto',
                    value: 'Lo ven recepción y administración',
                    wide: true,
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Container(height: 1, color: uiSubtleBorder(ui.colors)),
            const SizedBox(height: 12),
            Text(
              [
                'Ficha versión ${p.version}',
                if (record.enrollment.createdAt != null)
                  'en la clínica desde ${formatDate(record.enrollment.createdAt!.toLocal())}',
              ].join(' · '),
              style: ui.text.meta,
            ),
          ],
        ),
      ),
    );
  }
}

const _guardianStatus = {
  'PENDING': ('Pendiente', UiTone.warning),
  'ACTIVE': ('Activa', UiTone.success),
  'REVOKED': ('Revocada', UiTone.neutral),
  'EXPIRED': ('Vencida', UiTone.error),
};

// HU-012, HU-012a
class _GuardiansSection extends StatelessWidget {
  const _GuardiansSection({required this.record, required this.editable});

  final PatientRecord record;
  final bool editable;

  @override
  Widget build(BuildContext context) {
    final canWrite = editable && record.can(PatientCaps.write) && record.enrollment.isActive;
    return UiSection(
      title: 'Representantes',
      bare: record.guardians.isNotEmpty,
      action: canWrite
          ? UiButton(
              label: 'Agregar',
              icon: Icons.person_add_alt_outlined,
              variant: UiButtonVariant.text,
              size: UiButtonSize.sm,
              onPressed: () => _addGuardian(context),
            )
          : null,
      child: record.guardians.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: Text('Sin representantes.', style: context.ui.text.support),
            )
          : UiItemList(
              children: [
                for (final g in record.guardians)
                  _GuardianItem(guardian: g, canWrite: canWrite, editable: editable),
              ],
            ),
    );
  }
}

class _GuardianItem extends StatelessWidget {
  const _GuardianItem({required this.guardian, required this.canWrite, required this.editable});

  final Guardian guardian;
  final bool canWrite;
  final bool editable;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<PatientRecordCubit>();
    final g = guardian;
    final (label, tone) = _guardianStatus[g.status] ?? (g.status, UiTone.neutral);
    final granted = [
      for (final e in g.permissions.entries)
        if (e.value) (guardianPermissionLabels[e.key] ?? e.key).toLowerCase(),
    ];
    return UiListItem(
      leading: UiAvatar(name: g.guardianName, size: 36, tone: UiTone.info),
      title: g.guardianName,
      detail:
          '${relationTypeLabels[g.relationType] ?? g.relationType} · ${g.guardianEmail}'
          '${g.validUntil != null ? ' · hasta el ${formatDate(g.validUntil!)}' : ''}',
      meta: granted.isEmpty
          ? 'Sin permisos habilitados'
          : '${g.status == 'ACTIVE' ? 'Puede' : 'Al activarse podrá'}: ${granted.join(', ')}',
      trailing: UiStatusChip(label, tone: tone),
      footer: editable
          ? [
              UiButton(
                label: 'Historial',
                icon: Icons.history_rounded,
                variant: UiButtonVariant.text,
                size: UiButtonSize.sm,
                onPressed: () async {
                  final result = await cubit.repository.guardianHistory(
                    cubit.organizationId,
                    cubit.patientId,
                    g.guardianUserId,
                  );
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
                UiButton(
                  label: 'Ajustar',
                  icon: Icons.tune_rounded,
                  variant: UiButtonVariant.secondary,
                  size: UiButtonSize.sm,
                  onPressed: () async {
                    final body = await GuardianFormDialog.show(context, current: g);
                    if (body == null || !context.mounted) return;
                    await _act(
                      context,
                      (repo) => cubit.repository.updateGuardian(
                        cubit.organizationId,
                        cubit.patientId,
                        g.guardianUserId,
                        body,
                      ),
                      ok: 'Representación actualizada.',
                    );
                  },
                ),
            ]
          : const [],
    );
  }
}

// HU-011b
class _EnrollmentSection extends StatelessWidget {
  const _EnrollmentSection({required this.record});

  final PatientRecord record;

  @override
  Widget build(BuildContext context) {
    final e = record.enrollment;
    final cubit = context.read<PatientRecordCubit>();
    final since = e.createdAt != null ? ' desde el ${formatDate(e.createdAt!.toLocal())}' : '';
    return UiSection(
      title: 'Asociación con la clínica',
      bare: true,
      child: UiItemList(
        children: [
          UiListItem(
            title: e.isActive ? 'Activa$since' : 'Inactiva',
            detail: e.isActive
                ? 'El paciente puede agendar y recibir atención en esta clínica.'
                : 'Motivo: ${e.reason ?? 'sin motivo registrado'}',
            footer: record.can(PatientCaps.manage)
                ? [
                    UiButton(
                      label: e.isActive ? 'Desactivar asociación' : 'Reactivar asociación',
                      variant: UiButtonVariant.secondary,
                      size: UiButtonSize.sm,
                      onPressed: () async {
                        final reason = await askReason(
                          context,
                          title: e.isActive ? 'Desactivar asociación' : 'Reactivar asociación',
                          description: e.isActive
                              ? 'Sólo afecta a esta clínica. No borra historial; impide nuevas '
                                    'operaciones.'
                              : 'Reutiliza la misma asociación.',
                          confirm: e.isActive ? 'Desactivar' : 'Reactivar',
                          destructive: e.isActive,
                        );
                        if (reason == null || !context.mounted) return;
                        await _act(
                          context,
                          (repo) => cubit.repository.setEnrollmentStatus(
                            cubit.organizationId,
                            cubit.patientId,
                            e.isActive ? 'INACTIVE' : 'ACTIVE',
                            reason,
                          ),
                          ok: e.isActive ? 'Asociación desactivada.' : 'Asociación reactivada.',
                        );
                      },
                    ),
                  ]
                : const [],
          ),
        ],
      ),
    );
  }
}

// HU-008b
class _AccountSection extends StatelessWidget {
  const _AccountSection({required this.record});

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
          'no basta para reclamar un expediente.',
        ),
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
          padding: const EdgeInsets.symmetric(vertical: 8),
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
    return UiSection(
      title: 'Cuenta en la app',
      bare: true,
      child: UiItemList(
        children: [
          UiListItem(
            title: linked ? 'Vinculada' : 'Sin cuenta vinculada',
            detail: linked
                ? 'El paciente consulta su expediente y actualiza su contacto.'
                : 'Al vincularla, el paciente ve su expediente en la app.',
            footer: [
              if (canLink)
                UiButton(
                  label: 'Vincular cuenta',
                  variant: UiButtonVariant.secondary,
                  size: UiButtonSize.sm,
                  onPressed: () => _link(context),
                ),
              if (canUnlink)
                UiButton(
                  label: 'Desvincular',
                  variant: UiButtonVariant.text,
                  size: UiButtonSize.sm,
                  onPressed: () => _unlink(context),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// HU-008c
class _DuplicatesSection extends StatefulWidget {
  const _DuplicatesSection({required this.record});

  final PatientRecord record;

  @override
  State<_DuplicatesSection> createState() => _DuplicatesSectionState();
}

class _DuplicatesSectionState extends State<_DuplicatesSection> {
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
      description:
          '«${c.fullName}» quedará consolidada en «${widget.record.patient.fullName}». '
          'Se reasocian clínicas, representantes y cuenta. No se borra nada y no hay '
          'deshacer desde la app.',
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
    final ui = context.ui;
    final candidates = _candidates;
    return UiSection(
      title: 'Posibles duplicados',
      bare: candidates != null && candidates.isNotEmpty,
      action: UiButton(
        label: _loading ? 'Buscando…' : 'Buscar',
        icon: Icons.search_rounded,
        variant: UiButtonVariant.text,
        size: UiButtonSize.sm,
        loading: _loading,
        onPressed: _loading ? null : _find,
      ),
      child: candidates == null || candidates.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                candidates == null
                    ? 'Busca fichas parecidas. La consolidación nunca es automática.'
                    : 'No hay fichas parecidas.',
                style: ui.text.support,
              ),
            )
          : UiItemList(
              children: [
                for (final c in candidates)
                  UiListItem(
                    title: c.fullName,
                    detail:
                        '${formatDate(c.birthDate)} · '
                        '${c.reasons.map((r) => _reasons[r] ?? r).join(', ')}',
                    footer: [
                      UiButton(
                        label: 'Ver',
                        variant: UiButtonVariant.text,
                        size: UiButtonSize.sm,
                        onPressed: () => context.push('/patients/${c.patientId}'),
                      ),
                      UiButton(
                        label: 'Consolidar aquí',
                        variant: UiButtonVariant.secondary,
                        size: UiButtonSize.sm,
                        onPressed: () => _merge(c),
                      ),
                    ],
                  ),
              ],
            ),
    );
  }
}

enum _Treatment { prescriptions, referrals }

/// «Tratamiento»: recetas e interconsultas. En el teléfono, una lista a la vez con
/// segmentos que dicen cuántas hay, para que lo recién emitido o enviado quede a la vista;
/// en la ventana ancha, en dos columnas.
class _TreatmentTab extends StatefulWidget {
  const _TreatmentTab({
    required this.initial,
    required this.onView,
    required this.prescriptions,
    required this.referrals,
  });

  final _Treatment initial;
  final ValueChanged<_Treatment> onView;
  final Widget Function(ValueChanged<int> onCount) prescriptions;
  final Widget Function(ValueChanged<int> onCount) referrals;

  @override
  State<_TreatmentTab> createState() => _TreatmentTabState();
}

class _TreatmentTabState extends State<_TreatmentTab> {
  late _Treatment _view = widget.initial;
  int? _rx;
  int? _ic;

  void _count(void Function() set) {
    if (mounted) setState(set);
  }

  @override
  Widget build(BuildContext context) {
    final rx = widget.prescriptions((n) => _count(() => _rx = n));
    final ic = widget.referrals((n) => _count(() => _ic = n));
    if (context.uiWide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: rx),
          const SizedBox(width: 28),
          Expanded(child: ic),
        ],
      );
    }
    String label(String name, int? n) => n == null ? name : '$name · $n';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        UiSegmentedToggle<_Treatment>.raised(
          segments: [
            UiSegment(value: _Treatment.prescriptions, label: label('Recetas', _rx)),
            UiSegment(value: _Treatment.referrals, label: label('Interconsultas', _ic)),
          ],
          value: _view,
          onChanged: (v) {
            setState(() => _view = v);
            widget.onView(v);
          },
        ),
        const SizedBox(height: 20),
        // Las dos cargan desde el inicio para mostrar su cuenta; sólo se pinta una.
        Offstage(offstage: _view != _Treatment.prescriptions, child: rx),
        Offstage(offstage: _view != _Treatment.referrals, child: ic),
      ],
    );
  }
}
