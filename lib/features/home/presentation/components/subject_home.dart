import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;

import '../../../../app/di/service_locator.dart';
import '../../../../core/domain/entities/paginated_list.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../clinical/infrastructure/clinical_repository.dart';
import '../../../clinical/presentation/pages/represented_clinical_page.dart'
    show RepresentedTab, representedPath;
import '../../../panic/domain/panic_models.dart';
import '../../../panic/infrastructure/panic_repository.dart';
import '../../../panic/presentation/components/panic_section.dart';
import '../../../patients/domain/patient_models.dart' show Guardian, relationTypeLabels;
import '../../../patients/infrastructure/patients_repository.dart';
import '../../../patients/presentation/components/represented_widgets.dart';
import '../../../patients/domain/directory_models.dart';
import '../../../patients/infrastructure/directory_repository.dart';
import '../../../patients/presentation/pages/my_patient_page.dart' show RecordTab, myRecordPath;
import '../../../scheduling/domain/scheduling_models.dart';
import '../../../scheduling/infrastructure/scheduling_repository.dart';
import '../../../scheduling/presentation/components/appointment_widgets.dart'
    show AppointmentDateBlock, AppointmentRow, SubjectAppointmentArgs, subjectAppointmentPath;
import '../../../telemedicine/infrastructure/telemedicine_repository.dart';
import '../../../telemedicine/presentation/components/video_room_widgets.dart'
    show isJoinableVideo, joinVideoRoom;
import 'staff_home.dart' show homeDateLabel, homeFirstNames;

const _monthsShort = [
  'ene',
  'feb',
  'mar',
  'abr',
  'may',
  'jun',
  'jul',
  'ago',
  'sep',
  'oct',
  'nov',
  'dic',
];

/// «27 nov».
String shortDate(DateTime d) => '${d.day} ${_monthsShort[d.month - 1]}';

/// Lo que el inicio del paciente necesita del servidor.
class SubjectHomeData {
  const SubjectHomeData({
    this.mine,
    this.represented = const [],
    this.requests = const [],
    this.guardians = const [],
    this.panics = const {},
    this.pendingAccesses = const {},
  });

  /// Su propio expediente; `null` si ninguna clínica lo atiende todavía.
  final SubjectAppointments? mine;

  /// Las citas de quienes representa y puede ver.
  final List<RepresentedAppointments> represented;

  /// Sus solicitudes de alta (para decir cuáles siguen en revisión).
  final List<PatientJoinRequest> requests;

  /// A quiénes representa, con lo que puede hacer por cada uno.
  final List<Guardian> guardians;

  /// El pánico de cada representado que puede activar o ver, por patientId.
  final Map<String, SubjectPanic> panics;

  /// Cuántos médicos esperan que decida el acceso al expediente, por patientId.
  final Map<String, int> pendingAccesses;

  List<PatientJoinRequest> get pending => requests.where((r) => r.isPending).toList();

  SubjectHomeData copyWith({
    Map<String, SubjectPanic>? panics,
    Map<String, int>? pendingAccesses,
  }) => SubjectHomeData(
    mine: mine,
    represented: represented,
    requests: requests,
    guardians: guardians,
    panics: panics ?? this.panics,
    pendingAccesses: pendingAccesses ?? this.pendingAccesses,
  );

  /// Sólo representa: no tiene expediente propio.
  bool get onlyGuardian => mine == null && (guardians.isNotEmpty || represented.isNotEmpty);

  /// La alerta abierta (enviada o vista) de un representado, si la hay.
  PanicAlert? openAlert(String patientId) => panics[patientId]?.alerts
      .where((a) => a.status == 'OPEN' || a.status == 'ACKNOWLEDGED')
      .firstOrNull;
}

Future<SubjectHomeData> loadSubjectHome() async {
  final scheduling = serviceLocator<SchedulingRepository>();
  final directory = serviceLocator<DirectoryRepository>();
  final results = await Future.wait<Object>([
    scheduling.subjectAppointments(),
    scheduling.guardianAgenda(),
    directory.listMyJoinRequests(),
    serviceLocator<PatientsRepository>().represented(),
  ]);
  return SubjectHomeData(
    mine: switch (results[0]) {
      Success(value: final SubjectAppointments v) => v,
      _ => null,
    },
    represented: switch (results[1]) {
      Success(value: final List<RepresentedAppointments> v) => v,
      _ => const [],
    },
    requests: switch (results[2]) {
      Success(value: final PaginatedList<PatientJoinRequest> v) => v.items,
      _ => const [],
    },
    guardians: switch (results[3]) {
      Success(value: final List<Guardian> v) => v,
      _ => const <Guardian>[],
    },
  );
}

