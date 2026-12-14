import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../memberships/domain/repositories/memberships_repository.dart';
import '../../../organizations/presentation/cubits/organizations_cubit.dart';
import '../../../organizations/presentation/cubits/organizations_state.dart';
import '../../../patients/presentation/components/patient_dialogs.dart'
    show activeOrganizationId, pickOption;
import '../../../scheduling/presentation/components/appointment_widgets.dart' show dayMonth;
import '../../domain/administration_models.dart';
import '../../infrastructure/administration_repository.dart';
import '../../infrastructure/download/download.dart';

// ─────────────────────────── etiquetas ───────────────────────────

const _weekdays = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];

String _two(int n) => n.toString().padLeft(2, '0');
String _clock(DateTime d) => '${_two(d.hour)}:${_two(d.minute)}';

/// «Hoy, 27 nov», «Ayer, 26 nov» o «Lunes, 24 nov».
String auditDayLabel(DateTime day, DateTime now) {
  final d = DateTime(day.year, day.month, day.day);
  final diff = DateTime(now.year, now.month, now.day).difference(d).inDays;
  final name = switch (diff) {
    0 => 'Hoy',
    1 => 'Ayer',
    _ => _weekdays[d.weekday - 1],
  };
  return '$name, ${dayMonth(d)}${d.year == now.year ? '' : ' ${d.year}'}';
}

/// Sobre qué fue un registro, en palabras: el servidor manda el id del recurso
/// (`pat_…`, `apt_…`, `AUDIT#2026-11-27`). Null si no se sabe decirlo.
String? auditResourceLabel(String resource) {
  final r = resource.trim();
  if (r.isEmpty) return null;
  if (r.startsWith('AUDIT#')) {
    final d = DateTime.tryParse(r.substring(6));
    return d == null ? 'Registros de auditoría' : 'Registros del ${dayMonth(d)}';
  }
  if (r == 'HISTORIAL') return 'Historial clínico';
  if (r == 'SIGNOS_VITALES') return 'Signos vitales';
  const prefixes = {
    'pat_': 'Ficha de un paciente',
    'apt_': 'Una cita',
    'usr_': 'Una cuenta',
    'usr-': 'Una cuenta',
    'org_': 'La clínica',
    'pay_': 'Un pago',
    'note_': 'Una nota clínica',
    'vit_': 'Una toma de signos',
    'ref_': 'Una interconsulta',
    'inv_': 'Una invitación al equipo',
    'srv_': 'Un servicio',
    'rul_': 'Un horario',
    'blk_': 'Un bloqueo de agenda',
    'att_': 'Un adjunto',
  };
  for (final e in prefixes.entries) {
    if (r.startsWith(e.key)) return e.value;
  }
  return null;
}

/// Por qué se negó, en palabras.
String auditDenialLabel(String? reason) => switch (reason) {
  null || '' => 'No tenía permiso para hacerlo',
  'SIN_CAPACIDAD' => 'Le falta el permiso para hacerlo',
  'SIN_ACCESO_VIGENTE' => 'No tenía un acceso vigente al expediente',
  'NO_ES_MIEMBRO' || 'SIN_MEMBRESIA' => 'No es parte del equipo de la clínica',
  'MEMBRESIA_SUSPENDIDA' => 'Su acceso a la clínica está suspendido',
  final r => r[0] + r.substring(1).toLowerCase().replaceAll('_', ' '),
};

/// Nombre de un dato del registro. Los ids van a «Datos técnicos».
String auditDetailLabel(String key) => switch (key) {
  'motivo' || 'reason' => 'Motivo',
  'fecha' || 'date' => 'Día',
  'filas' || 'rows' => 'Filas',
  'status' || 'estado' => 'Estado',
  'action' => 'Acción',
  'channel' => 'Canal',
  _ => key[0].toUpperCase() + key.substring(1).replaceAll('_', ' '),
};

bool _technical(String key) =>
    key.endsWith('_id') || key.endsWith('Id') || key == 'idempotency_key';

