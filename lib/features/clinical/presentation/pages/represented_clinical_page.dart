import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../notifications/presentation/components/notification_preferences_section.dart';
import '../../../panic/domain/panic_models.dart';
import '../../../panic/infrastructure/panic_repository.dart';
import '../../../panic/presentation/components/panic_section.dart';
import '../../../patients/domain/patient_models.dart';
import '../../../patients/infrastructure/patients_repository.dart';
import '../../../patients/presentation/components/represented_widgets.dart';
import '../../../payments/presentation/components/payment_widgets.dart'
    show startAppointmentPayment;
import '../../../prescriptions/presentation/components/subject_prescriptions_section.dart';
import '../../../scheduling/domain/scheduling_models.dart';
import '../../../scheduling/infrastructure/scheduling_repository.dart';
import '../../../scheduling/presentation/components/appointment_widgets.dart';
import '../../domain/clinical_models.dart';
import '../../infrastructure/clinical_repository.dart';
import '../components/subject_access_widgets.dart';
import '../components/subject_clinical_section.dart';
import '../components/vitals_widgets.dart';

/// Las pestañas de la página de un representado; cada una sale de un permiso.
enum RepresentedTab {
  citas('Citas'),
  notas('Notas'),
  signos('Signos'),
  recetas('Recetas'),
  acceso('Acceso'),
  ayuda('Ayuda');

  const RepresentedTab(this.label);

  final String label;

  static RepresentedTab? parse(String? name) =>
      RepresentedTab.values.where((t) => t.name == name).firstOrNull;
}

/// Ruta de la página de un representado, con la pestaña que toca (`?ver=ayuda`).
String representedPath(String patientId, [RepresentedTab? tab]) => Uri(
  path: '/profile/represented/$patientId',
  queryParameters: tab == null ? null : {'ver': tab.name},
).toString();

/// Las pestañas que ve el tutor, en orden, según lo que la clínica le permite.
List<RepresentedTab> representedTabs(Guardian g) => [
  if (guardianCan(g, 'viewAppointments') || guardianCan(g, 'manageAppointments'))
    RepresentedTab.citas,
  if (guardianCan(g, 'viewHistory')) ...[RepresentedTab.notas, RepresentedTab.signos],
  if (guardianCan(g, 'viewPrescriptions')) RepresentedTab.recetas,
  if (guardianCan(g, 'approveDoctorAccess')) RepresentedTab.acceso,
  if (guardianCan(g, 'raisePanicAlert') || guardianCan(g, 'receiveNotifications'))
    RepresentedTab.ayuda,
];

/// La página de un representado (HU-013, HU-019, HU-020, HU-041, HU-043): lo mismo que
/// «Mi expediente», con una pestaña por cada cosa que el tutor puede hacer. La API vuelve
/// a comprobar cada permiso en cada petición (AP-48). Si se abre sin la representación a
/// mano (desde el inicio o al recargar), la pide primero.
class RepresentedClinicalPage extends StatefulWidget {
  const RepresentedClinicalPage({
    super.key,
    required this.patientId,
    this.guardian,
    this.initialTab,
    this.now,
  });

  final String patientId;
  final Guardian? guardian;
  final RepresentedTab? initialTab;
  final DateTime? now;

  @override
  State<RepresentedClinicalPage> createState() => _RepresentedClinicalPageState();
}

class _RepresentedClinicalPageState extends State<RepresentedClinicalPage> {
  final _clinical = serviceLocator<ClinicalRepository>();
  Guardian? _guardian;
  String? _error;
  bool _missing = false;
  RepresentedTab? _tab;
  AppResult<List<DoctorAccess>>? _accesses;
  String? _granted;
  AppResult<SubjectAppointments>? _appointments;
  Map<String, String> _prices = const {};
  PanicAlert? _openAlert;

  String get _pid => widget.patientId;
  DateTime get _now => widget.now ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(RepresentedClinicalPage old) {
    super.didUpdateWidget(old);
    final g = _guardian;
    if (g != null && widget.initialTab != null && widget.initialTab != old.initialTab) {
      if (representedTabs(g).contains(widget.initialTab)) _tab = widget.initialTab;
    }
  }

