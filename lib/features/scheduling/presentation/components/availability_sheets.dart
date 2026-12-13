import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../domain/scheduling_models.dart';

/* ───────────── Textos de horario ───────────── */

const diasLargos = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
const diasPlural = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábados', 'domingos'];
const _meses = [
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

String _cap(String s) => s.isEmpty ? s : '${s[0].toUpperCase()}${s.substring(1)}';

/// «lunes a viernes», «todos los días», «sábado», «lunes, miércoles y viernes».
/// [weekdays] va de 1 (lunes) a 7 (domingo), como en el servidor.
String nombraDias(List<int> weekdays) {
  final s = {...weekdays}.toList()..sort();
  if (s.isEmpty) return '';
  if (s.length == 7) return 'todos los días';
  final seguidos = [for (var i = 1; i < s.length; i++) s[i] == s[i - 1] + 1].every((x) => x);
  if (seguidos && s.length > 2) return '${diasLargos[s.first - 1]} a ${diasLargos[s.last - 1]}';
  final n = [for (final d in s) diasLargos[d - 1]];
  return n.length == 1 ? n.first : '${n.sublist(0, n.length - 1).join(', ')} y ${n.last}';
}

/// Lo mismo, para una frase: «de lunes a viernes», «los viernes», «todos los días».
String nombraDiasEnFrase(List<int> weekdays) {
  final s = {...weekdays}.toList()..sort();
  if (s.isEmpty) return '';
  if (s.length == 7) return 'todos los días';
  final seguidos = [for (var i = 1; i < s.length; i++) s[i] == s[i - 1] + 1].every((x) => x);
  if (seguidos && s.length > 2) return 'de ${nombraDias(s)}';
  final n = [for (final d in s) diasPlural[d - 1]];
  return n.length == 1
      ? 'los ${n.first}'
      : 'los ${n.sublist(0, n.length - 1).join(', ')} y ${n.last}';
}

/// «Jueves 24 de diciembre de 2026».
String fechaLarga(DateTime d, {bool year = true}) =>
    '${_cap(diasLargos[d.weekday - 1])} ${d.day} de ${_meses[d.month - 1]}'
    '${year ? ' de ${d.year}' : ''}';

/// «Noviembre 2026».
String mesAnio(DateTime d) => '${_cap(_meses[d.month - 1])} ${d.year}';

/// «jueves 24 de diciembre», para dentro de una frase.
String fechaEnFrase(DateTime d) =>
    '${diasLargos[d.weekday - 1]} ${d.day} de ${_meses[d.month - 1]}';

/// Minutos desde la medianoche de «HH:MM» (acepta 24:00).
int minutos(String hhmm) => int.parse(hhmm.substring(0, 2)) * 60 + int.parse(hhmm.substring(3, 5));

String hhmm(int m) =>
    '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';

/// «7 h 30 min», «4 h», «45 min».
String duracion(int min) {
  final h = min ~/ 60, m = min % 60;
  if (h == 0) return '$m min';
  return m == 0 ? '$h h' : '$h h $m min';
}

/// Tramos de atención de un día (1 = lunes), ya restados los descansos y unidos los que se
/// tocan.
List<(int, int)> tramosDelDia(int weekday, List<AvailabilityRule> rules) {
  final abiertos = <(int, int)>[
    for (final r in rules)
      if (!r.isBreak && r.weekdays.contains(weekday)) (minutos(r.start), minutos(r.end)),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  var tramos = <(int, int)>[];
  for (final t in abiertos) {
    if (tramos.isNotEmpty && t.$1 <= tramos.last.$2) {
      final u = tramos.removeLast();
      tramos.add((u.$1, t.$2 > u.$2 ? t.$2 : u.$2));
    } else {
      tramos.add(t);
    }
  }
  for (final r in rules) {
    if (!r.isBreak || !r.weekdays.contains(weekday)) continue;
    final a = minutos(r.start), b = minutos(r.end);
    tramos = [
      for (final (x, y) in tramos)
        if (b <= x || a >= y) (x, y) else ...[if (a > x) (x, a), if (b < y) (b, y)],
    ];
  }
  return tramos;
}

/// «hora de Ciudad de México» a partir de «America/Mexico_City».
String nombreZona(String tz) {
  const conocidas = {
    'America/Mexico_City': 'Ciudad de México',
    'America/Monterrey': 'Monterrey',
    'America/Cancun': 'Cancún',
    'America/Merida': 'Mérida',
    'America/Tijuana': 'Tijuana',
    'America/Hermosillo': 'Hermosillo',
    'America/Mazatlan': 'Mazatlán',
    'America/Chihuahua': 'Chihuahua',
    'America/Bogota': 'Bogotá',
    'America/Lima': 'Lima',
    'America/Santiago': 'Santiago',
    'America/Argentina/Buenos_Aires': 'Buenos Aires',
    'America/Guatemala': 'Guatemala',
    'America/Costa_Rica': 'Costa Rica',
    'America/El_Salvador': 'El Salvador',
    'America/Panama': 'Panamá',
    'America/New_York': 'Nueva York',
    'Europe/Madrid': 'Madrid',
  };
  final nombre = conocidas[tz] ?? tz.split('/').last.replaceAll('_', ' ');
  return nombre.isEmpty ? '' : 'hora de $nombre';
}

/* ───────────── Selector de hora ───────────── */

/// Hoja con dos ruedas (horas y minutos de 5 en 5). Con [endOfDay] se puede elegir 24:00.
Future<String?> showTimeSheet(
  BuildContext context, {
  required String title,
  required String initial,
  bool endOfDay = false,
}) {
  return showUiSheet<String>(
    context: context,
    isScrollControlled: true,
    builder: (_) => _TimeSheet(title: title, initial: initial, endOfDay: endOfDay),
  );
}

class _TimeSheet extends StatefulWidget {
  const _TimeSheet({required this.title, required this.initial, required this.endOfDay});

  final String title;
  final String initial;
  final bool endOfDay;

  @override
  State<_TimeSheet> createState() => _TimeSheetState();
}

class _TimeSheetState extends State<_TimeSheet> {
  late int _h = minutos(widget.initial) ~/ 60;
  late int _m = (minutos(widget.initial) % 60) ~/ 5;
  late final _hours = FixedExtentScrollController(initialItem: _h);
  late final _minutes = FixedExtentScrollController(initialItem: _m);

  @override
  void dispose() {
    _hours.dispose();
    _minutes.dispose();
    super.dispose();
  }

  String get _value => _h == 24 ? '24:00' : hhmm(_h * 60 + _m * 5);

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final style = ui.text.figure.copyWith(fontSize: 24);
    Widget wheel(
      FixedExtentScrollController c,
      int count,
      String Function(int) label,
      ValueChanged<int> on,
    ) => SizedBox(
      width: 88,
      child: CupertinoPicker(
        scrollController: c,
        itemExtent: 44,
        looping: false,
        selectionOverlay: Container(
          margin: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: ui.colors.primarySoft,
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        onSelectedItemChanged: on,
        children: [for (var i = 0; i < count; i++) Center(child: Text(label(i), style: style))],
      ),
    );
    return UiSheet(
      title: widget.title,
      actions: [
        UiButton(
          label: 'Cancelar',
          variant: UiButtonVariant.secondary,
          onPressed: () => Navigator.of(context).pop(),
        ),
        UiButton(label: 'Listo', onPressed: () => Navigator.of(context).pop(_value)),
      ],
      child: SizedBox(
        height: 200,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            wheel(
              _hours,
              widget.endOfDay ? 25 : 24,
              (i) => i.toString().padLeft(2, '0'),
              (i) => setState(() {
                _h = i;
                if (i == 24 && _m != 0) {
                  _m = 0;
                  _minutes.jumpToItem(0);
                }
              }),
            ),
            Text(':', style: style),
            wheel(
              _minutes,
              _h == 24 ? 1 : 12,
              (i) => (i * 5).toString().padLeft(2, '0'),
              (i) => setState(() => _m = i),
            ),
          ],
        ),
      ),
    );
  }
}