IconData auditIcon(AuditRecord r) {
  final a = r.action;
  if (r.denied) return Icons.gpp_maybe_outlined;
  if (a == 'AuditExported') return Icons.file_download_outlined;
  if (a.contains('Viewed') || a.contains('Downloaded')) return Icons.visibility_outlined;
  if (a.startsWith('Prescription')) return Icons.medication_outlined;
  if (a.startsWith('VideoRoom')) return Icons.videocam_outlined;
  if (a.startsWith('ClinicalNote') || a.startsWith('Attachment')) {
    return Icons.description_outlined;
  }
  if (a.startsWith('Appointment') || a.startsWith('Availability') || a == 'ServiceSaved') {
    return Icons.event_outlined;
  }
  if (a.startsWith('Payment')) return Icons.credit_card_outlined;
  if (a.startsWith('PanicAlert') || a == 'PanicRecipientsUpdated') {
    return Icons.notifications_active_outlined;
  }
  if (a.startsWith('Patient') || a == 'GuardianChanged' || a == 'EnrollmentStatusChanged') {
    return Icons.person_outline_rounded;
  }
  if (a.startsWith('Member') || a.startsWith('StaffInvitation')) return Icons.group_outlined;
  if (a.contains('Access')) return Icons.lock_outline_rounded;
  return Icons.history_rounded;
}

// ─────────────────────────── página ───────────────────────────

enum _Mode { day, actor }

/// Auditoría de la clínica (HU-051, HU-052): por día o por persona, con filtros, paginada y
/// exportable a CSV. Cada registro trae referencias (qué, quién, cuándo y con qué
/// resultado), nunca el contenido clínico.
class AuditTrailPage extends StatefulWidget {
  const AuditTrailPage({super.key, this.now});

  /// Para las pruebas.
  final DateTime Function()? now;

  @override
  State<AuditTrailPage> createState() => _AuditPageState();
}

class _AuditPageState extends State<AuditTrailPage> {
  final _repo = serviceLocator<AdministrationRepository>();
  _Mode _mode = _Mode.day;
  late DateTime _day = _today;
  String? _result;
  String _action = '';
  String? _actorId;
  String _actorLabel = '';
  int _days = 7;
  Map<String, String>? _members;
  String? _exportNext;
  int _exportPart = 1;

  DateTime get _now => widget.now?.call() ?? DateTime.now();
  DateTime get _today => DateTime(_now.year, _now.month, _now.day);

  AuditFilters get _filters =>
      AuditFilters(action: _action.isEmpty ? null : _action, result: _result);

  Future<AppResult<AuditPage>> _fetch(String org, AuditFilters filters, String? token) {
    if (_mode == _Mode.day) {
      return _repo.byDay(org, day: _day, filters: filters, nextToken: token);
    }
    return _repo.byActor(
      org,
      _actorId!,
      from: _today.subtract(Duration(days: _days - 1)),
      to: _today,
      filters: filters,
      nextToken: token,
    );
  }

  void _resetExport() {
    _exportNext = null;
    _exportPart = 1;
  }

  void _openActor(String id, String label) {
    setState(() {
      _mode = _Mode.actor;
      _actorId = id;
      _actorLabel = label;
      _action = '';
    });
    _ensureMembers();
  }

  void _ensureMembers() {
    final org = activeOrganizationId(context);
    if (_members == null && org != null) _loadMembers(org);
  }

  Future<void> _loadMembers(String org) async {
    _members ??= {};
    final result = await serviceLocator<MembershipsRepository>().getMembers(
      organizationId: org,
      limit: 100,
    );
    if (!mounted) return;
    if (result case Success(value: final page)) {
      setState(() {
        _members = {
          for (final m in page.items)
            m.userId: m.fullName.isNotEmpty
                ? m.fullName
                : (m.email.isNotEmpty ? m.email : m.userId),
        };
      });
    }
  }

