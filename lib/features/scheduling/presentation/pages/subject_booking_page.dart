import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/network/idempotency_key.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../domain/scheduling_models.dart';
import '../../infrastructure/scheduling_repository.dart';
import '../components/appointment_widgets.dart';
import '../components/booking_screen.dart';

/// Lo que recibe la pantalla «Cita agendada».
class BookedArgs {
  const BookedArgs({required this.appointment, this.patientId, this.price});

  final Appointment appointment;
  final String? patientId;

  /// «$650», si el servicio se paga en línea.
  final String? price;
}

/// Para quién se agenda: el paciente mismo (id null) o un representado.
typedef _Person = ({String? id, String label});

/// Agendar del paciente o del tutor (HU-025, HU-030): para quién, en qué clínica (si te
/// atienden en más de una) y la pantalla de agendar. Al terminar va a «Cita agendada».
class SubjectBookingPage extends StatefulWidget {
  const SubjectBookingPage({super.key, this.patientId, this.now});

  /// Representado elegido de entrada (`?para=`).
  final String? patientId;
  final DateTime? now;

  @override
  State<SubjectBookingPage> createState() => _SubjectBookingPageState();
}

class _SubjectBookingPageState extends State<SubjectBookingPage> {
  final _repo = serviceLocator<SchedulingRepository>();
  bool _loading = true;
  List<_Person> _people = const [];
  _Person? _person;
  List<(String, String)> _orgs = const [];
  String? _org;
  SchedulingCatalog? _catalog;
  String? _error;

  @override
  void initState() {
    super.initState();
    _start();
  }

  Future<void> _start() async {
    final (own, represented) = await (_repo.subjectAppointments(), _repo.guardianAgenda()).wait;
    if (!mounted) return;
    final people = <_Person>[
      if (own is Success<SubjectAppointments>) (id: null, label: 'Para mí'),
      if (represented case Success(value: final groups))
        for (final g in groups.where((g) => g.canManage))
          (id: g.patientId, label: _firstName(g.patientName)),
    ];
    _people = people;
    final wanted = people.where((p) => p.id == widget.patientId).firstOrNull;
    await _choosePerson(wanted ?? people.firstOrNull, own: own);
  }

  String _firstName(String full) {
    final name = full.trim();
    return name.isEmpty ? 'Representado' : name.split(RegExp(r'\s+')).first;
  }

  Future<void> _choosePerson(_Person? person, {AppResult<SubjectAppointments>? own}) async {
    setState(() {
      _person = person;
      _loading = true;
      _catalog = null;
      _error = null;
    });
    if (person == null) {
      setState(() => _loading = false);
      return;
    }
    final page = own ?? await _repo.subjectAppointments(patientId: person.id);
    if (!mounted) return;
    switch (page) {
      case Success(value: final p):
        _orgs = p.organizations;
      case FailureResult(failure: final f):
        _orgs = const [];
        _error = f.message;
    }
    await _chooseOrg(_orgs.firstOrNull?.$1);
  }

  Future<void> _chooseOrg(String? org) async {
    setState(() {
      _org = org;
      _loading = true;
      _catalog = null;
    });
    if (org == null) {
      setState(() => _loading = false);
      return;
    }
    final catalog = await _repo.subjectCatalog(org, patientId: _person?.id);
    if (!mounted || org != _org) return;
    setState(() {
      _loading = false;
      switch (catalog) {
        case Success(value: final c):
          _catalog = c;
        case FailureResult(failure: final f):
          _error = f.message;
      }
    });
  }

  void _back() => context.canPop() ? context.pop() : context.go('/citas');

  Future<void> _book(BookingInput input) async {
    final org = _org!, catalog = _catalog!;
    final patientId = _person?.id;
    final result = await _repo.bookAsSubject(
      org,
      patientId: patientId,
      doctorUserId: input.doctorUserId,
      serviceId: input.serviceId,
      date: input.date,
      time: input.time,
      reason: input.reason,
      modality: input.modality,
      telemedicineConsent: input.telemedicineConsent,
      idempotencyKey: IdempotencyKey.generate(),
    );
    if (!mounted) return;
    switch (result) {
      case Success(value: final a):
        final service = catalog.services.where((s) => s.serviceId == a.serviceId).firstOrNull;
        context.pushReplacement(
          '/citas/agendada',
          extra: BookedArgs(
            appointment: a,
            patientId: patientId,
            price: service != null && service.requiresPayment ? priceLabel(service.price) : null,
          ),
        );
      case FailureResult(failure: final f):
        showUiToast(
          context,
          'No pudimos agendar la cita',
          subtitle: f.message,
          icon: Icons.error_outline_rounded,
          tone: UiTone.error,
        );
    }
  }

