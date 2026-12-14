import 'package:flutter/material.dart';

import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../administration/domain/administration_models.dart';
import '../../../clinical/domain/clinical_models.dart';
import '../../../organizations/presentation/state/clinic_created.dart';
import '../../../panic/domain/panic_models.dart';
import '../../../scheduling/domain/scheduling_models.dart';
import '../../../telemedicine/domain/telemedicine_models.dart';
import '../../../telemedicine/presentation/components/video_room_widgets.dart'
    show isJoinableVideo, joinVideoRoom;
import 'staff_home_source.dart';

const _weekdays = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];
const _months = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

/// «Viernes 27 de noviembre».
String homeDateLabel(DateTime d) =>
    '${_weekdays[d.weekday - 1]} ${d.day} de ${_months[d.month - 1]}';

/// Las dos primeras palabras del nombre para el saludo.
String homeFirstNames(String name) =>
    name.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).take(2).join(' ');

const _doneStatuses = {'ATTENDED', 'NO_SHOW', 'CANCELLED'};

/// Resultado de una sección que carga por su cuenta.
class _Slot<T> {
  const _Slot.loading() : loading = true, error = null, value = null;
  const _Slot.done(this.value) : loading = false, error = null;
  const _Slot.failed(this.error) : loading = false, value = null;

  final bool loading;
  final String? error;
  final T? value;
}

/// Inicio del personal: qué requiere atención, las citas de hoy, cifras y acciones que
/// crean algo. Cada sección pide sus datos por separado y falla sin arrastrar a las demás.
class StaffHome extends StatefulWidget {
  const StaffHome({
    super.key,
    required this.profile,
    required this.source,
    required this.onGo,
    this.today,
  });

  final StaffHomeProfile profile;
  final StaffHomeSource source;

  /// Navega a una ruta de la app (`context.go`).
  final void Function(String route) onGo;

  /// Día de «hoy»; sólo se fija en pruebas.
  final DateTime? today;

  @override
  State<StaffHome> createState() => _StaffHomeState();
}

class _StaffHomeState extends State<StaffHome> {
  late final DateTime _today = widget.today ?? DateTime.now();
  _Slot<List<PanicAlert>> _panic = const _Slot.loading();
  _Slot<List<DoctorAccess>> _access = const _Slot.loading();
  _Slot<List<Referral>> _referrals = const _Slot.loading();
  _Slot<List<Appointment>> _appointments = const _Slot.loading();
  _Slot<Dashboard> _figures = const _Slot.loading();
  _Slot<ClinicSetup> _setup = const _Slot.loading();

  StaffHomeProfile get _p => widget.profile;
  String get _org => _p.organizationId!;

