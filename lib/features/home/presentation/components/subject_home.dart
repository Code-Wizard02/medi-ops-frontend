import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/domain/entities/paginated_list.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../panic/presentation/components/panic_section.dart';
import '../../../patients/domain/directory_models.dart';
import '../../../patients/infrastructure/directory_repository.dart';
import '../../../scheduling/domain/scheduling_models.dart';
import '../../../scheduling/infrastructure/scheduling_repository.dart';
import '../../../telemedicine/infrastructure/telemedicine_repository.dart';
import '../../../telemedicine/presentation/components/video_room_widgets.dart'
    show isJoinableVideo, joinVideoRoom;
import 'staff_home.dart' show homeDateLabel, homeFirstNames;

const _weekdaysShort = ['LUN', 'MAR', 'MIÉ', 'JUE', 'VIE', 'SÁB', 'DOM'];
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
  const SubjectHomeData({this.mine, this.represented = const [], this.requests = const []});

  /// Su propio expediente; `null` si ninguna clínica lo atiende todavía.
  final SubjectAppointments? mine;
  final List<RepresentedAppointments> represented;

  /// Sus solicitudes de alta (para decir cuáles siguen en revisión).
  final List<PatientJoinRequest> requests;

  List<PatientJoinRequest> get pending => requests.where((r) => r.isPending).toList();
}

Future<SubjectHomeData> loadSubjectHome() async {
  final scheduling = serviceLocator<SchedulingRepository>();
  final directory = serviceLocator<DirectoryRepository>();
  final results = await Future.wait<Object>([
    scheduling.subjectAppointments(),
    scheduling.guardianAgenda(),
    directory.listMyJoinRequests(),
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
  );
}

/// Inicio del paciente y del tutor (propuesta P06, aprobada el 13-dic).
///
/// No tienen membresía: su vínculo con una clínica es la asociación del expediente. El
/// inicio responde «¿qué sigue?»: pedir ayuda (arriba y aparte), su próxima cita, su
/// expediente, a quién representa y sus clínicas. Sin clínica todavía, los tres pasos
/// para llegar a una (o cómo va la solicitud que ya envió).
class SubjectHome extends StatefulWidget {
  const SubjectHome({super.key, this.load = loadSubjectHome, this.now = DateTime.now});

  final Future<SubjectHomeData> Function() load;
  final DateTime Function() now;

  @override
  State<SubjectHome> createState() => _SubjectHomeState();
}

class _SubjectHomeState extends State<SubjectHome> {
  late Future<SubjectHomeData> _future = widget.load();

  Future<void> _reload() async {
    final next = widget.load();
    setState(() => _future = next);
    await next;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<SubjectHomeData>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final data = snapshot.data ?? const SubjectHomeData();
        return RefreshIndicator(
          onRefresh: _reload,
          child: data.mine == null && data.represented.isEmpty
              ? _NoClinic(data: data, now: widget.now())
              : _Home(data: data, now: widget.now()),
        );
      },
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
  const _Home({required this.data, required this.now});

  final SubjectHomeData data;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final mine = data.mine;
    final wide = context.uiWide;
    final pad = context.uiPagePad;
    final orgs = mine?.organizations ?? const <(String, String)>[];
    final orgNames = orgs.map((o) => o.$2.isNotEmpty ? o.$2 : o.$1).join(', ');
    final next = mine?.appointments.where((a) => a.isOpen).firstOrNull;

    final help = mine == null ? null : const PanicSection(compact: true);
    final appointment = mine == null ? null : _NextAppointment(appointment: next, now: now);
    final record = mine == null ? null : const _Record();
    final represented = data.represented.isEmpty ? null : _Represented(people: data.represented);
    final clinics = _Clinics(organizations: orgs, pending: data.pending);

    List<Widget> spaced(List<Widget?> items, double gap) => [
      for (final w in items.whereType<Widget>()) ...[w, SizedBox(height: gap)],
    ];

    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        _Greeting(
          name: mine?.patientName.isNotEmpty == true ? mine!.patientName : _accountName(context),
          subtitle: orgNames.isEmpty
              ? 'Aquí ves a quienes representas.'
              : 'Te atienden en $orgNames',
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
                        children: spaced([help, clinics], 28),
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

class _NextAppointment extends StatelessWidget {
  const _NextAppointment({required this.appointment, required this.now});

  final Appointment? appointment;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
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
              onPressed: () => context.go('/citas'),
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
                if (day != null)
                  Semantics(
                    label: formatDay(a.date),
                    excludeSemantics: true,
                    child: Container(
                      width: 54,
                      padding: const EdgeInsets.fromLTRB(0, 7, 0, 8),
                      decoration: BoxDecoration(
                        color: UiTone.brand.container(c),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        children: [
                          Text(
                            _weekdaysShort[day.weekday - 1],
                            style: ui.text.meta.copyWith(
                              fontSize: 11,
                              color: c.primary,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.6,
                            ),
                          ),
                          Text(
                            '${day.day}',
                            style: ui.text.figure.copyWith(
                              fontSize: 24,
                              color: c.primary,
                              height: 1.05,
                            ),
                          ),
                          Text(
                            _monthsShort[day.month - 1],
                            style: ui.text.meta.copyWith(fontSize: 11, color: c.primary),
                          ),
                        ],
                      ),
                    ),
                  ),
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
                    onPressed: () => context.go('/citas'),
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
    void open() => context.push('/profile/patient');
    const rows = [
      (Icons.assignment_outlined, 'Notas de consulta', 'Lo que anota tu médico en cada consulta'),
      (Icons.monitor_heart_outlined, 'Signos vitales', 'Presión, peso y otras tomas'),
      (Icons.medication_outlined, 'Recetas', 'Las que te emitieron y su vigencia'),
      (Icons.verified_user_outlined, 'Quién puede verlo', 'Médicos con acceso a tu expediente'),
    ];
    return UiSection(
      title: 'Tu expediente',
      action: UiButton(
        label: 'Abrir',
        variant: UiButtonVariant.text,
        size: UiButtonSize.sm,
        onPressed: open,
      ),
      child: Column(
        children: [
          for (final (i, (icon, title, detail)) in rows.indexed) ...[
            if (i > 0) Container(height: 1, color: uiSubtleBorder(context.ui.colors)),
            UiListItem(
              leading: UiIconBox(icon: icon, tone: UiTone.neutral, size: 36),
              title: title,
              detail: detail,
              chevron: true,
              onTap: open,
            ),
          ],
        ],
      ),
    );
  }
}

class _Represented extends StatelessWidget {
  const _Represented({required this.people});

  final List<RepresentedAppointments> people;

  @override
  Widget build(BuildContext context) {
    return UiSection(
      title: 'Personas que representas',
      child: Column(
        children: [
          for (final (i, r) in people.indexed) ...[
            if (i > 0) Container(height: 1, color: uiSubtleBorder(context.ui.colors)),
            UiListItem(
              leading: UiAvatar(name: r.patientName.isNotEmpty ? r.patientName : r.patientId),
              title: r.patientName.isNotEmpty ? r.patientName : r.patientId,
              detail: r.appointments.isEmpty
                  ? 'Sin citas próximas'
                  : 'Próxima cita: ${formatDay(r.appointments.first.date)}, '
                        '${r.appointments.first.time}',
              chevron: true,
              onTap: () => context.push('/profile/represented/${r.patientId}'),
            ),
          ],
        ],
      ),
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