/// Lo que espera algo de cada representado: una alerta abierta, un médico por decidir.
/// Se carga después del inicio, para no hacerlo esperar.
Future<SubjectHomeData> loadGuardianExtras(SubjectHomeData data) async {
  final guardians = data.guardians;
  final panicIds = [
    for (final g in guardians)
      if (guardianCan(g, 'raisePanicAlert') || guardianCan(g, 'receiveNotifications')) g.patientId,
  ];
  final accessIds = [
    for (final g in guardians)
      if (guardianCan(g, 'approveDoctorAccess')) g.patientId,
  ];
  if (panicIds.isEmpty && accessIds.isEmpty) return data;
  final panicRepo = serviceLocator<PanicRepository>();
  final clinical = serviceLocator<ClinicalRepository>();
  final (panics, accesses) = await (
    Future.wait([for (final id in panicIds) panicRepo.forSubject(patientId: id)]),
    Future.wait([for (final id in accessIds) clinical.subjectAccesses(patientId: id)]),
  ).wait;
  return data.copyWith(
    panics: {
      for (final (i, id) in panicIds.indexed)
        if (panics[i] case Success(value: final p)) id: p,
    },
    pendingAccesses: {
      for (final (i, id) in accessIds.indexed)
        if (accesses[i] case Success(value: final list)) id: list.where((a) => a.isPending).length,
    },
  );
}

/// Inicio del paciente y del tutor (propuesta P06, aprobada el 13-dic).
///
/// No tienen membresía: su vínculo con una clínica es la asociación del expediente. El
/// inicio responde «¿qué sigue?»: pedir ayuda (arriba y aparte), su próxima cita, su
/// expediente, a quién representa y sus clínicas. Sin clínica todavía, los tres pasos
/// para llegar a una (o cómo va la solicitud que ya envió).
class SubjectHome extends StatefulWidget {
  const SubjectHome({
    super.key,
    this.load = loadSubjectHome,
    this.loadExtras = loadGuardianExtras,
    this.now = DateTime.now,
  });

  final Future<SubjectHomeData> Function() load;

  /// Lo que espera algo de cada representado; llega después de lo demás.
  final Future<SubjectHomeData> Function(SubjectHomeData) loadExtras;
  final DateTime Function() now;

  @override
  State<SubjectHome> createState() => _SubjectHomeState();
}

class _SubjectHomeState extends State<SubjectHome> {
  SubjectHomeData? _data;
  int _round = 0;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    final round = ++_round;
    final data = await widget.load();
    if (!mounted || round != _round) return;
    setState(() => _data = data);
    final full = await widget.loadExtras(data);
    if (mounted && round == _round && !identical(full, data)) setState(() => _data = full);
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (data == null) return const Center(child: CircularProgressIndicator());
    return RefreshIndicator(
      onRefresh: _reload,
      child: data.mine == null && data.represented.isEmpty && data.guardians.isEmpty
          ? _NoClinic(data: data, now: widget.now())
          : _Home(data: data, now: widget.now(), onChanged: _reload),
    );
  }
}

String _accountName(BuildContext context) {
  final auth = context.read<AuthCubit>().state;
  return auth is Authenticated ? auth.profile.fullName ?? '' : '';
}

class _Greeting extends StatelessWidget {
  const _Greeting({required this.name, required this.subtitle, required this.now});

  final String name;
  final String subtitle;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final text = context.ui.text;
    final wide = context.uiWide;
    final first = homeFirstNames(name);
    return Padding(
      padding: EdgeInsets.fromLTRB(context.uiPagePad, wide ? 18 : 10, context.uiPagePad, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(homeDateLabel(now), style: text.meta),
          const SizedBox(height: 4),
          Text(
            first.isEmpty ? 'Hola' : 'Hola, $first',
            style: text.screen.copyWith(fontSize: wide ? 28 : 24),
          ),
          const SizedBox(height: 4),
          Text(subtitle, style: text.support),
        ],
      ),
    );
  }
}