  @override
  void initState() {
    super.initState();
    if (_p.seesPanic) _loadPanic();
    if (_p.seesAccess) _loadAccess();
    if (_p.seesReferrals) _loadReferrals();
    if (_p.seesAgenda) _loadAppointments();
    if (_p.seesFigures) _loadFigures();
    if (_p.seesSetup) _loadSetup();
    final created = clinicJustCreated.value;
    if (created != null) {
      clinicJustCreated.value = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) showUiToast(context, 'Creaste $created', icon: Icons.check_circle_rounded);
      });
    }
  }

  /// Pide [request] y deja el resultado en la sección con [assign]. Quien llama marca la
  /// sección como cargando dentro de su propio `setState` (o en `initState`).
  Future<void> _track<T>(Future<AppResult<T>> request, void Function(_Slot<T>) assign) async {
    final result = await request;
    if (!mounted) return;
    setState(() {
      assign(switch (result) {
        Success(value: final v) => _Slot.done(v),
        FailureResult(failure: final f) => _Slot.failed(f.message),
      });
    });
  }

  void _loadPanic() {
    _panic = const _Slot.loading();
    _track(widget.source.openAlerts(_org), (s) => _panic = s);
  }

  void _loadAccess() {
    _access = const _Slot.loading();
    _track(widget.source.pendingAccess(_org), (s) => _access = s);
  }

  void _loadReferrals() {
    _referrals = const _Slot.loading();
    _track(widget.source.pendingReferrals(_org), (s) => _referrals = s);
  }

  void _loadAppointments() {
    _appointments = const _Slot.loading();
    _track(
      widget.source.todayAppointments(
        _org,
        day: _today,
        doctorUserId: _p.ownAgendaOnly ? _p.userId : null,
      ),
      (s) => _appointments = s,
    );
  }

  void _loadFigures() {
    _figures = const _Slot.loading();
    _track(widget.source.last30Days(_org, _today), (s) => _figures = s);
  }

  void _loadSetup() {
    _setup = const _Slot.loading();
    _track(
      widget.source.clinicSetup(_org, doctorUserId: _p.isDoctor ? _p.userId : null),
      (s) => _setup = s,
    );
  }

  /// La clínica todavía no puede recibir pacientes (sin servicios o sin horario).
  bool get _settingUp => _p.seesSetup && _setup.value != null && !_setup.value!.ready;

  void _retry(VoidCallback load) => setState(load);

  @override
  Widget build(BuildContext context) {
    final wide = context.uiWide;
    final pad = context.uiPagePad;
    final attention = _attention(context);
    final today = _p.seesAgenda ? _todaySection(context) : null;
    final figures = _p.seesFigures ? _figuresSection(context) : null;
    final create = _createSection(context);
    final setup = _settingUp ? _setupSection(context, _setup.value!) : null;
    final found = _settingUp ? _directorySection(context, _setup.value!) : null;

    List<Widget> stack(List<Widget?> items, double gap) {
      final list = <Widget>[for (final w in items) ?w];
      return [
        for (var i = 0; i < list.length; i++) ...[if (i > 0) SizedBox(height: gap), list[i]],
      ];
    }

    final Widget body;
    if (wide) {
      // Ventana ancha: lo operativo a la izquierda; contexto y atajos a la derecha.
      body = Padding(
        padding: EdgeInsets.fromLTRB(pad, 22, pad, 24),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: stack([setup, attention, today], 28),
              ),
            ),
            const SizedBox(width: 28),
            SizedBox(
              width: 340,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: stack([found, figures, create], 28),
              ),
            ),
          ],
        ),
      );
    } else {
      body = Padding(
        padding: EdgeInsets.fromLTRB(pad, 18, pad, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: stack([setup, attention, today, found, figures, create], 24),
        ),
      );
    }

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [_header(context, wide, pad), body],
      ),
    );
  }

  // ── encabezado ──

  Widget _header(BuildContext context, bool wide, double pad) {
    final text = context.ui.text;
    final org = _p.organizationName;
    final inOrg = org.isEmpty ? '' : ' en $org';
    final String subtitle;
    final agenda = _appointments.value;
    if (_settingUp) {
      subtitle = org.isEmpty
          ? 'Te falta poco para recibir pacientes.'
          : '$org ya existe. Te falta poco para recibir pacientes.';
    } else if (_p.seesAgenda && agenda != null) {
      final n = agenda.where((a) => !_doneStatuses.contains(a.status)).length;
      subtitle = n == 0
          ? 'Sin citas por atender hoy$inOrg'
          : '$n ${n == 1 ? 'cita por atender' : 'citas por atender'} hoy$inOrg';
    } else {
      subtitle = 'Tu trabajo de hoy$inOrg';
    }
    final first = homeFirstNames(_p.displayName);
    return Padding(
      padding: EdgeInsets.fromLTRB(pad, wide ? 18 : 10, pad, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(homeDateLabel(_today), style: text.meta),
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

  // ── para recibir pacientes ──

  Widget _setupSection(BuildContext context, ClinicSetup setup) {
    final dir = switch (setup.inDirectory) {
      true => 'Apareces en el directorio${setup.city == null ? '' : ' · ${setup.city}'}',
      false => 'No apareces en el directorio',
      null => 'Ya existe',
    };
    final steps = <_SetupStep>[
      _SetupStep(Icons.apartment_rounded, 'Crear la clínica', dir, done: true),
      _SetupStep(
        Icons.assignment_outlined,
        'Agrega tus servicios',
        'Qué ofreces, cuánto dura y si se cobra.',
        done: setup.services,
        action: 'Agregar servicios',
        route: '/agenda/servicios',
      ),
      if (setup.schedule != null)
        _SetupStep(
          Icons.edit_calendar_outlined,
          'Define tu horario',
          'Con eso se abren las citas para agendar.',
          done: setup.schedule!,
          action: 'Definir horario',
          route: '/agenda/disponibilidad',
        ),
      _SetupStep(
        Icons.group_add_outlined,
        'Invita a tu equipo',
        'Médicos, enfermería y recepción.',
        done: setup.team ?? false,
        optional: true,
        action: 'Invitar',
        route: '/memberships',
      ),
      _SetupStep(
        Icons.credit_card_rounded,
        'Cobra en línea',
        'Conecta tu cuenta para cobrar al agendar.',
        done: setup.payments ?? false,
        optional: true,
        action: 'Conectar',
        route: '/pagos?tab=configuracion',
      ),
    ];
    final done = steps.where((s) => s.done).length;
    // El primer paso obligatorio pendiente lleva su botón; los demás se tocan.
    final next = steps.indexWhere((s) => !s.done && !s.optional);
    final c = context.ui.colors;
    return UiSection(
      title: 'Para recibir pacientes',
      action: Text('$done de ${steps.length}', style: context.ui.text.meta),
      bare: true,
      child: UiItemList(
        header: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
          child: Row(
            children: [
              for (var i = 0; i < steps.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                Expanded(
                  child: Container(
                    height: 5,
                    decoration: BoxDecoration(
                      color: steps[i].done ? c.success : c.border,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        children: [
          for (var i = 0; i < steps.length; i++)
            UiListItem(
              leading: UiIconBox(
                icon: steps[i].done ? Icons.check_circle_outline_rounded : steps[i].icon,
                tone: steps[i].done
                    ? UiTone.success
                    : i == next
                    ? UiTone.brand
                    : UiTone.neutral,
                size: 38,
              ),
              title: steps[i].title,
              detail: steps[i].detail,
              trailing: steps[i].done
                  ? const UiStatusChip('Listo', tone: UiTone.success)
                  : steps[i].optional
                  ? const UiStatusChip('Opcional')
                  : null,
              footer: [
                if (i == next)
                  UiButton(
                    label: steps[i].action!,
                    size: UiButtonSize.sm,
                    onPressed: () => widget.onGo(steps[i].route!),
                  ),
              ],
              chevron: !steps[i].done && i != next,
              onTap: steps[i].done || i == next ? null : () => widget.onGo(steps[i].route!),
            ),
        ],
      ),
    );
  }

  Widget? _directorySection(BuildContext context, ClinicSetup setup) {
    if (setup.inDirectory == null) return null;
    final org = _p.organizationName;
    final listed = setup.inDirectory!;
    return UiSection(
      title: 'Así te encuentran',
      child: UiListItem(
        leading: UiIconBox(
          icon: Icons.travel_explore_rounded,
          tone: listed ? UiTone.info : UiTone.neutral,
          size: 38,
        ),
        title: listed ? 'Apareces en el directorio' : 'No apareces en el directorio',
        detail: listed
            ? '${[org, ?setup.city].where((s) => s.isNotEmpty).join(' · ')}. '
                  'Los pacientes piden su alta desde ahí.'
            : 'Sólo llegan los pacientes que registres o invites.',
        footer: [
          UiButton(
            label: 'Cambiar',
            variant: UiButtonVariant.text,
            size: UiButtonSize.sm,
            onPressed: () => widget.onGo('/memberships?tab=configuracion'),
          ),
        ],
      ),
    );
  }

  // ── requiere atención ──

  Widget? _attention(BuildContext context) {
    final colors = context.ui.colors;
    final rows = <Widget>[];
    var loading = false;

    Widget? notice;
    if (_p.seesPanic) {
      if (_panic.loading) {
        loading = true;
      } else if (_panic.error != null) {
        notice = _boxed(
          _InlineError('No se pudieron cargar las alertas.', onRetry: () => _retry(_loadPanic)),
        );
      } else if (_panic.value!.isNotEmpty) {
        final alerts = _panic.value!;
        final first = alerts.first;
        final extra = alerts.length - 1;
        notice = UiNotice(
          tone: UiTone.error,
          icon: Icons.notification_important_rounded,
          title: extra == 0
              ? '${first.patientName.isEmpty ? 'Un paciente' : first.patientName} pidió ayuda'
              : '${alerts.length} alertas de pánico abiertas',
          body: _alertBody(first, extra),
          action: UiButton(
            label: 'Atender alerta',
            variant: UiButtonVariant.danger,
            size: UiButtonSize.sm,
            onPressed: () => widget.onGo('/alertas'),
          ),
        );
      }
    }

    final items = <Widget>[];
    if (_p.seesAccess) {
      if (_access.loading) {
        loading = true;
      } else if (_access.error != null) {
        rows.add(
          _boxed(
            _InlineError(
              'No se pudieron cargar los accesos por autorizar.',
              onRetry: () => _retry(_loadAccess),
            ),
          ),
        );
      } else {
        // Las solicitudes propias las resuelve otra persona (nadie aprueba la suya).
        final own = _p.ownRequesterId;
        final pending = [
          for (final a in _access.value!)
            if (a.doctorUserId != own) a,
        ];
        if (pending.isNotEmpty) {
          final first = pending.first;
          final who = first.patientName.isEmpty ? 'un paciente' : first.patientName;
          items.add(
            UiListItem(
              leading: const UiIconBox(icon: Icons.verified_user_rounded, tone: UiTone.warning),
              title: 'Accesos por autorizar',
              detail: '${first.doctorLabel} pide ver el expediente de $who',
              trailing: UiStatusChip('${pending.length}', tone: UiTone.warning),
              chevron: true,
              onTap: () => widget.onGo('/clinical/access-requests'),
            ),
          );
        }
      }
    }
    if (_p.seesReferrals) {
      if (_referrals.loading) {
        loading = true;
      } else if (_referrals.error != null) {
        rows.add(
          _boxed(
            _InlineError(
              'No se pudieron cargar las interconsultas.',
              onRetry: () => _retry(_loadReferrals),
            ),
          ),
        );
      } else if (_referrals.value!.isNotEmpty) {
        final pending = _referrals.value!;
        items.add(
          UiListItem(
            leading: const UiIconBox(icon: Icons.forum_rounded, tone: UiTone.info),
            title: 'Interconsultas por responder',
            detail: _clip(pending.first.reason),
            trailing: UiStatusChip('${pending.length}', tone: UiTone.info),
            chevron: true,
            onTap: () => widget.onGo('/interconsultas'),
          ),
        );
      }
    }

    final hasContent = notice != null || items.isNotEmpty || rows.isNotEmpty;
    if (!hasContent && !loading) return null;

    final divider = Container(height: 1, color: uiSubtleBorder(colors));
    final children = <Widget>[
      ?notice,
      if (items.isNotEmpty)
        UiCard(
          padding: EdgeInsets.zero,
          clip: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < items.length; i++) ...[if (i > 0) divider, items[i]],
            ],
          ),
        ),
      ...rows,
      if (!hasContent) _boxed(const _Placeholder(rows: 1)),
    ];
    return UiSection(
      title: 'Requiere atención',
      bare: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            children[i],
          ],
        ],
      ),
    );
  }

  String _alertBody(PanicAlert first, int extra) {
    final parts = <String>[
      _ago(first.createdAt),
      if ((first.message ?? '').trim().isNotEmpty) '«${_clip(first.message!.trim())}»',
      if (extra > 0)
        first.patientName.isEmpty ? 'y $extra más' : '${first.patientName} y $extra más',
    ];
    return parts.join(' · ');
  }

  // ── citas de hoy ──

  Widget _todaySection(BuildContext context) {
    final own = _p.ownAgendaOnly;
    final Widget content;
    if (_appointments.loading) {
      content = const _Placeholder(rows: 3);
    } else if (_appointments.error != null) {
      content = _InlineError(
        'No se pudieron cargar las citas de hoy.',
        onRetry: () => _retry(_loadAppointments),
      );
    } else {
      // Las canceladas liberaron su horario: no cuentan en el día.
      final list = [
        for (final a in _appointments.value!)
          if (a.status != 'CANCELLED') a,
      ];
      if (list.isEmpty) {
        content = Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.event_available_rounded, size: 18, color: context.ui.colors.textTertiary),
              const SizedBox(width: 8),
              Text('Sin citas para hoy', style: context.ui.text.support),
            ],
          ),
        );
      } else {
        final divider = Container(height: 1, color: uiSubtleBorder(context.ui.colors));
        content = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < list.length; i++) ...[
              if (i > 0) divider,
              _AppointmentRow(
                appointment: list[i],
                showDoctor: !own,
                canEnter: _p.isDoctor && list[i].doctorUserId == _p.userId,
                onEnter: () =>
                    joinVideoRoom(context, widget.source.joinRoom(_org, list[i].appointmentId)),
              ),
            ],
          ],
        );
      }
    }
    return UiSection(
      title: own ? 'Tus citas de hoy' : 'Citas de hoy',
      action: UiButton(
        label: 'Ver agenda',
        variant: UiButtonVariant.text,
        size: UiButtonSize.sm,
        onPressed: () => widget.onGo('/agenda'),
      ),
      child: content,
    );
  }

  // ── cifras ──

  Widget _figuresSection(BuildContext context) {
    final Widget content;
    final d = _figures.value;
    if (_figures.loading) {
      content = const _Placeholder(rows: 1);
    } else if (_figures.error != null || d == null) {
      content = _InlineError(
        'No se pudieron cargar las cifras.',
        onRetry: () => _retry(_loadFigures),
      );
    } else {
      final attended = d.count('ATTENDED');
      content = IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: _Figure(
                value: '${d.appointments}',
                label: 'Citas',
                detail: attended > 0 ? '$attended atendidas' : null,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _Figure(value: '${d.newPatients}', label: 'Pacientes nuevos'),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _Figure(value: '${d.count('NO_SHOW')}', label: 'No asistieron'),
            ),
          ],
        ),
      );
    }
    return UiSection(
      title: 'Últimos 30 días',
      bare: true,
      action: UiButton(
        label: 'Indicadores',
        variant: UiButtonVariant.text,
        size: UiButtonSize.sm,
        onPressed: () => widget.onGo('/indicadores'),
      ),
      child: _figures.loading || _figures.error != null || d == null
          ? UiCard(padding: EdgeInsets.zero, child: content)
          : content,
    );
  }

  // ── crear ──

  Widget? _createSection(BuildContext context) {
    final actions = <_CreateAction>[
      if (_p.canCreateAppointment)
        _CreateAction(Icons.edit_calendar_rounded, 'Nueva cita', '/agenda'),
      if (_p.canRegisterPatient)
        _CreateAction(Icons.person_add_alt_1_rounded, 'Registrar paciente', '/patients'),
      if (_p.canWriteNote)
        _CreateAction(Icons.note_add_rounded, 'Nota clínica', '/clinical/my-patients'),
      if (_p.isNurse) _CreateAction(Icons.monitor_heart_rounded, 'Registrar signos', '/patients'),
      if (_p.canInvite) _CreateAction(Icons.group_add_rounded, 'Invitar al equipo', '/memberships'),
    ];
    if (actions.isEmpty) return null;
    return UiSection(
      title: 'Crear',
      bare: true,
      child: LayoutBuilder(
        builder: (context, box) {
          final w = (box.maxWidth - 10) / 2;
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final a in actions)
                SizedBox(
                  width: w,
                  child: _CreateTile(action: a, onTap: () => widget.onGo(a.route)),
                ),
            ],
          );
        },
      ),
    );
  }
}