  Future<void> _start() async {
    var g = widget.guardian;
    if (g == null) {
      final result = await serviceLocator<PatientsRepository>().represented();
      if (!mounted) return;
      switch (result) {
        case Success(value: final list):
          g = list.where((x) => x.patientId == _pid).firstOrNull;
          if (g == null) {
            setState(() => _missing = true);
            return;
          }
        case FailureResult(failure: final f):
          setState(() => _error = f.message);
          return;
      }
    }
    final tabs = representedTabs(g);
    setState(() {
      _guardian = g;
      _error = null;
      _tab = tabs.contains(widget.initialTab) ? widget.initialTab : tabs.firstOrNull;
    });
    await Future.wait([
      if (tabs.contains(RepresentedTab.acceso)) _loadAccesses(),
      if (tabs.contains(RepresentedTab.citas)) _loadAppointments(),
      if (tabs.contains(RepresentedTab.ayuda)) _loadPanic(),
    ]);
  }

  Future<void> _loadAccesses() async {
    final accesses = await _clinical.subjectAccesses(patientId: _pid);
    if (mounted) setState(() => _accesses = accesses);
  }

  Future<void> _loadAppointments() async {
    final result = await serviceLocator<SchedulingRepository>().subjectAppointments(
      patientId: _pid,
    );
    if (!mounted) return;
    setState(() => _appointments = result);
    if (result case Success(value: final page)) {
      final unpaid = [
        for (final a in page.appointments)
          if (a.status == 'PENDING_PAYMENT') (a, _pid),
      ];
      if (unpaid.isEmpty) return;
      final prices = await loadServicePrices(unpaid);
      if (mounted) setState(() => _prices = prices);
    }
  }

  Future<void> _loadPanic() async {
    final result = await serviceLocator<PanicRepository>().forSubject(patientId: _pid);
    if (!mounted) return;
    setState(() {
      _openAlert = switch (result) {
        Success(value: final s) =>
          s.alerts.where((a) => a.status == 'OPEN' || a.status == 'ACKNOWLEDGED').firstOrNull,
        FailureResult() => null,
      };
    });
  }

  List<DoctorAccess> get _pending => switch (_accesses) {
    Success(value: final list) => [
      for (final a in list)
        if (a.isPending) a,
    ],
    _ => const [],
  };

  String get _name => representedName(_guardian!);
  String get _first => firstNameOf(_guardian!.patientName);

  Future<void> _decide(DoctorAccess a) async {
    final granted = await decideSubjectAccess(context, a, patientId: _pid, patientName: _name);
    _granted = granted?.doctorUserId ?? _granted;
    await _loadAccesses();
  }

  Future<void> _revoke(DoctorAccess a) async {
    if (await revokeSubjectAccess(context, a, patientId: _pid, patientName: _name)) {
      await _loadAccesses();
    }
  }

  void _review() {
    final pending = _pending;
    setState(() => _tab = RepresentedTab.acceso);
    if (pending.length == 1) _decide(pending.first);
  }

  void _back() => context.canPop() ? context.pop() : context.go('/profile/represented');

  Future<void> _book() async {
    await context.push(Uri(path: '/citas/agendar', queryParameters: {'para': _pid}).toString());
    if (mounted) await _loadAppointments();
  }