/* ───────────── Con clínica ───────────── */

class _Home extends StatelessWidget {
  const _Home({required this.data, required this.now, required this.onChanged});

  final SubjectHomeData data;
  final DateTime now;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) {
    final mine = data.mine;
    final wide = context.uiWide;
    final pad = context.uiPagePad;
    final orgs = mine?.organizations ?? const <(String, String)>[];
    final orgNames = orgs.map((o) => o.$2.isNotEmpty ? o.$2 : o.$1).join(', ');
    final next = mine?.appointments.where((a) => a.isOpen).firstOrNull;
    final guardianOnly = data.onlyGuardian;
    final count = data.guardians.isNotEmpty ? data.guardians.length : data.represented.length;

    final help = mine != null
        ? const PanicSection(compact: true)
        : _GuardianHelp(data: data, now: now, onChanged: onChanged);
    final appointment = mine != null
        ? _NextAppointment(appointment: next, now: now)
        : data.represented.isEmpty
        ? null
        : _GuardianAppointments(data: data, now: now);
    final record = mine == null ? null : const _Record();
    final represented = data.guardians.isEmpty && data.represented.isEmpty
        ? null
        : _Represented(data: data, now: now);
    final clinics = guardianOnly && data.pending.isEmpty
        ? null
        : _Clinics(organizations: orgs, pending: data.pending);
    final note = guardianOnly && wide ? const _GuardianNote() : null;

    List<Widget> spaced(List<Widget?> items, double gap) => [
      for (final w in items.whereType<Widget>()) ...[w, SizedBox(height: gap)],
    ];

    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        _Greeting(
          name: mine?.patientName.isNotEmpty == true ? mine!.patientName : _accountName(context),
          subtitle: orgNames.isNotEmpty
              ? 'Te atienden en $orgNames'
              : count == 1
              ? 'Representas a una persona.'
              : 'Representas a $count personas.',
          now: now,
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(pad, wide ? 22 : 16, pad, 0),
          child: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: spaced([appointment, record, represented], 28),
                      ),
                    ),
                    const SizedBox(width: 28),
                    SizedBox(
                      width: 360,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: spaced([help, clinics, note], 28),
                      ),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: spaced([help, appointment, record, represented, clinics], 24),
                ),
        ),
      ],
    );
  }
}

/* ───────────── Tutor ───────────── */