  Future<void> _pickActor(String org) async {
    final options = {
      ...?_members,
      if (_actorId != null && !(_members?.containsKey(_actorId) ?? false)) _actorId!: _actorLabel,
    };
    if (options.isEmpty) {
      showUiToast(
        context,
        'No pudimos leer el equipo',
        subtitle: 'Toca a quien actuó en la vista por día para ver su actividad.',
        icon: Icons.info_outline_rounded,
        tone: UiTone.info,
      );
      return;
    }
    final picked = await pickOption(
      context,
      title: 'Ver la actividad de',
      options: options,
      selected: _actorId,
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    _openActor(picked, options[picked] ?? picked);
  }

  Future<void> _pickDay() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(_now.year - 5),
      lastDate: _today,
      helpText: 'Día de la auditoría',
    );
    if (picked != null && mounted) {
      setState(() {
        _day = picked;
        _resetExport();
      });
    }
  }

  Future<void> _openFilters(String org) async {
    final applied = await showUiSheet<(String?, String)>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      desktopPlacement: UiSheetPlacement.side,
      builder: (_) => _FiltersSheet(
        result: _result,
        action: _action,
        scanFor: (result, token) => _fetch(org, AuditFilters(result: result), token),
      ),
    );
    if (applied == null || !mounted) return;
    setState(() {
      _result = applied.$1;
      _action = applied.$2;
      _resetExport();
    });
  }

  Future<void> _export(String org) async {
    final done = await showUiSheet<AuditExport>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      desktopPlacement: UiSheetPlacement.side,
      builder: (_) => _ExportSheet(
        day: _day,
        filters: _filtersLabel,
        part: _exportPart,
        run: () => _repo.export(org, day: _day, filters: _filters, nextToken: _exportNext),
      ),
    );
    if (done == null || !mounted) return;
    final name = _exportPart == 1
        ? done.filename
        : done.filename.replaceFirst('.csv', '-parte$_exportPart.csv');
    final saved = await saveTextFile(name, done.content, done.contentType);
    if (!mounted) return;
    if (!saved) {
      await Clipboard.setData(ClipboardData(text: done.content));
      if (!mounted) return;
      showUiToast(
        context,
        'No se pudo guardar el archivo',
        subtitle: 'Copiamos el CSV al portapapeles.',
        icon: Icons.content_copy_rounded,
        tone: UiTone.warning,
      );
    } else {
      showUiToast(
        context,
        'Descargaste $name',
        subtitle: done.nextToken == null
            ? '${done.rows} registros · la exportación quedó en la auditoría.'
            : '${done.rows} registros. Hay más: exporta otra vez para la parte ${_exportPart + 1}.',
      );
    }
    setState(() {
      _exportNext = done.nextToken;
      _exportPart = done.nextToken == null ? 1 : _exportPart + 1;
    });
  }

  List<String> get _filtersLabel => [
    if (_result == 'PERMITIDO') 'Permitidos',
    if (_result == 'DENEGADO') 'Denegados',
    if (_action.isNotEmpty) auditActionLabel(_action),
  ];

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final wide = context.uiWide;
    final pad = context.uiPagePad;
    return BlocBuilder<OrganizationsCubit, OrganizationsState>(
      builder: (context, _) {
        final org = activeOrganizationId(context);
        if (org == null) return const Center(child: CircularProgressIndicator());
        final chips = _filtersLabel;
        final filtersButton = _FiltersButton(count: chips.length, onTap: () => _openFilters(org));
        final controls = _mode == _Mode.day
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: wide ? 300 : double.infinity),
                          child: _DayStepper(
                            label: auditDayLabel(_day, _now),
                            onPrev: () => setState(() {
                              _day = _day.subtract(const Duration(days: 1));
                              _resetExport();
                            }),
                            onNext: _day.isBefore(_today)
                                ? () => setState(() {
                                    _day = _day.add(const Duration(days: 1));
                                    _resetExport();
                                  })
                                : null,
                            onPick: _pickDay,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      filtersButton,
                    ],
                  ),
                  if (chips.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    _Chips(
                      chips: chips,
                      onClear: () => setState(() {
                        _result = null;
                        _action = '';
                        _resetExport();
                      }),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Text('El día va en hora UTC · los más recientes primero', style: ui.text.meta),
                ],
              )
            : _ActorControls(
                wide: wide,
                actorLabel: _actorId == null ? null : _actorLabel,
                days: _days,
                onPick: () => _pickActor(org),
                onDays: (d) => setState(() => _days = d),
                filters: _actorId == null ? null : filtersButton,
                chips: chips.isEmpty
                    ? null
                    : _Chips(
                        chips: chips,
                        onClear: () => setState(() {
                          _result = null;
                          _action = '';
                        }),
                      ),
              );
        final listKey = _mode == _Mode.day
            ? 'day/$org/${isoDay(_day)}/$_result/$_action'
            : 'actor/$org/$_actorId/$_days/$_result/$_action';
        return ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            UiScreenHeader(
              title: 'Auditoría',
              subtitle:
                  'Quién hizo qué en la clínica. Nadie puede cambiarla y no muestra '
                  'contenido clínico.',
              actions: [
                if (_mode == _Mode.day)
                  UiButton(
                    label: _exportNext == null ? 'Exportar' : 'Exportar parte $_exportPart',
                    icon: Icons.file_download_outlined,
                    variant: UiButtonVariant.secondary,
                    size: UiButtonSize.sm,
                    onPressed: () => _export(org),
                  ),
              ],
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: Alignment.topLeft,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: wide ? 320 : double.infinity),
                      child: UiSegmentedToggle<_Mode>.raised(
                        segments: const [
                          UiSegment(value: _Mode.day, label: 'Por día'),
                          UiSegment(value: _Mode.actor, label: 'Por persona'),
                        ],
                        value: _mode,
                        onChanged: (m) {
                          setState(() {
                            _mode = m;
                            _action = '';
                          });
                          if (m == _Mode.actor) _ensureMembers();
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  controls,
                  const SizedBox(height: 18),
                  if (_mode == _Mode.actor && _actorId == null)
                    const UiCard(
                      padding: EdgeInsets.zero,
                      child: UiEmptyState(
                        icon: Icons.group_outlined,
                        title: 'Elige a una persona',
                        body:
                            'Verás todo lo que hizo en la clínica: qué expedientes abrió, '
                            'qué recetas emitió y qué cambió.',
                      ),
                    )
                  else
                    _RecordList(
                      key: ValueKey(listKey),
                      byHour: _mode == _Mode.day,
                      showActor: _mode == _Mode.day,
                      now: _now,
                      load: (token) => _fetch(org, _filters, token),
                      onOpen: (r) => _openRecord(r),
                    ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _openRecord(AuditRecord r) async {
    final actor = await showUiSheet<bool>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      desktopPlacement: UiSheetPlacement.side,
      builder: (_) => AuditRecordSheet(record: r, now: _now),
    );
    if (actor == true && mounted && r.actorId.isNotEmpty) _openActor(r.actorId, r.actorLabel);
  }
}

// ─────────────────────────── controles ───────────────────────────

class _DayStepper extends StatelessWidget {
  const _DayStepper({
    required this.label,
    required this.onPrev,
    required this.onNext,
    required this.onPick,
  });

  final String label;
  final VoidCallback onPrev;
  final VoidCallback? onNext;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    Widget arrow(IconData icon, String label, VoidCallback? onTap) => UiPressable(
      onTap: onTap,
      semanticLabel: label,
      scale: 0.9,
      focusRadius: BorderRadius.circular(20),
      child: SizedBox(
        width: 40,
        height: 40,
        child: Icon(
          icon,
          size: 20,
          color: onTap == null ? c.textTertiary.withValues(alpha: 0.5) : c.text,
        ),
      ),
    );
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: ui.shape.pillRadius,
        border: Border.all(color: c.border),
      ),
      child: Row(
        children: [
          arrow(Icons.chevron_left_rounded, 'Día anterior', onPrev),
          Expanded(
            child: UiPressable(
              onTap: onPick,
              semanticLabel: 'Elegir el día: $label',
              scale: 0.98,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.calendar_today_rounded, size: 15, color: c.textSecondary),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ui.text.item.copyWith(fontSize: 14),
                    ),
                  ),
                ],
              ),
            ),
          ),
          arrow(Icons.chevron_right_rounded, 'Día siguiente', onNext),
        ],
      ),
    );
  }
}