  List<Widget> _leading() => [
    if (_people.length > 1)
      BookingStep(
        title: '¿Para quién?',
        child: UiSegmentedToggle<String>.raised(
          segments: [for (final p in _people) UiSegment(value: p.id ?? '', label: p.label)],
          value: _person?.id ?? '',
          onChanged: (v) {
            final p = _people.firstWhere((p) => (p.id ?? '') == v);
            if (p.id != _person?.id) _choosePerson(p);
          },
        ),
      ),
    if (_orgs.length > 1)
      BookingStep(
        title: 'Clínica',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, (id, name)) in _orgs.indexed) ...[
              if (i > 0) const SizedBox(height: 8),
              UiChoiceCard(
                title: name.isEmpty ? 'Clínica' : name,
                selected: id == _org,
                onTap: () {
                  if (id != _org) _chooseOrg(id);
                },
              ),
            ],
          ],
        ),
      ),
  ];

  @override
  Widget build(BuildContext context) {
    final catalog = _catalog;
    if (catalog != null && !_loading) {
      return BookingScreen(
        key: ValueKey('${_person?.id}|$_org'),
        catalog: catalog,
        forPatient: true,
        requireTelemedicineConsent: true,
        leading: _leading(),
        backLabel: 'Citas',
        onBack: _back,
        now: widget.now,
        loadSlots: (doctor, date, service) =>
            _repo.subjectSlots(_org!, doctor, date, service, patientId: _person?.id),
        onSubmit: _book,
      );
    }
    final Widget body;
    if (_loading) {
      body = const Padding(
        padding: EdgeInsets.all(40),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (_people.isEmpty || _orgs.isEmpty) {
      body = UiCard(
        child: UiEmptyState(
          icon: Icons.apartment_rounded,
          title: 'Aún no te atiende ninguna clínica',
          body: 'Busca tu clínica y pide que te den de alta para poder agendar.',
          action: UiButton(
            label: 'Buscar clínica',
            icon: Icons.travel_explore_rounded,
            variant: UiButtonVariant.soft,
            size: UiButtonSize.sm,
            onPressed: () => context.go('/directorio'),
          ),
        ),
      );
    } else {
      body = UiNotice(
        tone: UiTone.error,
        icon: Icons.error_outline_rounded,
        title: 'No pudimos abrir la agenda de la clínica',
        body: _error,
        action: UiButton(
          label: 'Reintentar',
          variant: UiButtonVariant.text,
          size: UiButtonSize.sm,
          onPressed: () => _chooseOrg(_org),
        ),
      );
    }
    return _Frame(title: 'Agendar cita', onBack: _back, children: [..._leading(), body]);
  }
}

/// Cambiar fecha u hora de una cita (HU-026): médico y servicio fijos.
class SubjectReschedulePage extends StatefulWidget {
  const SubjectReschedulePage({super.key, required this.appointmentId, this.args, this.now});

  final String appointmentId;
  final SubjectAppointmentArgs? args;
  final DateTime? now;

  @override
  State<SubjectReschedulePage> createState() => _SubjectReschedulePageState();
}

class _SubjectReschedulePageState extends State<SubjectReschedulePage> {
  final _repo = serviceLocator<SchedulingRepository>();
  AppResult<SchedulingCatalog>? _catalog;

  @override
  void initState() {
    super.initState();
    final args = widget.args;
    if (args == null) {
      // Sin la cita (se recargó la página): de vuelta a su detalle.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.go(subjectAppointmentPath(widget.appointmentId));
      });
      return;
    }
    _load();
  }

  Future<void> _load() async {
    final args = widget.args!;
    final r = await _repo.subjectCatalog(
      args.appointment.organizationId,
      patientId: args.patientId,
    );
    if (mounted) setState(() => _catalog = r);
  }

  void _back() =>
      context.canPop() ? context.pop() : context.go(subjectAppointmentPath(widget.appointmentId));

  Future<void> _save(BookingInput input) async {
    final args = widget.args!;
    final result = await _repo.rescheduleAsSubject(
      args.appointment.appointmentId,
      input.date,
      input.time,
      input.reason,
      patientId: args.patientId,
    );
    if (!mounted) return;
    switch (result) {
      case Success(value: final updated):
        final day = DateTime.tryParse(updated.date);
        showUiToast(
          context,
          'Cita cambiada',
          subtitle: day == null ? null : 'Ahora: ${shortDay(day)} a las ${updated.time}.',
          icon: Icons.event_available_outlined,
        );
        context.pop(updated);
      case FailureResult(failure: final f):
        showUiToast(
          context,
          'No pudimos cambiar la cita',
          subtitle: f.message,
          icon: Icons.error_outline_rounded,
          tone: UiTone.error,
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final args = widget.args;
    switch (_catalog) {
      case Success(value: final c) when args != null:
        return BookingScreen(
          catalog: c,
          reschedule: args.appointment,
          forPatient: true,
          backLabel: 'Cita',
          onBack: _back,
          now: widget.now,
          loadSlots: (doctor, date, service) => _repo.subjectSlots(
            args.appointment.organizationId,
            doctor,
            date,
            service,
            patientId: args.patientId,
          ),
          onSubmit: _save,
        );
      case FailureResult(failure: final f):
        return _Frame(
          title: 'Cambiar fecha u hora',
          onBack: _back,
          children: [
            UiNotice(
              tone: UiTone.error,
              icon: Icons.error_outline_rounded,
              title: 'No pudimos abrir la agenda de la clínica',
              body: f.message,
              action: UiButton(
                label: 'Reintentar',
                variant: UiButtonVariant.text,
                size: UiButtonSize.sm,
                onPressed: _load,
              ),
            ),
          ],
        );
      default:
        return _Frame(
          title: 'Cambiar fecha u hora',
          onBack: _back,
          children: const [
            Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator()),
            ),
          ],
        );
    }
  }
}

/// Cabecera de subpantalla con contenido mientras carga o si algo falla.
class _Frame extends StatelessWidget {
  const _Frame({required this.title, required this.onBack, required this.children});

  final String title;
  final VoidCallback onBack;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final pad = context.uiPagePad;
    return ListView(
      padding: EdgeInsets.fromLTRB(pad, 4, pad, 32),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: UiBackButton(onBack: onBack, label: 'Citas'),
        ),
        const SizedBox(height: 6),
        Semantics(header: true, child: Text(title, style: ui.text.screen)),
        const SizedBox(height: 24),
        for (final (i, child) in children.indexed) ...[
          if (i > 0) const SizedBox(height: 24),
          Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: child),
          ),
        ],
      ],
    );
  }
}