/* ───────────── Agregar al horario ───────────── */

class RuleInput {
  const RuleInput({
    required this.kind,
    required this.weekdays,
    required this.start,
    required this.end,
  });

  /// `DISPONIBLE` (atiende) o `DESCANSO`.
  final String kind;
  final List<int> weekdays;
  final String start;
  final String end;

  bool get isBreak => kind == 'DESCANSO';
}

Future<RuleInput?> showRuleSheet(BuildContext context) => showUiSheet<RuleInput>(
  context: context,
  isScrollControlled: true,
  desktopPlacement: UiSheetPlacement.side,
  builder: (_) => const _RuleSheet(),
);

class _RuleSheet extends StatefulWidget {
  const _RuleSheet();

  @override
  State<_RuleSheet> createState() => _RuleSheetState();
}

class _RuleSheetState extends State<_RuleSheet> {
  String _kind = 'DISPONIBLE';
  final _days = <int>{1, 2, 3, 4, 5};
  String _start = '09:00';
  String _end = '14:00';

  bool get _backwards => minutos(_end) <= minutos(_start);

  Future<void> _pick(bool start) async {
    final v = await showTimeSheet(
      context,
      title: start ? 'Desde' : 'Hasta',
      initial: start ? _start : _end,
      endOfDay: !start,
    );
    if (v != null) setState(() => start ? _start = v : _end = v);
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final days = _days.toList()..sort();
    final reason = _days.isEmpty
        ? 'Elige al menos un día'
        : _backwards
        ? 'Revisa las horas'
        : null;
    final resumen = _kind == 'DESCANSO'
        ? 'Descansarás ${nombraDiasEnFrase(days)} de $_start a $_end; esas horas no se ofrecen.'
        : 'Atenderás ${nombraDiasEnFrase(days)} de $_start a $_end: '
              '${duracion(minutos(_end) - minutos(_start))} cada día.';
    return UiSheet(
      title: 'Agregar al horario',
      subtitle: 'Se repite cada semana.',
      actions: [
        UiButton(
          label: 'Descartar',
          variant: UiButtonVariant.secondary,
          onPressed: () => Navigator.of(context).pop(),
        ),
        UiButton(
          label: 'Agregar al horario',
          expand: !context.uiWide,
          reason: reason,
          onPressed: reason != null
              ? null
              : () => Navigator.of(
                  context,
                ).pop(RuleInput(kind: _kind, weekdays: days, start: _start, end: _end)),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UiSegmentedToggle<String>(
            segments: const [
              UiSegment(value: 'DISPONIBLE', label: 'Atiendo'),
              UiSegment(value: 'DESCANSO', label: 'Descanso'),
            ],
            value: _kind,
            onChanged: (v) => setState(() => _kind = v),
            fontSize: 13.5,
            vPad: 9,
            expand: true,
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Text('Días', style: ui.typography.strong(13, color: ui.colors.text)),
              ),
              UiButton(
                label: 'Lun a Vie',
                variant: UiButtonVariant.text,
                size: UiButtonSize.sm,
                onPressed: () => setState(
                  () => _days
                    ..clear()
                    ..addAll([1, 2, 3, 4, 5]),
                ),
              ),
              UiButton(
                label: 'Todos',
                variant: UiButtonVariant.text,
                size: UiButtonSize.sm,
                onPressed: () => setState(() => _days.addAll([1, 2, 3, 4, 5, 6, 7])),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              for (var d = 1; d <= 7; d++) ...[
                if (d > 1) const SizedBox(width: 6),
                Expanded(
                  child: _DayButton(
                    label: weekdayLabels[d - 1],
                    full: diasLargos[d - 1],
                    selected: _days.contains(d),
                    onTap: () => setState(() => _days.contains(d) ? _days.remove(d) : _days.add(d)),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 20),
          _Hours(
            start: _start,
            end: _end,
            error: _backwards ? 'Termina antes de empezar' : null,
            onPick: _pick,
          ),
          if (reason == null) ...[
            const SizedBox(height: 20),
            UiNotice(
              tone: _kind == 'DESCANSO' ? UiTone.neutral : UiTone.brand,
              icon: _kind == 'DESCANSO'
                  ? Icons.free_breakfast_outlined
                  : Icons.event_available_rounded,
              body: resumen,
            ),
          ],
        ],
      ),
    );
  }
}

/// Botón de día: cuadrado redondeado; marcado se pinta con la marca.
class _DayButton extends StatelessWidget {
  const _DayButton({
    required this.label,
    required this.full,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final String full;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.ui.colors;
    return Semantics(
      selected: selected,
      button: true,
      label: full,
      excludeSemantics: true,
      child: UiPressable(
        onTap: onTap,
        focusRadius: BorderRadius.circular(14),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 46,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? c.primary : c.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: selected ? c.primary : c.border),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                label,
                style: context.ui.typography.strong(
                  13.5,
                  weight: FontWeight.w800,
                  color: selected ? c.onPrimary : c.textSecondary,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Hours extends StatelessWidget {
  const _Hours({required this.start, required this.end, required this.onPick, this.error});

  final String start;
  final String end;
  final String? error;
  final ValueChanged<bool> onPick;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: UiSelectField(
          label: 'Desde',
          value: start,
          icon: Icons.schedule_rounded,
          onTap: () => onPick(true),
        ),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: UiSelectField(
          label: 'Hasta',
          value: end,
          icon: Icons.schedule_rounded,
          error: error,
          onTap: () => onPick(false),
        ),
      ),
    ],
  );
}

/* ───────────── Bloquear o abrir un día ───────────── */

class ExceptionInput {
  const ExceptionInput({required this.date, required this.kind, this.start, this.end, this.reason});

  final DateTime date;

  /// `BLOQUEO` o `DISPONIBLE` (apertura extra).
  final String kind;
  final String? start;
  final String? end;
  final String? reason;

  bool get isBlock => kind == 'BLOQUEO';
}

/// [appointmentsOn] cuenta las citas vigentes de una fecha (entre dos horas, si se dan) para
/// avisar antes de bloquearla; `null` si no se pudo saber.
Future<ExceptionInput?> showExceptionSheet(
  BuildContext context, {
  required bool own,
  required Future<int?> Function(DateTime day, String? start, String? end) appointmentsOn,
}) => showUiSheet<ExceptionInput>(
  context: context,
  isScrollControlled: true,
  desktopPlacement: UiSheetPlacement.side,
  builder: (_) => _ExceptionSheet(own: own, appointmentsOn: appointmentsOn),
);

class _ExceptionSheet extends StatefulWidget {
  const _ExceptionSheet({required this.own, required this.appointmentsOn});

  final bool own;
  final Future<int?> Function(DateTime day, String? start, String? end) appointmentsOn;

  @override
  State<_ExceptionSheet> createState() => _ExceptionSheetState();
}

class _ExceptionSheetState extends State<_ExceptionSheet> {
  String _kind = 'BLOQUEO';
  DateTime? _day;
  bool _allDay = true;
  String _start = '09:00';
  String _end = '14:00';
  final _reason = TextEditingController();
  int? _count;
  int _query = 0;

  bool get _block => _kind == 'BLOQUEO';
  bool get _timed => !_block || !_allDay;
  bool get _backwards => _timed && minutos(_end) <= minutos(_start);

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  /// Vuelve a contar las citas cuando cambia la fecha o el tramo del bloqueo.
  Future<void> _refreshCount() async {
    final day = _day;
    if (day == null || !_block || _backwards) {
      setState(() => _count = null);
      return;
    }
    final q = ++_query;
    final n = await widget.appointmentsOn(day, _timed ? _start : null, _timed ? _end : null);
    if (mounted && q == _query) setState(() => _count = n);
  }

  Future<void> _pickDay() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final d = await showDatePicker(
      context: context,
      initialDate: _day ?? today,
      firstDate: today,
      lastDate: today.add(const Duration(days: 90)),
      helpText: 'Elige la fecha',
    );
    if (d == null) return;
    setState(() => _day = d);
    _refreshCount();
  }

  Future<void> _pickTime(bool start) async {
    final v = await showTimeSheet(
      context,
      title: start ? 'Desde' : 'Hasta',
      initial: start ? _start : _end,
      endOfDay: !start,
    );
    if (v == null) return;
    setState(() => start ? _start = v : _end = v);
    _refreshCount();
  }

  @override
  Widget build(BuildContext context) {
    final reason = _day == null
        ? 'Elige la fecha'
        : _backwards
        ? 'Revisa las horas'
        : null;
    final label = !_block
        ? 'Abrir el día'
        : _allDay
        ? 'Bloquear el día'
        : 'Bloquear esas horas';
    final n = _count ?? 0;
    return UiSheet(
      title: 'Bloquear o abrir un día',
      subtitle: 'Cambia sólo esa fecha; ${widget.own ? 'tu' : 'su'} semana sigue igual.',
      actions: [
        UiButton(
          label: 'Descartar',
          variant: UiButtonVariant.secondary,
          onPressed: () => Navigator.of(context).pop(),
        ),
        UiButton(
          label: label,
          expand: !context.uiWide,
          reason: reason,
          onPressed: reason != null
              ? null
              : () => Navigator.of(context).pop(
                  ExceptionInput(
                    date: _day!,
                    kind: _kind,
                    start: _timed ? _start : null,
                    end: _timed ? _end : null,
                    reason: _reason.text.trim(),
                  ),
                ),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UiSegmentedToggle<String>(
            segments: const [
              UiSegment(value: 'BLOQUEO', label: 'No atiendo'),
              UiSegment(value: 'DISPONIBLE', label: 'Abro extra'),
            ],
            value: _kind,
            onChanged: (v) {
              setState(() => _kind = v);
              _refreshCount();
            },
            fontSize: 13.5,
            vPad: 9,
            expand: true,
          ),
          const SizedBox(height: 20),
          UiSelectField(
            label: 'Fecha',
            value: _day == null ? null : fechaLarga(_day!),
            placeholder: 'Elige la fecha',
            icon: _block ? Icons.event_busy_outlined : Icons.event_available_outlined,
            help: 'Hasta 90 días a partir de hoy.',
            onTap: _pickDay,
          ),
          if (_block) ...[
            const SizedBox(height: 12),
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44),
              child: Row(
                children: [
                  Expanded(child: Text('Todo el día', style: context.ui.text.item)),
                  UiSwitch(
                    value: _allDay,
                    semanticLabel: 'Todo el día',
                    onChanged: (v) {
                      setState(() => _allDay = v);
                      _refreshCount();
                    },
                  ),
                ],
              ),
            ),
          ],
          if (_timed) ...[
            const SizedBox(height: 16),
            _Hours(
              start: _start,
              end: _end,
              error: _backwards ? 'Termina antes de empezar' : null,
              onPick: _pickTime,
            ),
          ],
          const SizedBox(height: 20),
          UiField(
            label: 'Motivo (opcional)',
            controller: _reason,
            hint: 'Por ejemplo, vacaciones',
            textInputAction: TextInputAction.done,
          ),
          if (_block && n > 0) ...[
            const SizedBox(height: 20),
            UiNotice(
              tone: UiTone.warning,
              icon: Icons.event_note_outlined,
              title: widget.own
                  ? 'Ese ${_allDay ? 'día' : 'horario'} tienes $n ${n == 1 ? 'cita' : 'citas'}'
                  : 'Ese ${_allDay ? 'día' : 'horario'} hay $n ${n == 1 ? 'cita' : 'citas'}',
              body: n == 1
                  ? 'Se conserva. Avisa al paciente o reprográmala desde la agenda.'
                  : 'Se conservan. Avísales o reprográmalas desde la agenda.',
            ),
          ],
        ],
      ),
    );
  }
}

/// Cuenta las citas vigentes de [agenda] que caen entre [start] y [end] (o en todo el día).
int? countAppointments(AppResult<Agenda> agenda, {String? start, String? end}) {
  if (agenda is! Success<Agenda>) return null;
  final a = start == null ? 0 : minutos(start), b = end == null ? 24 * 60 : minutos(end);
  var n = 0;
  for (final d in agenda.value.days) {
    for (final c in d.appointments) {
      if (c.status == 'CANCELLED') continue;
      final ini = minutos(c.time), fin = ini + c.durationMin;
      if (fin > a && ini < b) n++;
    }
  }
  return n;
}