class _FiltersButton extends StatelessWidget {
  const _FiltersButton({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    return UiPressable(
      onTap: onTap,
      semanticLabel: count == 0 ? 'Filtros' : 'Filtros, $count activos',
      focusRadius: ui.shape.pillRadius,
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: ui.shape.pillRadius,
          border: Border.all(color: c.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.tune_rounded, size: 17, color: c.text),
            const SizedBox(width: 6),
            Text('Filtros', style: ui.text.item.copyWith(fontSize: 13.5)),
            if (count > 0) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(color: c.primary, borderRadius: ui.shape.pillRadius),
                child: Text(
                  '$count',
                  style: ui.text.meta.copyWith(
                    color: c.onPrimary,
                    fontWeight: FontWeight.w800,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Chips extends StatelessWidget {
  const _Chips({required this.chips, required this.onClear});

  final List<String> chips;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final chip in chips)
          Container(
            padding: const EdgeInsets.fromLTRB(11, 5, 11, 5),
            decoration: BoxDecoration(
              color: UiTone.brand.container(c),
              borderRadius: ui.shape.pillRadius,
            ),
            child: Text(
              chip,
              style: ui.text.meta.copyWith(color: c.primary, fontWeight: FontWeight.w700),
            ),
          ),
        UiButton(
          label: 'Quitar filtros',
          variant: UiButtonVariant.text,
          size: UiButtonSize.sm,
          onPressed: onClear,
        ),
      ],
    );
  }
}

class _ActorControls extends StatelessWidget {
  const _ActorControls({
    required this.wide,
    required this.actorLabel,
    required this.days,
    required this.onPick,
    required this.onDays,
    required this.filters,
    required this.chips,
  });

  final bool wide;
  final String? actorLabel;
  final int days;
  final VoidCallback onPick;
  final ValueChanged<int> onDays;
  final Widget? filters;
  final Widget? chips;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final person = UiSelectField(
      label: 'Persona',
      value: actorLabel,
      placeholder: 'Elige a alguien del equipo',
      icon: Icons.person_outline_rounded,
      onTap: onPick,
    );
    final period = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Periodo', style: ui.text.item.copyWith(fontSize: 13)),
        const SizedBox(height: 6),
        UiSegmentedToggle<int>.raised(
          segments: const [
            UiSegment(value: 1, label: 'Hoy'),
            UiSegment(value: 7, label: '7 días'),
            UiSegment(value: 30, label: '30 días'),
          ],
          value: days,
          onChanged: onDays,
        ),
      ],
    );
    if (actorLabel == null) {
      return Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: wide ? 320 : double.infinity),
          child: person,
        ),
      );
    }
    if (wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              SizedBox(width: 320, child: person),
              const SizedBox(width: 12),
              SizedBox(width: 300, child: period),
              const SizedBox(width: 12),
              ?filters,
            ],
          ),
          if (chips != null) ...[const SizedBox(height: 10), chips!],
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        person,
        const SizedBox(height: 12),
        period,
        const SizedBox(height: 10),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: chips ?? const SizedBox()),
            ?filters,
          ],
        ),
      ],
    );
  }
}