  @override
  Widget build(BuildContext context) {
    final g = _guardian;
    if (g == null) return _placeholder();
    final ui = context.ui;
    final wide = context.uiWide;
    final pad = context.uiPagePad;
    final tabs = representedTabs(g);
    final pending = _pending;
    final orgs = switch (_appointments) {
      Success(value: final p) => p.organizations,
      _ => const <(String, String)>[],
    };
    final what = UiButton(
      label: 'Qué puedo hacer',
      icon: Icons.verified_user_outlined,
      variant: UiButtonVariant.secondary,
      size: UiButtonSize.sm,
      onPressed: () => showGuardianPermissions(context, g),
    );
    final tab = _tab;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: UiSubpageHeader(
            title: _name,
            subtitle: [
              relationTypeLabels[g.relationType] ?? g.relationType,
              if (orgs.length == 1 && orgs.first.$2.isNotEmpty) orgs.first.$2,
            ].join(' · '),
            backLabel: 'Quienes representas',
            onBack: _back,
            actions: [what],
            phoneAction: what,
          ),
        ),
        if (tabs.length > 1)
          SliverPersistentHeader(
            pinned: true,
            delegate: _TabsDelegate(
              color: ui.colors.background,
              tabs: UiTabs<RepresentedTab>(
                tabs: [
                  for (final t in tabs)
                    UiTabItem(
                      id: t,
                      label: t.label,
                      count: t == RepresentedTab.acceso && pending.isNotEmpty
                          ? pending.length
                          : null,
                    ),
                ],
                active: tab ?? tabs.first,
                onChanged: (t) {
                  // Al salir de Ayuda, el aviso de arriba refleja lo que se acaba de pedir.
                  if (_tab == RepresentedTab.ayuda) _loadPanic();
                  setState(() => _tab = t);
                },
              ),
            ),
          ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(pad, wide ? 24 : 18, pad, 40),
          sliver: SliverToBoxAdapter(
            child: Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: wide && tab != RepresentedTab.signos ? 760 : double.infinity,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (_openAlert != null && tab != RepresentedTab.ayuda) ...[
                      _AlertNotice(
                        alert: _openAlert!,
                        name: _first,
                        now: _now,
                        onView: () => setState(() => _tab = RepresentedTab.ayuda),
                      ),
                      const SizedBox(height: 16),
                    ],
                    if (pending.isNotEmpty && tab != RepresentedTab.acceso) ...[
                      SubjectAccessRequestNotice(
                        pending: pending,
                        patientName: _name,
                        onReview: _review,
                      ),
                      const SizedBox(height: 20),
                    ],
                    if (tab == null)
                      UiCard(
                        child: UiEmptyState(
                          icon: Icons.lock_outline_rounded,
                          title: 'Aún no puedes hacer nada por $_first',
                          body:
                              'La clínica de $_first decide qué puedes ver y hacer. Pídeselo en '
                              'recepción.',
                        ),
                      )
                    else
                      KeyedSubtree(key: ValueKey(tab), child: _content(tab, g)),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _placeholder() {
    final pad = context.uiPagePad;
    final Widget body;
    if (_missing) {
      body = UiCard(
        child: UiEmptyState(
          icon: Icons.person_off_outlined,
          title: 'Ya no representas a esta persona',
          body:
              'La relación terminó o la clínica la cambió. Si crees que es un error, pregunta '
              'en su clínica.',
          action: UiButton(
            label: 'Ver a quienes representas',
            variant: UiButtonVariant.soft,
            size: UiButtonSize.sm,
            onPressed: () => context.go('/profile/represented'),
          ),
        ),
      );
    } else if (_error != null) {
      body = UiNotice(
        tone: UiTone.error,
        icon: Icons.error_outline_rounded,
        title: 'No pudimos cargar esta página',
        body: _error,
        action: UiButton(
          label: 'Reintentar',
          variant: UiButtonVariant.secondary,
          size: UiButtonSize.sm,
          onPressed: () {
            setState(() => _error = null);
            _start();
          },
        ),
      );
    } else {
      body = const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        UiSubpageHeader(title: 'Representado', backLabel: 'Quienes representas', onBack: _back),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: pad),
          child: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: body),
          ),
        ),
      ],
    );
  }

  Widget _lead(String text, [Widget? action]) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        Expanded(child: Text(text, style: context.ui.text.meta)),
        if (action != null) ...[const SizedBox(width: 12), action],
      ],
    ),
  );

  Widget _content(RepresentedTab tab, Guardian g) => switch (tab) {
    RepresentedTab.citas => _appointmentsTab(g),
    RepresentedTab.notas => SubjectNotes(patientId: _pid, now: widget.now),
    RepresentedTab.signos => SubjectVitalsSection(
      patientId: _pid,
      canRecord: guardianCan(g, 'recordVitals'),
    ),
    RepresentedTab.recetas => SubjectPrescriptionsSection(patientId: _pid, now: widget.now),
    RepresentedTab.acceso => switch (_accesses) {
      null => const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      ),
      FailureResult(failure: final f) => UiNotice(
        tone: UiTone.error,
        icon: Icons.error_outline_rounded,
        title: 'No pudimos cargar los accesos',
        body: f.message,
        action: UiButton(
          label: 'Reintentar',
          variant: UiButtonVariant.secondary,
          size: UiButtonSize.sm,
          onPressed: () {
            setState(() => _accesses = null);
            _loadAccesses();
          },
        ),
      ),
      Success(value: final list) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SubjectAccessPanel(
            accesses: list,
            patientName: _name,
            highlight: _granted,
            onDecide: _decide,
            onRevoke: _revoke,
          ),
          const SizedBox(height: 16),
          Text(
            'Decides por $_first: el médico ve que lo resolvió su representante. Puedes '
            'quitar un acceso cuando quieras.',
            style: context.ui.text.meta,
          ),
        ],
      ),
    },
    RepresentedTab.ayuda => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (guardianCan(g, 'raisePanicAlert') || guardianCan(g, 'receiveNotifications'))
          PanicSection(patientId: _pid, now: widget.now),
        if (guardianCan(g, 'receiveNotifications')) ...[
          const SizedBox(height: 24),
          NotificationPreferencesSection.represented(patientId: _pid, patientName: _name),
        ],
      ],
    ),
  };

  Widget _appointmentsTab(Guardian g) {
    final manage = guardianCan(g, 'manageAppointments');
    final lead = _lead(
      manage
          ? 'Las próximas. Las pasadas están en Citas.'
          : 'Puedes verlas; para agendar o cambiar, pide el permiso a su clínica.',
      manage
          ? UiButton(
              label: 'Agendar',
              icon: Icons.edit_calendar_outlined,
              size: UiButtonSize.sm,
              onPressed: _book,
            )
          : null,
    );
    final Widget body = switch (_appointments) {
      null => const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      ),
      FailureResult(failure: final f) => UiNotice(
        tone: UiTone.error,
        icon: Icons.error_outline_rounded,
        title: 'No pudimos cargar sus citas',
        body: f.message,
        action: UiButton(
          label: 'Reintentar',
          variant: UiButtonVariant.secondary,
          size: UiButtonSize.sm,
          onPressed: () {
            setState(() => _appointments = null);
            _loadAppointments();
          },
        ),
      ),
      Success(value: final page) when page.appointments.isEmpty => UiCard(
        child: UiEmptyState(icon: Icons.event_outlined, title: '$_first no tiene citas próximas'),
      ),
      Success(value: final page) => UiCard(
        padding: EdgeInsets.zero,
        clip: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, a) in page.appointments.indexed) ...[
              if (i > 0) Container(height: 1, color: uiSubtleBorder(context.ui.colors)),
              AppointmentRow(
                appointment: a,
                forOther: true,
                showOrganization: page.organizations.length > 1,
                action: manage && a.status == 'PENDING_PAYMENT'
                    ? UiButton(
                        label: payLabel(_prices[a.appointmentId]),
                        icon: Icons.credit_card_rounded,
                        size: UiButtonSize.sm,
                        onPressed: () => startAppointmentPayment(context, a, patientId: _pid),
                      )
                    : null,
                onTap: () async {
                  await context.push(
                    subjectAppointmentPath(a.appointmentId, patientId: _pid),
                    extra: SubjectAppointmentArgs(
                      appointment: a,
                      patientId: _pid,
                      patientName: _name,
                      canManage: manage,
                      price: _prices[a.appointmentId],
                    ),
                  );
                  if (mounted) await _loadAppointments();
                },
              ),
            ],
          ],
        ),
      ),
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [lead, body]);
  }
}

/// Una alerta abierta del representado, arriba de las otras pestañas.
class _AlertNotice extends StatelessWidget {
  const _AlertNotice({
    required this.alert,
    required this.name,
    required this.now,
    required this.onView,
  });

  final PanicAlert alert;
  final String name;
  final DateTime now;
  final VoidCallback onView;

  @override
  Widget build(BuildContext context) {
    final a = alert;
    final org = a.organizationName.isEmpty ? 'su clínica' : a.organizationName;
    return UiNotice(
      tone: UiTone.error,
      icon: LucideIcons.siren,
      title: a.byGuardian
          ? 'Se pidió ayuda por $name ${panicAt(a.createdAt, now)}'
          : '$name pidió ayuda ${panicAt(a.createdAt, now)}',
      body: a.status == 'OPEN'
          ? 'Sigue abierta en $org; nadie la ha visto aún.'
          : '${a.acknowledgedByName ?? 'El personal'} ya la vio, en $org.',
      action: UiButton(
        label: 'Ver',
        variant: UiButtonVariant.secondary,
        size: UiButtonSize.sm,
        onPressed: onView,
      ),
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
