import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../telemedicine/presentation/components/video_room_widgets.dart'
    show TelemedicineTermsNotice;
import '../../domain/scheduling_models.dart';
import 'appointment_widgets.dart';

/// Lo que elige quien agenda. El servidor vuelve a validar todo (AP-75).
class BookingInput {
  const BookingInput({
    required this.doctorUserId,
    required this.serviceId,
    required this.date,
    required this.time,
    required this.reason,
    this.patientId,
    this.modality,
    this.telemedicineConsent = false,
  });

  final String? patientId;
  final String doctorUserId;
  final String serviceId;
  final String date;
  final String time;
  final String reason;
  final String? modality;

  /// HU-034: quien reserva para sí aceptó las condiciones de la videoconsulta.
  final bool telemedicineConsent;
}

typedef SlotLoader =
    Future<AppResult<List<FreeSlot>>> Function(String doctor, String date, String service);

typedef PatientFinder = Future<List<(String, String)>> Function(String query);

const _stripDays = 7;

/// Un paso de la pantalla de agendar: título y lo que se elige, con ayuda opcional.
class BookingStep extends StatelessWidget {
  const BookingStep({super.key, required this.title, required this.child, this.help});

  final String title;
  final Widget child;
  final String? help;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(header: true, child: Text(title, style: ui.text.section.copyWith(fontSize: 16))),
        const SizedBox(height: 10),
        child,
        if (help != null) ...[const SizedBox(height: 8), Text(help!, style: ui.text.meta)],
      ],
    );
  }
}

/// Agendar (HU-025) o cambiar fecha u hora (HU-026), a pantalla completa y en orden:
/// paciente (el personal lo busca), médico, servicio con su precio, día, hora y motivo.
/// El resumen y el botón quedan siempre a la vista: abajo en el teléfono, a la derecha en
/// la ventana ancha.
///
/// Al cambiar fecha u hora quedan fijos el médico y el servicio. El paciente y el tutor
/// llegan por la ruta `/citas/agendar`; el personal, con [BookingScreen.show].
class BookingScreen extends StatefulWidget {
  const BookingScreen({
    super.key,
    required this.catalog,
    required this.loadSlots,
    required this.onSubmit,
    required this.onBack,
    this.findPatients,
    this.patient,
    this.doctorUserId,
    this.reschedule,
    this.requireTelemedicineConsent = false,
    this.leading = const [],
    this.subtitle,
    this.backLabel = 'Regresar',
    this.forPatient = false,
    this.now,
  });

  final SchedulingCatalog catalog;
  final SlotLoader loadSlots;

  /// Agenda (o cambia) la cita; la pantalla muestra el botón ocupado mientras tanto.
  final Future<void> Function(BookingInput input) onSubmit;
  final VoidCallback onBack;
  final String backLabel;

  /// El personal busca al paciente; null si ya se sabe para quién es.
  final PatientFinder? findPatients;
  final (String, String)? patient;
  final String? doctorUserId;
  final Appointment? reschedule;

  /// El paciente o el tutor aceptan las condiciones de la videoconsulta (HU-034).
  final bool requireTelemedicineConsent;

  /// Pasos antes del médico («¿Para quién?», la clínica).
  final List<Widget> leading;
  final String? subtitle;

  /// Lo agenda el paciente o su tutor: textos en segunda persona.
  final bool forPatient;
  final DateTime? now;