// ─────────────────────────── lista ───────────────────────────

typedef _Loader = Future<AppResult<AuditPage>> Function(String? nextToken);

/// Páginas que se recorren como mucho de una vez: para armar la lista de acciones y para
/// no dejar una página vacía cuando el filtro no coincide en las primeras.
const _maxScanPages = 10;

class _RecordList extends StatefulWidget {
  const _RecordList({
    super.key,
    required this.load,
    required this.onOpen,
    required this.byHour,
    required this.showActor,
    required this.now,
  });

  final _Loader load;
  final ValueChanged<AuditRecord> onOpen;
  final bool byHour;
  final bool showActor;
  final DateTime now;

  @override
  State<_RecordList> createState() => _RecordListState();
}

class _RecordListState extends State<_RecordList> {
  final List<AuditRecord> _items = [];
  String? _next;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// El servidor filtra página por página: si una llega vacía sigue con la próxima (hasta
  /// [_maxScanPages]) en lugar de mostrar «Ver más» sin resultados.
  Future<void> _load() async {
    var pages = 0;
    final before = _items.length;
    _error = null;
    while (true) {
      final result = await widget.load(_next);
      if (!mounted) return;
      pages++;
      switch (result) {
        case Success(value: final page):
          _items.addAll(page.records);
          _next = page.nextToken;
        case FailureResult(failure: final f):
          _error = f.message;
      }
      if (_error != null || _next == null || _items.length > before || pages >= _maxScanPages) {
        break;
      }
    }
    setState(() => _loading = false);
  }

  String _group(AuditRecord r) {
    final at = r.occurredAt;
    if (at == null) return 'Sin hora';
    if (widget.byHour) return '${_two(at.hour)}:00 – ${_two((at.hour + 1) % 24)}:00';
    final label = auditDayLabel(at, widget.now);
    return label.replaceFirst(', ', ' · ');
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    if (_loading && _items.isEmpty) {
      return Column(
        children: [
          for (var i = 0; i < 4; i++)
            const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: SizedBox(height: 64, child: UiShimmer(radius: 18, repeat: true)),
            ),
        ],
      );
    }
    if (_error != null && _items.isEmpty) {
      return UiNotice(
        tone: UiTone.error,
        icon: Icons.error_outline_rounded,
        title: 'No pudimos cargar la auditoría',
        body: _error,
        action: UiButton(
          label: 'Reintentar',
          variant: UiButtonVariant.secondary,
          size: UiButtonSize.sm,
          onPressed: () {
            setState(() => _loading = true);
            _load();
          },
        ),
      );
    }
    if (_items.isEmpty) {
      return UiCard(
        padding: EdgeInsets.zero,
        child: UiEmptyState(
          icon: Icons.history_rounded,
          title: 'Sin registros',
          body: _next == null
              ? 'No hay registros con estos filtros.'
              : 'Las primeras páginas no trajeron coincidencias; puede haber más.',
          action: _next == null
              ? null
              : UiButton(
                  label: 'Buscar más',
                  variant: UiButtonVariant.secondary,
                  size: UiButtonSize.sm,
                  onPressed: () {
                    setState(() => _loading = true);
                    _load();
                  },
                ),
        ),
      );
    }
    final groups = <String, List<AuditRecord>>{};
    for (final r in _items) {
      (groups[_group(r)] ??= []).add(r);
    }
    final wide = context.uiWide;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (wide)
          _RecordTable(groups: groups, showActor: widget.showActor, onOpen: widget.onOpen)
        else
          for (final e in groups.entries) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 8, top: 4),
              child: Text(e.key.toUpperCase(), style: ui.text.group),
            ),
            UiItemList(
              children: [
                for (final r in e.value)
                  AuditRecordRow(
                    record: r,
                    showActor: widget.showActor,
                    onTap: () => widget.onOpen(r),
                  ),
              ],
            ),
            const SizedBox(height: 16),
          ],
        if (_next != null)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Center(
              child: UiButton(
                label: 'Ver más',
                variant: UiButtonVariant.secondary,
                size: UiButtonSize.sm,
                loading: _loading,
                onPressed: () {
                  setState(() => _loading = true);
                  _load();
                },
              ),
            ),
          ),
      ],
    );
  }
}