Widget _boxed(Widget child) => UiCard(padding: EdgeInsets.zero, child: child);

String _clip(String s, [int max = 80]) {
  final t = s.trim().replaceAll(RegExp(r'\s+'), ' ');
  return t.length <= max ? t : '${t.substring(0, max - 1)}…';
}

/// «Hace 4 min».
String _ago(DateTime? at) {
  if (at == null) return 'Hace un momento';
  final diff = DateTime.now().difference(at);
  if (diff.inMinutes < 1) return 'Hace menos de 1 min';
  if (diff.inMinutes < 60) return 'Hace ${diff.inMinutes} min';
  if (diff.inHours < 24) return 'Hace ${diff.inHours} h';
  return 'Hace ${diff.inDays} d';
}

class _SetupStep {
  const _SetupStep(
    this.icon,
    this.title,
    this.detail, {
    required this.done,
    this.optional = false,
    this.action,
    this.route,
  });

  final IconData icon;
  final String title;
  final String detail;
  final bool done;
  final bool optional;
  final String? action;
  final String? route;
}

class _CreateAction {
  const _CreateAction(this.icon, this.label, this.route);

  final IconData icon;
  final String label;
  final String route;
}

class _CreateTile extends StatelessWidget {
  const _CreateTile({required this.action, required this.onTap});