  /// Para el personal: abre la pantalla y devuelve lo elegido (null si se regresa).
  /// En el teléfono cubre las barras; en la ventana ancha deja la barra lateral.
  static Future<BookingInput?> show(
    BuildContext context, {
    required SchedulingCatalog catalog,
    required SlotLoader loadSlots,
    PatientFinder? findPatients,
    (String, String)? patient,
    String? doctorUserId,
    Appointment? reschedule,
    bool requireTelemedicineConsent = false,
  }) => Navigator.of(context, rootNavigator: !context.uiWide).push<BookingInput>(
    MaterialPageRoute(
      builder: (routeContext) => Material(
        color: routeContext.ui.colors.background,
        child: SafeArea(
          child: BookingScreen(
            catalog: catalog,
            loadSlots: loadSlots,
            findPatients: findPatients,
            patient: patient,
            doctorUserId: doctorUserId,
            reschedule: reschedule,
            requireTelemedicineConsent: requireTelemedicineConsent,
            onBack: () => Navigator.of(routeContext).pop(),
            onSubmit: (input) async => Navigator.of(routeContext).pop(input),
          ),
        ),
      ),
    ),
  );

  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen> {
  final _reason = TextEditingController();
  final _query = TextEditingController();
  Timer? _debounce;
  (String, String)? _patient;
  List<(String, String)> _found = const [];
  bool _searched = false;
  String? _doctor;
  String? _service;
  String? _modality;
  late DateTime _today;
  late DateTime _stripStart;
  DateTime? _day;
  String? _time;

  /// Horarios libres de cada día de la tira (AAAA-MM-DD); sin la llave, cargando.
  final Map<String, List<FreeSlot>> _slots = {};
  String? _slotError;
  int _generation = 0;
  bool _termsAccepted = false;
  bool _submitting = false;

  Appointment? get _moving => widget.reschedule;
  bool get _staff => widget.findPatients != null;

  @override
  void initState() {
    super.initState();
    final c = widget.catalog;
    final now = widget.now ?? DateTime.now();
    _today = DateTime(now.year, now.month, now.day);
    _stripStart = _today;
    _patient = widget.patient;
    _doctor =
        _moving?.doctorUserId ??
        widget.doctorUserId ??
        (c.doctors.length == 1 ? c.doctors.first.userId : null);
    final services = c.activeServices;
    _service = _moving?.serviceId ?? (services.length == 1 ? services.first.serviceId : null);
    final current = _moving == null ? null : DateTime.tryParse(_moving!.date);
    if (current != null && !current.isBefore(_today)) _day = current;
    _loadStrip();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _reason.dispose();
    _query.dispose();
    super.dispose();
  }

  Service? get _selectedService =>
      widget.catalog.services.where((s) => s.serviceId == _service).firstOrNull;

  Doctor? get _selectedDoctor =>
      widget.catalog.doctors.where((d) => d.userId == _doctor).firstOrNull;

  List<DateTime> get _stripDates => [
    for (var i = 0; i < _stripDays; i++) _stripStart.add(Duration(days: i)),
  ];

  /// Carga los horarios de los días de la tira y elige el primero con lugar.
  Future<void> _loadStrip() async {
    final doctor = _doctor, service = _service;
    final gen = ++_generation;
    setState(() {
      _slots.clear();
      _slotError = null;
      _time = null;
    });
    if (doctor == null || service == null) return;
    final days = _stripDates;
    final results = await Future.wait([
      for (final d in days) widget.loadSlots(doctor, isoDay(d), service),
    ]);
    if (!mounted || gen != _generation) return;
    setState(() {
      for (final (i, r) in results.indexed) {
        switch (r) {
          case Success(value: final slots):
            _slots[isoDay(days[i])] = slots;
          case FailureResult(failure: final f):
            _slots[isoDay(days[i])] = const [];
            _slotError ??= f.message;
        }
      }
      final keep = _day != null && (_slots[isoDay(_day!)]?.isNotEmpty ?? false);
      if (!keep) {
        _day = days.where((d) => _slots[isoDay(d)]?.isNotEmpty ?? false).firstOrNull ?? _day;
      }
      if (_day != null && !days.any((d) => DateUtils.isSameDay(d, _day))) _day = days.first;
    });
  }

  Future<void> _pickOtherDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _day ?? _today,
      firstDate: _today,
      lastDate: _today.add(const Duration(days: 365)),
    );
    if (picked == null || !mounted) return;
    _stripStart = picked;
    _day = picked;
    await _loadStrip();
  }

  void _onQuery(String q) {
    _debounce?.cancel();
    final text = q.trim();
    if (text.length < 2) {
      setState(() {
        _found = const [];
        _searched = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      final found = await widget.findPatients!(text);
      if (mounted && _query.text.trim() == text) {
        setState(() {
          _found = found;
          _searched = true;
        });
      }
    });
  }

  /// La modalidad que reservará: la elegida o la primera del servicio.
  String? get _modalityToBook => _modality ?? _selectedService?.modalities.firstOrNull;

  bool get _isVideo => _moving == null && _modalityToBook == 'VIDEOCONSULTA';

  /// Lo primero que falta, para decirlo bajo el botón.
  String? get _missing {
    if (_staff && _patient == null) return 'Elige al paciente';
    if (_doctor == null) return 'Elige un médico';
    if (_service == null) return 'Elige un servicio';
    if (_day == null || _time == null) return 'Elige una hora';
    if (_reason.text.trim().length < 3) {
      return _moving != null ? 'Escribe el motivo del cambio' : 'Escribe el motivo de la consulta';
    }
    if (_isVideo && widget.requireTelemedicineConsent && !_termsAccepted) {
      return 'Acepta las condiciones de la videoconsulta';
    }
    return null;
  }

  Future<void> _submit() async {
    setState(() => _submitting = true);
    await widget.onSubmit(
      BookingInput(
        patientId: _patient?.$1,
        doctorUserId: _doctor!,
        serviceId: _service!,
        date: isoDay(_day!),
        time: _time!,
        reason: _reason.text.trim(),
        modality: _modality,
        telemedicineConsent: _isVideo && _termsAccepted,
      ),
    );
    if (mounted) setState(() => _submitting = false);
  }

  /* ───────────── pasos ───────────── */

  Widget _step(String title, Widget child, {String? help}) =>
      BookingStep(title: title, help: help, child: child);

  Widget _patientStep() {
    final ui = context.ui;
    final p = _patient;
    if (p != null) {
      return _step(
        'Paciente',
        UiChoiceCard(
          title: p.$2,
          selected: true,
          onTap: null,
          leading: UiAvatar(name: p.$2, size: 36),
          trailing: widget.patient == null
              ? UiButton(
                  label: 'Cambiar',
                  variant: UiButtonVariant.text,
                  size: UiButtonSize.sm,
                  onPressed: () => setState(() => _patient = null),
                )
              : null,
        ),
      );
    }
    return _step(
      'Paciente',
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UiSearchField(controller: _query, hint: 'Nombre del paciente', onChanged: _onQuery),
          for (final f in _found) ...[
            const SizedBox(height: 8),
            UiChoiceCard(
              title: f.$2,
              selected: false,
              leading: UiAvatar(name: f.$2, size: 36),
              onTap: () => setState(() => _patient = f),
            ),
          ],
          if (_searched && _found.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10, left: 4),
              child: Text('No encontramos pacientes con ese nombre.', style: ui.text.meta),
            ),
        ],
      ),
    );
  }

  Widget _doctorStep() {
    final ui = context.ui;
    final doctors = widget.catalog.doctors;
    return _step(
      'Médico',
      doctors.isEmpty
          ? Text('La clínica todavía no tiene médicos con agenda.', style: ui.text.support)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, d) in doctors.indexed) ...[
                  if (i > 0) const SizedBox(height: 8),
                  UiChoiceCard(
                    title: d.label,
                    selected: d.userId == _doctor,
                    leading: UiAvatar(name: d.label, size: 36),
                    onTap: () {
                      if (d.userId == _doctor) return;
                      _doctor = d.userId;
                      _loadStrip();
                    },
                  ),
                ],
              ],
            ),
    );
  }

  String _serviceDetail(Service s) {
    final where = switch (s.modalities) {
      [final only] when only == 'VIDEOCONSULTA' =>
        widget.forPatient ? 'desde tu teléfono o computadora' : 'por video',
      [final only] when only == 'PRESENCIAL' => 'en la clínica',
      _ => 'en la clínica o por video',
    };
    return '${s.durationMin} min · $where';
  }

  Widget _serviceStep() {
    final ui = context.ui;
    final services = widget.catalog.activeServices;
    final selected = _selectedService;
    return _step(
      'Servicio',
      services.isEmpty
          ? Text('La clínica todavía no tiene servicios.', style: ui.text.support)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, s) in services.indexed) ...[
                  if (i > 0) const SizedBox(height: 8),
                  UiChoiceCard(
                    title: s.name,
                    detail: _serviceDetail(s),
                    selected: s.serviceId == _service,
                    trailing: switch (s.requiresPayment ? priceLabel(s.price) : null) {
                      final p? => Text(p, style: ui.text.item.copyWith(fontSize: 14.5)),
                      null => null,
                    },
                    onTap: () {
                      if (s.serviceId == _service) return;
                      _service = s.serviceId;
                      _modality = null;
                      _loadStrip();
                    },
                  ),
                ],
                if (selected != null && selected.modalities.length > 1) ...[
                  const SizedBox(height: 12),
                  UiSegmentedToggle<String>.raised(
                    segments: [
                      for (final m in selected.modalities)
                        UiSegment(value: m, label: modalityLabels[m] ?? m),
                    ],
                    value: _modalityToBook!,
                    onChanged: (m) => setState(() => _modality = m),
                  ),
                ],
              ],
            ),
    );
  }

  String _zoneHelp() {
    const cities = {
      'America/Mexico_City': 'Ciudad de México',
      'America/Monterrey': 'Monterrey',
      'America/Merida': 'Mérida',
      'America/Cancun': 'Cancún',
      'America/Chihuahua': 'Chihuahua',
      'America/Mazatlan': 'Mazatlán',
      'America/Hermosillo': 'Hermosillo',
      'America/Tijuana': 'Tijuana',
    };
    final city = cities[widget.catalog.timezone];
    return city == null ? 'Horarios de la clínica.' : 'Horarios de $city.';
  }

  Widget _dayChip(DateTime d) {
    final ui = context.ui;
    final c = ui.colors;
    final key = isoDay(d);
    final slots = _slots[key];
    final loading = slots == null && _doctor != null && _service != null;
    final free = slots?.length ?? 0;
    final on = _day != null && DateUtils.isSameDay(d, _day);
    final full = slots != null && free == 0;
    final sub = loading
        ? '…'
        : slots == null
        ? ''
        : full
        ? 'Lleno'
        : free == 1
        ? '1 libre'
        : '$free libres';
    final fg = on ? c.onPrimary : (full ? c.textTertiary : c.text);
    final label = DateUtils.isSameDay(d, _today) ? 'Hoy' : weekdayShort(d);
    return Semantics(
      button: true,
      selected: on,
      enabled: !full,
      label: '${longDay(key)}, ${full ? 'sin horarios' : sub}',
      excludeSemantics: true,
      child: UiPressable(
        onTap: full || loading
            ? null
            : () => setState(() {
                _day = d;
                _time = null;
              }),
        scale: 0.95,
        focusRadius: BorderRadius.circular(18),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 58,
          constraints: const BoxConstraints(minHeight: 68),
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(
            color: on ? c.primary : c.surface,
            borderRadius: BorderRadius.circular(18),
            border: on ? null : Border.all(color: c.border),
          ),
          child: Opacity(
            opacity: full && !on ? 0.55 : 1,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  style: ui.typography.strong(12, weight: FontWeight.w700, color: fg),
                ),
                Text(
                  '${d.day}',
                  style: ui.typography.strong(19, weight: FontWeight.w800, color: fg, height: 1.2),
                ),
                Text(
                  sub,
                  style: ui.typography.strong(10.5, weight: FontWeight.w600, color: fg),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _dayStep() {
    final ui = context.ui;
    final c = ui.colors;
    final ready = _doctor != null && _service != null;
    return _step(
      'Día',
      ready
          ? SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              clipBehavior: Clip.none,
              child: Row(
                children: [
                  for (final d in _stripDates) ...[_dayChip(d), const SizedBox(width: 8)],
                  UiPressable(
                    onTap: _pickOtherDay,
                    scale: 0.95,
                    semanticLabel: 'Otra fecha',
                    focusRadius: BorderRadius.circular(18),
                    child: Container(
                      width: 70,
                      constraints: const BoxConstraints(minHeight: 68),
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: c.border),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.calendar_month_outlined, size: 18, color: c.primary),
                          const SizedBox(height: 4),
                          Text(
                            'Otra fecha',
                            style: ui.typography.strong(
                              11,
                              weight: FontWeight.w700,
                              color: c.primary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            )
          : Text('Elige médico y servicio para ver los días con lugar.', style: ui.text.support),
      help: ready ? _zoneHelp() : null,
    );
  }

  Widget _hours(List<FreeSlot> slots) {
    final ui = context.ui;
    final c = ui.colors;
    int hour(FreeSlot s) => int.tryParse(s.time.split(':').first) ?? 0;
    final groups = [
      ('Mañana', slots.where((s) => hour(s) < 12).toList()),
      ('Tarde', slots.where((s) => hour(s) >= 12 && hour(s) < 19).toList()),
      ('Noche', slots.where((s) => hour(s) >= 19).toList()),
    ].where((g) => g.$2.isNotEmpty);
    return LayoutBuilder(
      builder: (context, box) {
        const gap = 8.0;
        final cols = ((box.maxWidth + gap) / (76 + gap)).floor().clamp(3, 8);
        final w = (box.maxWidth - gap * (cols - 1)) / cols;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final (i, (title, list)) in groups.indexed) ...[
              if (i > 0) const SizedBox(height: 14),
              Text(title, style: ui.text.meta),
              const SizedBox(height: 8),
              Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final s in list)
                    Semantics(
                      button: true,
                      selected: s.time == _time,
                      child: UiPressable(
                        onTap: () => setState(() => _time = s.time),
                        scale: 0.95,
                        focusRadius: ui.shape.pillRadius,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 140),
                          width: w,
                          height: 40,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: s.time == _time ? c.primary : c.surface,
                            borderRadius: ui.shape.pillRadius,
                            border: s.time == _time ? null : Border.all(color: c.border),
                          ),
                          child: Text(
                            s.time,
                            style: ui.typography.strong(
                              14.5,
                              weight: s.time == _time ? FontWeight.w800 : FontWeight.w600,
                              color: s.time == _time ? c.onPrimary : c.text,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _hourStep() {
    final ui = context.ui;
    final day = _day;
    final slots = day == null ? null : _slots[isoDay(day)];
    final loading = _doctor != null && _service != null && _slots.length < _stripDays;
    final Widget body;
    if (_doctor == null || _service == null) {
      body = Text('Elige médico y servicio para ver los horarios.', style: ui.text.support);
    } else if (loading && slots == null) {
      body = const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (_slotError != null && (slots ?? const []).isEmpty) {
      body = UiNotice(
        tone: UiTone.error,
        icon: Icons.error_outline_rounded,
        title: 'No pudimos ver los horarios',
        body: _slotError,
        action: UiButton(
          label: 'Reintentar',
          variant: UiButtonVariant.text,
          size: UiButtonSize.sm,
          onPressed: _loadStrip,
        ),
      );
    } else if (slots == null || slots.isEmpty) {
      body = Text(
        'No hay horarios libres estos días. Prueba con «Otra fecha».',
        style: ui.text.support,
      );
    } else {
      body = _hours(slots);
    }
    return _step('Hora', body);
  }

  Widget _reasonStep() => UiField(
    label: _moving != null ? 'Motivo del cambio' : 'Motivo de la consulta',
    controller: _reason,
    hint: _moving != null
        ? 'Ej. Me surgió un compromiso'
        : 'Ej. Dolor de garganta desde hace tres días',
    help: _moving != null
        ? 'La clínica lo ve en el historial de la cita.'
        : widget.forPatient
        ? 'Lo lee tu médico antes de la consulta.'
        : 'Lo lee el médico antes de la consulta.',
    lines: 2,
    onChanged: (_) => setState(() {}),
  );

  List<Widget> _form() {
    final moving = _moving;
    final current = moving == null
        ? null
        : '${longDay(moving.date)[0].toLowerCase()}${longDay(moving.date).substring(1)}';
    return [
      ...widget.leading,
      if (moving != null)
        UiNotice(
          tone: UiTone.info,
          icon: Icons.event_outlined,
          title: 'Ahora: $current a las ${moving.time}',
          body: 'Con ${moving.doctorLabel} · ${moving.serviceName}. Elige el nuevo día y hora.',
        )
      else ...[
        if (_staff) _patientStep(),
        _doctorStep(),
        _serviceStep(),
      ],
      _dayStep(),
      _hourStep(),
      _reasonStep(),
      if (_isVideo)
        BookingStep(
          title: 'Condiciones de la videoconsulta',
          child: TelemedicineTermsNotice(
            required: widget.requireTelemedicineConsent,
            accepted: _termsAccepted,
            onChanged: (v) => setState(() => _termsAccepted = v),
          ),
        ),
    ];
  }

  /* ───────────── resumen ───────────── */

  (String, String) _summary() {
    final day = _day;
    final top = day == null
        ? 'Elige día y hora'
        : [shortDay(day), ?_time, if (_isVideo) 'Videoconsulta'].join(' · ');
    final doctor = _selectedDoctor?.label ?? _moving?.doctorLabel;
    final service = _selectedService;
    final price = service != null && service.requiresPayment ? priceLabel(service.price) : null;
    final second = _moving != null
        ? doctor ?? ''
        : [
            ?doctor,
            if (_time != null && price != null)
              widget.forPatient ? '$price, se paga en línea' : '$price, pago en línea'
            else
              ?service?.name,
          ].join(' · ');
    return (top, second);
  }

  Widget _button() {
    final missing = _missing;
    return UiButton(
      label: _moving != null ? 'Cambiar cita' : 'Agendar cita',
      icon: _moving != null ? Icons.event_available_outlined : null,
      expand: true,
      loading: _submitting,
      reason: missing,
      onPressed: missing == null && !_submitting ? _submit : null,
    );
  }

  Widget _summaryText() {
    final ui = context.ui;
    final (top, second) = _summary();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(top, style: ui.text.item.copyWith(fontSize: 15)),
        if (second.isNotEmpty) ...[const SizedBox(height: 2), Text(second, style: ui.text.support)],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final wide = context.uiWide;
    final pad = context.uiPagePad;
    final title = _moving != null ? 'Cambiar fecha u hora' : 'Agendar cita';
    final org = widget.catalog.organizationName;
    final subtitle = widget.subtitle ?? (org.isEmpty ? null : (_moving != null ? org : 'En $org'));
    final form = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, step) in _form().indexed) ...[if (i > 0) const SizedBox(height: 28), step],
      ],
    );

    if (wide) {
      return SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 40),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            UiScreenHeader(
              title: title,
              subtitle: subtitle,
              titleSize: 28,
              onBack: widget.onBack,
              backLabel: widget.backLabel,
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Flexible(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: form,
                    ),
                  ),
                  const SizedBox(width: 32),
                  SizedBox(
                    width: 340,
                    child: UiCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('Resumen', style: ui.text.section.copyWith(fontSize: 16)),
                          const SizedBox(height: 12),
                          _summaryText(),
                          const SizedBox(height: 16),
                          _button(),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(pad, 4, pad, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: UiBackButton(onBack: widget.onBack, label: widget.backLabel),
                ),
                const SizedBox(height: 6),
                Semantics(header: true, child: Text(title, style: ui.text.screen)),
                if (subtitle != null) ...[
                  const SizedBox(height: 4),
                  Text(subtitle, style: ui.text.support),
                ],
                const SizedBox(height: 24),
                form,
              ],
            ),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(
            color: c.surface,
            border: Border(top: BorderSide(color: uiSubtleBorder(c))),
            boxShadow: const [
              BoxShadow(color: Color(0x0F000000), blurRadius: 20, offset: Offset(0, -6)),
            ],
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(pad, 12, pad, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [_summaryText(), const SizedBox(height: 10), _button()],
            ),
          ),
        ),
      ],
    );
  }
}