/// Un registro: qué pasó, quién y a qué hora. Sólo «Denegado» se marca.
class AuditRecordRow extends StatelessWidget {
  const AuditRecordRow({
    super.key,
    required this.record,
    required this.onTap,
    this.showActor = true,
  });

  final AuditRecord record;
  final VoidCallback onTap;
  final bool showActor;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final r = record;
    final about = auditResourceLabel(r.resource);
    final detail = [if (showActor) r.actorLabel, ?about].join(' · ');
    return UiListItem(
      title: auditActionLabel(r.action),
      leading: UiIconBox(
        icon: auditIcon(r),
        tone: r.denied ? UiTone.error : UiTone.neutral,
        size: 36,
      ),
      trailing: r.occurredAt == null
          ? null
          : Text(_clock(r.occurredAt!), style: ui.text.meta.copyWith(fontSize: 13)),
      detail: detail.isEmpty ? null : detail,
      body: r.denied
          ? Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  const UiStatusChip('Denegado', tone: UiTone.error, dot: true),
                  Text(auditDenialLabel(r.details['motivo']), style: ui.text.meta),
                ],
              ),
            )
          : null,
      onTap: onTap,
    );
  }
}

class _RecordTable extends StatelessWidget {
  const _RecordTable({required this.groups, required this.showActor, required this.onOpen});

  final Map<String, List<AuditRecord>> groups;
  final bool showActor;
  final ValueChanged<AuditRecord> onOpen;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    Widget row(List<Widget> cells) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: cells),
    );
    final head = ui.text.meta;
    return UiItemList(
      header: Container(
        color: c.surfaceAlt,
        child: row([
          SizedBox(width: 72, child: Text('Hora', style: head)),
          Expanded(flex: 5, child: Text('Qué pasó', style: head)),
          if (showActor) Expanded(flex: 3, child: Text('Quién', style: head)),
          SizedBox(width: 130, child: Text('Resultado', style: head)),
        ]),
      ),
      children: [
        for (final e in groups.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: Text(e.key.toUpperCase(), style: ui.text.group),
          ),
          for (final r in e.value)
            UiPressable(
              onTap: () => onOpen(r),
              scale: 0.995,
              focusRadius: BorderRadius.zero,
              semanticLabel: '${auditActionLabel(r.action)}, ${r.actorLabel}',
              child: row([
                SizedBox(
                  width: 72,
                  child: Text(
                    r.occurredAt == null ? '' : _clock(r.occurredAt!),
                    style: ui.text.support,
                  ),
                ),
                Expanded(
                  flex: 5,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            auditIcon(r),
                            size: 17,
                            color: r.denied ? c.danger : c.textSecondary,
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              auditActionLabel(r.action),
                              style: ui.text.item.copyWith(fontSize: 14.5),
                            ),
                          ),
                        ],
                      ),
                      if (auditResourceLabel(r.resource) case final about?)
                        Padding(
                          padding: const EdgeInsets.only(left: 27),
                          child: Text(about, style: ui.text.meta),
                        ),
                    ],
                  ),
                ),
                if (showActor)
                  Expanded(
                    flex: 3,
                    child: Text(r.actorLabel, style: ui.text.body.copyWith(color: c.text)),
                  ),
                SizedBox(
                  width: 130,
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: r.denied
                        ? const UiStatusChip('Denegado', tone: UiTone.error, dot: true)
                        : Text('Permitido', style: ui.text.support),
                  ),
                ),
              ]),
            ),
        ],
      ],
    );
  }
}

// ─────────────────────────── hojas ───────────────────────────

/// El detalle de un registro. Devuelve true si se quiere ver la actividad de quien actuó.
class AuditRecordSheet extends StatelessWidget {
  const AuditRecordSheet({super.key, required this.record, required this.now});