  final _CreateAction action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => UiCard(
    padding: const EdgeInsets.all(12),
    radius: 16,
    onTap: onTap,
    semanticLabel: action.label,
    child: Row(
      children: [
        UiIconBox(icon: action.icon, size: 34),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            action.label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: context.ui.text.item.copyWith(fontSize: 14),
          ),
        ),
      ],
    ),
  );
}

class _Figure extends StatelessWidget {
  const _Figure({required this.value, required this.label, this.detail});

  final String value;
  final String label;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final text = context.ui.text;
    return UiCard(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
      radius: 16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: text.figure.copyWith(fontSize: 26)),
          const SizedBox(height: 6),
          Text(label, style: text.support.copyWith(fontSize: 12.5, color: context.ui.colors.text)),
          if (detail != null) Text(detail!, style: text.meta.copyWith(fontSize: 11.5)),
        ],
      ),
    );
  }
}

class _AppointmentRow extends StatelessWidget {
  const _AppointmentRow({
    required this.appointment,
    required this.showDoctor,
    required this.canEnter,
    required this.onEnter,
  });

  final Appointment appointment;
  final bool showDoctor;
  final bool canEnter;
  final VoidCallback onEnter;

  @override
  Widget build(BuildContext context) {
    final a = appointment;
    final text = context.ui.text;
    final video = a.modality == 'VIDEOCONSULTA';
    // Atendida o sin asistencia: ya pasó, se atenúa.
    final past = a.status == 'ATTENDED' || a.status == 'NO_SHOW';
    final status = appointmentStatusInfo[a.status] ?? (a.status, UiTone.neutral);
    final service = [
      a.serviceName,
      if (showDoctor && a.doctorLabel.isNotEmpty) a.doctorLabel,
    ].join(' · ');
    final row = UiListItem(
      leading: SizedBox(
        width: 40,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(a.time, style: text.item.copyWith(fontSize: 14.5)),
            ),
            Text(a.endTime, style: text.meta.copyWith(fontSize: 11.5)),
          ],
        ),
      ),
      title: a.patientName.isEmpty ? 'Paciente' : a.patientName,
      detail: service,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (video) ...[
            Icon(Icons.videocam_rounded, size: 16, color: context.ui.colors.textTertiary),
            const SizedBox(width: 6),
          ],
          UiStatusChip.fromLabel(status),
        ],
      ),
      footer: [
        if (canEnter && isJoinableVideo(a))
          UiButton(
            label: 'Entrar a la sala',
            icon: Icons.videocam_rounded,
            size: UiButtonSize.sm,
            onPressed: onEnter,
          ),
      ],
    );
    return past ? Opacity(opacity: 0.6, child: row) : row;
  }
}

/// Aviso compacto de error de una sola sección, con «Reintentar».
class _InlineError extends StatelessWidget {
  const _InlineError(this.message, {required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: Row(
      children: [
        Icon(Icons.error_outline_rounded, size: 18, color: context.ui.colors.danger),
        const SizedBox(width: 10),
        Expanded(child: Text(message, style: context.ui.text.support)),
        const SizedBox(width: 8),
        UiButton(
          label: 'Reintentar',
          variant: UiButtonVariant.text,
          size: UiButtonSize.sm,
          onPressed: onRetry,
        ),
      ],
    ),
  );
}

/// Esqueleto ligero mientras llega una sección.
class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.rows});

  final int rows;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: Column(
      children: [
        for (var i = 0; i < rows; i++) ...[
          if (i > 0) const SizedBox(height: 14),
          const SizedBox(height: 40, child: UiShimmer(radius: 12)),
        ],
      ],
    ),
  );
}