/// «Lo que puedes hacer lo decide su clínica», al lado en la ventana ancha.
class _GuardianNote extends StatelessWidget {
  const _GuardianNote();

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return UiCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const UiIconBox(icon: Icons.info_outline_rounded, tone: UiTone.info, size: 36),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Lo que puedes hacer por cada persona lo decide su clínica. Si te falta algo, '
              'pídeselo a la clínica.',
              style: ui.text.support.copyWith(color: uiBodyText(ui.colors)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Pedir ayuda por alguien, arriba. Si hay una alerta abierta de un representado, dice
/// cómo va y lleva a su página.
class _GuardianHelp extends StatefulWidget {
  const _GuardianHelp({required this.data, required this.now, required this.onChanged});

  final SubjectHomeData data;
  final DateTime now;
  final Future<void> Function() onChanged;

  @override
  State<_GuardianHelp> createState() => _GuardianHelpState();
}

class _GuardianHelpState extends State<_GuardianHelp> {
  bool _sending = false;

  List<Guardian> get _canRaise => [
    for (final g in widget.data.guardians)
      if (guardianCan(g, 'raisePanicAlert')) g,
  ];

  Future<void> _raise() async {
    final people = _canRaise;
    if (people.isEmpty) return;
    var id = people.first.patientId;
    if (people.length > 1) {
      final picked = await pickPerson(
        context,
        title: '¿Por quién pides ayuda?',
        subtitle: 'Avisamos al personal de su clínica.',
        people: [
          for (final g in people)
            (
              id: g.patientId,
              name: representedName(g),
              detail: relationTypeLabels[g.relationType] ?? '',
              reason: null,
            ),
        ],
        footnote: 'Sólo aparecen las personas por las que puedes pedir ayuda.',
      );
      if (picked == null || picked.id == null || !mounted) return;
      id = picked.id!;
    }
    var subject = widget.data.panics[id];
    if (subject == null) {
      final result = await serviceLocator<PanicRepository>().forSubject(patientId: id);
      if (!mounted) return;
      if (result case Success(value: final s)) subject = s;
    }
    if (subject == null || !mounted) return;
    if (subject.organizations.isEmpty) {
      showUiToast(
        context,
        'Aún no hay una clínica a la cual avisar',
        subtitle: 'Si es grave, llama al 911.',
        icon: Icons.info_outline_rounded,
        tone: UiTone.warning,
      );
      return;
    }
    final sent = await raisePanicAlert(
      context,
      subject: subject,
      patientId: id,
      now: widget.now,
      onSending: () => setState(() => _sending = true),
      onAnswered: () {
        if (mounted) setState(() => _sending = false);
      },
    );
    if (sent) await widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final data = widget.data;
    final now = widget.now;
    final open = [
      for (final g in data.guardians)
        if (data.openAlert(g.patientId) case final a?) (g, a),
    ];
    final canRaise = _canRaise.isNotEmpty;
    if (open.isEmpty && !canRaise) return const SizedBox.shrink();

    final (Guardian, PanicAlert)? first = open.firstOrNull;
    final String title;
    final String text;
    if (first != null) {
      final (g, a) = first;
      final name = firstNameOf(g.patientName);
      final org = a.organizationName.isEmpty ? 'su clínica' : a.organizationName;
      title = a.byGuardian ? 'Se pidió ayuda por $name' : '$name pidió ayuda';
      text = '${panicDay(a.createdAt, now)}, en $org.';
    } else {
      title = '¿Alguien necesita ayuda?';
      text = 'Avisamos a su clínica. Si es grave, llama al 911.';
    }
    final raise = UiButton(
      label: 'Pedir ayuda',
      variant: UiButtonVariant.danger,
      size: UiButtonSize.sm,
      loading: _sending,
      onPressed: _sending ? null : _raise,
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
      decoration: BoxDecoration(
        color: UiTone.error.container(c),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: c.surface,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(LucideIcons.siren, size: 20, color: c.danger),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: ui.text.item.copyWith(fontSize: 15)),
                    Text(
                      text,
                      style: ui.text.support.copyWith(fontSize: 12.5, color: uiBodyText(c)),
                    ),
                  ],
                ),
              ),
              if (first == null) ...[const SizedBox(width: 10), raise],
            ],
          ),
          if (first != null)
            Padding(
              padding: const EdgeInsets.only(top: 12, left: 52),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      UiStatusChip(
                        subjectPanicStatus[first.$2.status] ?? first.$2.status,
                        tone: subjectPanicTone(first.$2.status),
                        dot: true,
                      ),
                      Text(
                        first.$2.status == 'OPEN'
                            ? 'Nadie la ha visto aún'
                            : 'La vio ${first.$2.acknowledgedByName ?? 'el personal'}',
                        style: ui.text.meta,
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      UiButton(
                        label: 'Ver',
                        variant: UiButtonVariant.secondary,
                        size: UiButtonSize.sm,
                        onPressed: () => context.push(
                          representedPath(first.$1.patientId, RepresentedTab.ayuda),
                          extra: first.$1,
                        ),
                      ),
                      if (canRaise) raise,
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Las próximas citas de quienes representa, en una lista; cada una dice para quién.
class _GuardianAppointments extends StatelessWidget {
  const _GuardianAppointments({required this.data, required this.now});

  final SubjectHomeData data;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final entries = [
      for (final g in data.represented)
        for (final a in g.appointments)
          if (a.isOpen) (g, a),
    ]..sort((x, y) => '${x.$2.date} ${x.$2.time}'.compareTo('${y.$2.date} ${y.$2.time}'));
    final without = [
      for (final g in data.represented)
        if (!g.appointments.any((a) => a.isOpen))
          g.patientName.isNotEmpty ? g.patientName : 'Representado',
    ];
    final shown = entries.take(2).toList();
    final line = without.isEmpty || shown.isEmpty
        ? null
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(Icons.event_outlined, size: 16, color: ui.colors.textSecondary),
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(withoutAppointmentsText(without), style: ui.text.meta)),
            ],
          );
    return UiSection(
      title: 'Próximas citas',
      bare: true,
      action: UiButton(
        label: 'Ver todas',
        variant: UiButtonVariant.text,
        size: UiButtonSize.sm,
        onPressed: () => context.go('/citas'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (shown.isEmpty)
            const UiCard(
              padding: EdgeInsets.zero,
              child: UiListItem(
                leading: UiIconBox(icon: Icons.event_outlined, tone: UiTone.neutral, size: 36),
                title: 'Nadie tiene citas próximas',
              ),
            )
          else
            UiCard(
              padding: EdgeInsets.zero,
              clip: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, (g, a)) in shown.indexed) ...[
                    if (i > 0) Container(height: 1, color: uiSubtleBorder(ui.colors)),
                    AppointmentRow(
                      appointment: a,
                      forOther: true,
                      forName: firstNameOf(g.patientName),
                      onTap: () => context.push(
                        subjectAppointmentPath(a.appointmentId, patientId: g.patientId),
                        extra: SubjectAppointmentArgs(
                          appointment: a,
                          patientId: g.patientId,
                          patientName: g.patientName,
                          canManage: g.canManage,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          if (line != null) ...[const SizedBox(height: 12), line],
        ],
      ),
    );
  }
}

class _NextAppointment extends StatelessWidget {
  const _NextAppointment({required this.appointment, required this.now});

  final Appointment? appointment;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final a = appointment;
    if (a == null) {
      return UiSection(
        title: 'Tu próxima cita',
        child: UiListItem(
          leading: const UiIconBox(icon: Icons.event_outlined, tone: UiTone.neutral),
          title: 'No tienes citas próximas',
          detail: 'Agenda con tu médico cuando lo necesites.',
          footer: [
            UiButton(
              label: 'Agendar cita',
              icon: Icons.event_available_outlined,
              variant: UiButtonVariant.soft,
              size: UiButtonSize.sm,
              onPressed: () => context.push('/citas/agendar'),
            ),
          ],
        ),
      );
    }
    final day = DateTime.tryParse(a.date);
    final today = day != null && DateUtils.isSameDay(day, now);
    final status = appointmentStatusInfo[a.status] ?? (a.status, UiTone.neutral);
    final org = a.organizationName ?? '';
    return UiSection(
      title: 'Tu próxima cita',
      action: UiButton(
        label: 'Mis citas',
        variant: UiButtonVariant.text,
        size: UiButtonSize.sm,
        onPressed: () => context.go('/citas'),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppointmentDateBlock(date: a.date),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${today ? 'Hoy, ' : ''}${a.time} · ${a.serviceName}',
                        style: ui.text.item.copyWith(fontSize: 16),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        [a.doctorLabel, if (org.isNotEmpty) org].join(' · '),
                        style: ui.text.support,
                      ),
                      const SizedBox(height: 6),
                      UiStatusChip(status.$1, tone: status.$2, dot: true),
                    ],
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(top: 14, left: 68),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (isJoinableVideo(a) && today)
                    UiButton(
                      label: 'Entrar a la sala',
                      icon: Icons.videocam_outlined,
                      size: UiButtonSize.sm,
                      onPressed: () => joinVideoRoom(
                        context,
                        serviceLocator<TelemedicineRepository>().joinAsSubject(a.appointmentId),
                      ),
                    ),
                  UiButton(
                    label: 'Ver cita',
                    variant: UiButtonVariant.secondary,
                    size: UiButtonSize.sm,
                    onPressed: () => context.push(
                      subjectAppointmentPath(a.appointmentId),
                      extra: SubjectAppointmentArgs(appointment: a),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Lo del expediente que la barra no tiene. Todo lleva a «Mi expediente».
class _Record extends StatelessWidget {
  const _Record();

  @override
  Widget build(BuildContext context) {
    void open([RecordTab? tab]) => context.push(myRecordPath(tab));
    const rows = [
      (
        Icons.assignment_outlined,
        'Notas de consulta',
        'Lo que anota tu médico en cada consulta',
        RecordTab.notas,
      ),
      (
        Icons.monitor_heart_outlined,
        'Signos vitales',
        'Presión, peso y otras tomas',
        RecordTab.signos,
      ),
      (
        Icons.medication_outlined,
        'Recetas',
        'Las que te emitieron y su vigencia',
        RecordTab.recetas,
      ),
      (
        Icons.verified_user_outlined,
        'Quién puede verlo',
        'Médicos con acceso a tu expediente',
        RecordTab.acceso,
      ),
    ];
    return UiSection(
      title: 'Tu expediente',
      action: UiButton(
        label: 'Abrir',
        variant: UiButtonVariant.text,
        size: UiButtonSize.sm,
        onPressed: () => open(),
      ),
      child: Column(
        children: [
          for (final (i, (icon, title, detail, tab)) in rows.indexed) ...[
            if (i > 0) Container(height: 1, color: uiSubtleBorder(context.ui.colors)),
            UiListItem(
              leading: UiIconBox(icon: icon, tone: UiTone.neutral, size: 36),
              title: title,
              detail: detail,
              chevron: true,
              onTap: () => open(tab),
            ),
          ],
        ],
      ),
    );
  }
}

/// Quienes representa: su próxima cita y, a la derecha, lo que espera algo (una alerta
/// abierta, un médico por decidir). Cada fila abre la página de la persona.
class _Represented extends StatelessWidget {
  const _Represented({required this.data, required this.now});

  final SubjectHomeData data;
  final DateTime now;

  String _next(Appointment a) {
    final day = DateTime.tryParse(a.date);
    if (day != null && DateUtils.isSameDay(day, now)) return '${a.serviceName} hoy, ${a.time}';
    return 'Cita el ${formatDay(a.date, weekday: false)}, ${a.time}';
  }

  @override
  Widget build(BuildContext context) {
    final groups = {for (final r in data.represented) r.patientId: r};
    // Sin la lista de representaciones (falló), al menos los que tienen citas.
    final people = data.guardians.isNotEmpty
        ? [for (final g in data.guardians) (g.patientId, representedName(g), g)]
        : [
            for (final r in data.represented)
              (r.patientId, r.patientName.isNotEmpty ? r.patientName : 'Representado', null),
          ];
    return UiSection(
      title: data.mine == null ? 'Quienes representas' : 'Personas que representas',
      child: Column(
        children: [
          for (final (i, (id, name, g)) in people.indexed) ...[
            if (i > 0) Container(height: 1, color: uiSubtleBorder(context.ui.colors)),
            _personRow(context, id, name, g, groups[id]),
          ],
        ],
      ),
    );
  }

  Widget _personRow(
    BuildContext context,
    String id,
    String name,
    Guardian? g,
    RepresentedAppointments? group,
  ) {
    final alert = data.openAlert(id);
    final pending = data.pendingAccesses[id] ?? 0;
    final next = group?.appointments.where((a) => a.isOpen).firstOrNull;
    final detail = next != null
        ? _next(next)
        : group != null
        ? 'Sin citas próximas'
        : g != null
        ? guardianSentence(g)
        : null;
    final Widget? trailing = alert != null
        ? UiStatusChip(
            alert.byGuardian ? 'Alerta abierta' : 'Pidió ayuda',
            tone: UiTone.error,
            dot: true,
          )
        : pending > 0
        ? UiStatusChip('$pending por decidir', tone: UiTone.warning, dot: true)
        : null;
    final tab = alert != null
        ? RepresentedTab.ayuda
        : pending > 0
        ? RepresentedTab.acceso
        : null;
    return UiListItem(
      leading: UiAvatar(name: name),
      title: name,
      detail: detail,
      meta: g == null ? null : relationTypeLabels[g.relationType],
      trailing: trailing,
      chevron: true,
      onTap: () => context.push(representedPath(id, tab), extra: g),
    );
  }
}

class _Clinics extends StatelessWidget {
  const _Clinics({required this.organizations, required this.pending});

  final List<(String, String)> organizations;
  final List<PatientJoinRequest> pending;

  @override
  Widget build(BuildContext context) {
    final divider = Container(height: 1, color: uiSubtleBorder(context.ui.colors));
    final rows = <Widget>[
      for (final (id, name) in organizations)
        UiListItem(
          leading: const UiIconBox(icon: Icons.apartment_rounded, size: 36),
          title: name.isNotEmpty ? name : id,
        ),
      for (final r in pending)
        UiListItem(
          leading: const UiIconBox(icon: Icons.apartment_rounded, tone: UiTone.neutral, size: 36),
          title: r.displayOrganizationName,
          detail: r.createdAt == null
              ? 'Solicitud enviada'
              : 'Solicitud enviada el ${shortDate(r.createdAt!.toLocal())}',
          trailing: const UiStatusChip('En revisión', tone: UiTone.warning, dot: true),
          onTap: () => context.go('/directorio?tab=mis'),
        ),
    ];
    return UiSection(
      title: 'Tus clínicas',
      action: UiButton(
        label: 'Buscar otra',
        variant: UiButtonVariant.text,
        size: UiButtonSize.sm,
        onPressed: () => context.go('/directorio'),
      ),
      child: rows.isEmpty
          ? const UiListItem(
              leading: UiIconBox(icon: Icons.apartment_rounded, tone: UiTone.neutral, size: 36),
              title: 'Aún no te atiende ninguna clínica',
            )
          : Column(
              children: [
                for (final (i, w) in rows.indexed) ...[if (i > 0) divider, w],
              ],
            ),
    );
  }
}

/* ───────────── Sin clínica ───────────── */

class _NoClinic extends StatelessWidget {
  const _NoClinic({required this.data, required this.now});

  final SubjectHomeData data;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final wide = context.uiWide;
    final pad = context.uiPagePad;
    final pending = data.pending;
    final sent = pending.isNotEmpty;
    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        _Greeting(name: _accountName(context), subtitle: 'Tu cuenta está lista.', now: now),
        Padding(
          padding: EdgeInsets.fromLTRB(pad, wide ? 22 : 16, pad, 0),
          child: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  UiCard(
                    padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          sent ? 'Tu solicitud va en camino' : 'Para empezar, únete a tu clínica',
                          style: ui.text.section,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          sent
                              ? 'Te avisamos por correo cuando la clínica responda.'
                              : 'Con eso podrás pedir citas y ver tu expediente.',
                          style: ui.text.support,
                        ),
                        const SizedBox(height: 16),
                        _Step(
                          n: 1,
                          title: 'Busca tu clínica',
                          body: 'Por nombre o ciudad, en el directorio.',
                          done: sent,
                        ),
                        const SizedBox(height: 14),
                        _Step(
                          n: 2,
                          title: 'Envía tu solicitud',
                          body: 'Tu nombre y fecha de nacimiento; lo demás es opcional.',
                          done: sent,
                          current: !sent,
                        ),
                        const SizedBox(height: 14),
                        _Step(
                          n: 3,
                          title: 'La clínica te da de alta',
                          body: 'Revisa tus datos y crea tu expediente.',
                          current: sent,
                        ),
                        const SizedBox(height: 18),
                        if (sent)
                          UiItemList(
                            children: [
                              for (final r in pending)
                                UiListItem(
                                  leading: const UiIconBox(
                                    icon: Icons.hourglass_top_rounded,
                                    tone: UiTone.warning,
                                    size: 36,
                                  ),
                                  title: r.displayOrganizationName,
                                  detail: r.createdAt == null
                                      ? 'En revisión'
                                      : 'Enviada el ${shortDate(r.createdAt!.toLocal())} · '
                                            'en revisión',
                                  chevron: true,
                                  onTap: () => context.go('/directorio?tab=mis'),
                                ),
                            ],
                          )
                        else
                          UiButton(
                            label: 'Buscar mi clínica',
                            icon: Icons.search_rounded,
                            expand: true,
                            onPressed: () => context.go('/directorio'),
                          ),
                      ],
                    ),
                  ),
                  if (sent) ...[
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Text('¿Te atienden en otra clínica?', style: ui.text.support),
                        ),
                        UiButton(
                          label: 'Buscar otra',
                          icon: Icons.search_rounded,
                          variant: UiButtonVariant.text,
                          size: UiButtonSize.sm,
                          onPressed: () => context.go('/directorio'),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.n,
    required this.title,
    required this.body,
    this.done = false,
    this.current = false,
  });

  final int n;
  final String title;
  final String body;
  final bool done;
  final bool current;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    return Semantics(
      label: '${done ? 'Hecho' : 'Paso $n'}: $title. $body',
      excludeSemantics: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: done
                  ? c.primary
                  : current
                  ? UiTone.brand.container(c)
                  : c.surfaceAlt,
            ),
            child: done
                ? Icon(Icons.check_rounded, size: 16, color: c.onPrimary)
                : Text(
                    '$n',
                    style: ui.typography.strong(13, color: current ? c.primary : c.textSecondary),
                  ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: ui.text.item.copyWith(
                    fontSize: 14.5,
                    color: done ? c.textSecondary : c.text,
                  ),
                ),
                Text(body, style: ui.text.support.copyWith(fontSize: 12.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