  final AuditRecord record;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final r = record;
    final at = r.occurredAt;
    final about = auditResourceLabel(r.resource);
    final plain = {
      for (final e in r.details.entries)
        if (!_technical(e.key) && e.key != 'motivo') e.key: e.value,
    };
    final technical = {
      if (r.ipAddress.isNotEmpty) 'IP': r.ipAddress,
      if (r.correlationId.isNotEmpty) 'Correlación': r.correlationId,
      if (r.eventId.isNotEmpty) 'Registro': r.eventId,
      if (r.resource.isNotEmpty) 'Recurso': r.resource,
      for (final e in r.details.entries)
        if (_technical(e.key)) auditDetailLabel(e.key): e.value,
    };
    Widget line(String label, String value, {bool mono = false}) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 112, child: Text(label, style: ui.text.support)),
          Expanded(
            child: SelectableText(
              value,
              textAlign: TextAlign.end,
              style: mono
                  ? ui.text.meta.copyWith(
                      fontFamily: 'monospace',
                      fontSize: 12.5,
                      color: ui.colors.text,
                    )
                  : ui.text.body.copyWith(color: ui.colors.text, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    return UiSheet(
      title: auditActionLabel(r.action),
      subtitle: [r.actorLabel, if (at != null) _clock(at)].join(' · '),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (r.denied) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                UiIconBox(icon: auditIcon(r), tone: UiTone.error, size: 44),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const UiStatusChip('Denegado', tone: UiTone.error, dot: true),
                      const SizedBox(height: 6),
                      Text(
                        '${auditDenialLabel(r.details['motivo'])}. No se mostró nada protegido.',
                        style: ui.text.body,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
          ],
          UiItemList(
            children: [
              line('Quién', r.actorLabel),
              if (at != null)
                line('Cuándo', '${auditDayLabel(at, now)} · ${_clock(at)}:${_two(at.second)}'),
              line('Resultado', r.denied ? 'Denegado' : 'Permitido'),
              ?(about == null ? null : line('Sobre', about)),
              if (!r.denied && r.details['motivo'] != null) line('Motivo', r.details['motivo']!),
              for (final e in plain.entries) line(auditDetailLabel(e.key), e.value),
            ],
          ),
          if (r.actorId.isNotEmpty) ...[
            const SizedBox(height: 14),
            UiButton(
              label: 'Ver toda su actividad',
              icon: Icons.arrow_forward_rounded,
              variant: UiButtonVariant.secondary,
              expand: true,
              onPressed: () => Navigator.of(context).pop(true),
            ),
          ],
          if (technical.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text('DATOS TÉCNICOS', style: ui.text.group),
            const SizedBox(height: 8),
            UiItemList(
              children: [for (final e in technical.entries) line(e.key, e.value, mono: true)],
            ),
            const SizedBox(height: 8),
            Text(
              'Sirven para soporte. El registro no se puede modificar ni borrar.',
              style: ui.text.meta,
            ),
          ],
        ],
      ),
    );
  }
}

/// Resultado y acción. Las acciones salen de lo que se está viendo (sin el filtro de
/// acción), con su nombre en español y cuántas hay.
class _FiltersSheet extends StatefulWidget {
  const _FiltersSheet({required this.result, required this.action, required this.scanFor});

  final String? result;
  final String action;
  final Future<AppResult<AuditPage>> Function(String? result, String? token) scanFor;

  @override
  State<_FiltersSheet> createState() => _FiltersSheetState();
}

class _FiltersSheetState extends State<_FiltersSheet> {
  late String? _result = widget.result;
  late String _action = widget.action;
  Map<String, int>? _counts;
  bool _partial = false;
  int _scanId = 0;

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<void> _scan() async {
    final id = ++_scanId;
    setState(() => _counts = null);
    final counts = <String, int>{};
    String? token;
    var pages = 0;
    do {
      final result = await widget.scanFor(_result, token);
      if (!mounted || id != _scanId) return;
      if (result case Success(value: final page)) {
        for (final r in page.records) {
          counts[r.action] = (counts[r.action] ?? 0) + 1;
        }
        token = page.nextToken;
      } else {
        token = null;
      }
      pages++;
    } while (token != null && pages < _maxScanPages);
    setState(() {
      _counts = counts;
      _partial = token != null;
    });
  }

  Future<void> _pickAction() async {
    final counts = _counts;
    if (counts == null) return;
    final actions = counts.keys.toList()
      ..sort((a, b) => auditActionLabel(a).compareTo(auditActionLabel(b)));
    final picked = await pickOption(
      context,
      title: 'Qué pasó',
      emptyLabel: 'Cualquier acción',
      selected: _action,
      options: {
        for (final a in actions) a: '${auditActionLabel(a)} (${counts[a]}${_partial ? '+' : ''})',
        if (_action.isNotEmpty && !counts.containsKey(_action)) _action: auditActionLabel(_action),
      },
    );
    if (picked != null && mounted) setState(() => _action = picked);
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    void result(String? v) {
      if (v == _result) return;
      setState(() => _result = v);
      _scan();
    }

    return UiSheet(
      title: 'Filtrar registros',
      actions: [
        UiButton(
          label: 'Quitar filtros',
          variant: UiButtonVariant.secondary,
          onPressed: () => Navigator.of(context).pop((null, '')),
        ),
        UiButton(label: 'Aplicar', onPressed: () => Navigator.of(context).pop((_result, _action))),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Resultado', style: ui.text.item.copyWith(fontSize: 15)),
          const SizedBox(height: 4),
          UiRadioRow(
            title: 'Todos',
            help: 'Permitidos y denegados.',
            selected: _result == null,
            onTap: () => result(null),
          ),
          UiRadioRow(
            title: 'Permitidos',
            help: 'Lo que se hizo con permiso.',
            selected: _result == 'PERMITIDO',
            onTap: () => result('PERMITIDO'),
            divider: true,
          ),
          UiRadioRow(
            title: 'Denegados',
            help: 'Intentos sin permiso. Ninguno mostró datos.',
            selected: _result == 'DENEGADO',
            onTap: () => result('DENEGADO'),
            divider: true,
          ),
          const SizedBox(height: 18),
          UiSelectField(
            label: 'Qué pasó',
            value: _action.isEmpty ? 'Cualquier acción' : auditActionLabel(_action),
            icon: Icons.history_rounded,
            onTap: _counts == null ? null : _pickAction,
            help: _counts == null
                ? 'Buscando las acciones de lo que estás viendo…'
                : _counts!.isEmpty
                ? 'No hay acciones registradas en lo que estás viendo.'
                : _partial
                ? 'Hay muchos registros: las acciones salen de los más recientes.'
                : 'Sólo las acciones que aparecen en lo que estás viendo.',
          ),
        ],
      ),
    );
  }
}

/// Qué se descarga y con qué filtros. Devuelve la exportación hecha.
class _ExportSheet extends StatefulWidget {
  const _ExportSheet({
    required this.day,
    required this.filters,
    required this.part,
    required this.run,
  });

  final DateTime day;
  final List<String> filters;
  final int part;
  final Future<AppResult<AuditExport>> Function() run;

  @override
  State<_ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends State<_ExportSheet> {
  bool _busy = false;
  String? _error;

  Future<void> _go() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await widget.run();
    if (!mounted) return;
    switch (result) {
      case Success(value: final e):
        Navigator.of(context).pop(e);
      case FailureResult(failure: final f):
        setState(() {
          _busy = false;
          _error = f.message;
        });
    }
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final d = widget.day;
    Widget line(String label, String value) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
      child: Row(
        children: [
          SizedBox(width: 96, child: Text(label, style: ui.text.support)),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: ui.text.body.copyWith(color: ui.colors.text, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
    return UiSheet(
      title: 'Exportar el ${dayMonth(d)}',
      subtitle: 'Un archivo CSV para revisarlo en Excel o entregarlo.',
      actions: [
        UiButton(
          label: 'Descartar',
          variant: UiButtonVariant.secondary,
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
        ),
        UiButton(
          label: widget.part == 1 ? 'Descargar CSV' : 'Descargar parte ${widget.part}',
          icon: Icons.file_download_outlined,
          loading: _busy,
          onPressed: _busy ? null : _go,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UiItemList(
            children: [
              line('Día', '${dayMonth(d)} ${d.year} (hora UTC)'),
              line('Filtros', widget.filters.isEmpty ? 'Ninguno' : widget.filters.join(' · ')),
              if (widget.part > 1) line('Parte', '${widget.part} · de 1000 en 1000'),
            ],
          ),
          const SizedBox(height: 14),
          const UiNotice(
            tone: UiTone.info,
            icon: Icons.info_outline_rounded,
            body:
                'Trae quién, qué, cuándo y los datos técnicos de cada registro, hasta 1000 '
                'por archivo. La exportación también queda en la auditoría.',
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            UiNotice(
              tone: UiTone.error,
              icon: Icons.error_outline_rounded,
              title: 'No se exportó',
              body: _error,
            ),
          ],
        ],
      ),
    );
  }
}
