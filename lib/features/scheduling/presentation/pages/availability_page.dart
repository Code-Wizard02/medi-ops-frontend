import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../patients/presentation/components/patient_dialogs.dart' show activeOrganizationId;
import '../../domain/scheduling_models.dart';
import '../../infrastructure/scheduling_repository.dart';
import '../components/availability_sheets.dart';

/// Horario de un médico (HU-024): su semana, los descansos y los días especiales.
///
/// - Los días especiales mandan sobre la semana sólo en esa fecha.
/// - Ningún cambio cancela citas: una cita que ya existe sigue en la agenda aunque quede
///   dentro de un bloqueo; por eso se avisa cuántas hay antes de bloquear.
/// - El médico ve «Tu horario»; quien gestiona citas ve el de otro médico con su nombre.
class AvailabilityPage extends StatefulWidget {
  const AvailabilityPage({super.key, required this.doctorUserId});

  /// Vacío: el horario de quien entró.
  final String doctorUserId;

  @override
  State<AvailabilityPage> createState() => _AvailabilityPageState();
}

class _AvailabilityPageState extends State<AvailabilityPage> {
  final _repo = serviceLocator<SchedulingRepository>();
  Future<AppResult<Availability>>? _future;
  String? _org;
  String _doctor = '';
  bool _own = true;
  String _clinic = '';
  String _doctorName = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  void _start() {
    final org = activeOrganizationId(context);
    if (org == null || !mounted) return;
    final auth = context.read<AuthCubit>().state;
    final me = auth is Authenticated ? auth.profile.id : '';
    final doctor = widget.doctorUserId.isEmpty ? me : widget.doctorUserId;
    setState(() {
      _org = org;
      _doctor = doctor;
      _own = doctor == me;
      _clinic = auth is Authenticated
          ? auth.profile.memberships.where((m) => m.organizationId == org).firstOrNull?.name ?? ''
          : '';
      _future = _repo.availability(org, doctor);
    });
    if (!_own) {
      _repo.catalog(org).then((r) {
        if (r case Success(value: final c) when mounted) {
          final d = c.doctors.where((d) => d.userId == doctor).firstOrNull;
          setState(() => _doctorName = d?.label ?? '');
        }
      });
    }
  }

  void _reload() {
    final next = _repo.availability(_org!, _doctor);
    setState(() {
      _future = next;
    });
  }

  void _back() => context.canPop() ? context.pop() : context.go('/agenda');

  /// Muestra el resultado: el aviso de éxito y recarga, o el error del servidor.
  bool _report(AppResult<void> result, String title, {String? subtitle, IconData? icon}) {
    if (!mounted) return false;
    switch (result) {
      case Success():
        showUiToast(context, title, subtitle: subtitle, icon: icon ?? Icons.check_rounded);
        _reload();
        return true;
      case FailureResult(failure: final f):
        showUiToast(
          context,
          'No se guardó el cambio',
          subtitle: f.message,
          icon: Icons.error_outline_rounded,
          tone: UiTone.error,
        );
        return false;
    }
  }

  Future<void> _addRule() async {
    final r = await showRuleSheet(context);
    if (r == null || _org == null) return;
    final result = await _repo.addRule(
      _org!,
      _doctor,
      kind: r.kind,
      weekdays: r.weekdays,
      start: r.start,
      end: r.end,
    );
    _report(
      result,
      '${r.isBreak ? 'Descanso agregado' : 'Horario agregado'}: '
      '${nombraDias(r.weekdays)}, ${r.start} – ${r.end}',
      icon: r.isBreak ? Icons.free_breakfast_outlined : Icons.edit_calendar_outlined,
    );
  }

  Future<int?> _appointmentsOn(DateTime day, String? start, String? end) async {
    final iso = isoDay(day);
    final agenda = await _repo.agenda(_org!, _doctor, iso, iso);
    return countAppointments(agenda, start: start, end: end);
  }

  Future<void> _addException() async {
    final e = await showExceptionSheet(context, own: _own, appointmentsOn: _appointmentsOn);
    if (e == null || _org == null) return;
    final result = await _repo.addException(
      _org!,
      _doctor,
      date: isoDay(e.date),
      kind: e.kind,
      start: e.start,
      end: e.end,
      reason: e.reason,
    );
    final hours = e.start == null ? '' : ', ${e.start} – ${e.end}';
    _report(
      result,
      e.isBlock ? 'Día bloqueado' : 'Día abierto',
      subtitle: '${fechaLarga(e.date, year: false)}$hours',
      icon: e.isBlock ? Icons.event_busy_outlined : Icons.event_available_outlined,
    );
  }

  Future<void> _removeRule(AvailabilityRule r) async {
    final days = nombraDias(r.weekdays);
    final ok = await showUiConfirm(
      context,
      title: r.isBreak
          ? '¿Quitar el descanso ${nombraDiasEnFrase(r.weekdays)} de ${r.start} a ${r.end}?'
          : '¿Quitar ${r.start} – ${r.end} ${nombraDiasEnFrase(r.weekdays)}?',
      body: r.isBreak
          ? 'Esas horas vuelven a ofrecerse para citas nuevas.'
          : 'Dejarás de ofrecer esas horas para citas nuevas. Las que ya están agendadas se '
                'conservan.',
      confirmLabel: r.isBreak ? 'Quitar el descanso' : 'Quitar del horario',
      cancelLabel: 'Mantener en el horario',
      danger: true,
      icon: Icons.delete_outline_rounded,
    );
    if (!ok || !mounted) return;
    _report(
      await _repo.deleteRule(_org!, _doctor, r.ruleId),
      'Quitado del horario',
      subtitle: '$days, ${r.start} – ${r.end}',
      icon: Icons.delete_outline_rounded,
    );
  }

  Future<void> _removeException(AvailabilityException e) async {
    final day = DateTime.parse(e.date);
    final ok = await showUiConfirm(
      context,
      title: e.isBlock
          ? '¿Quitar el bloqueo del ${fechaEnFrase(day)}?'
          : '¿Quitar la apertura del ${fechaEnFrase(day)}?',
      body: e.isBlock
          ? 'Ese día vuelve a seguir ${_own ? 'tu' : 'su'} semana.'
          : 'Dejarás de ofrecer esas horas para citas nuevas. Las que ya están agendadas se '
                'conservan.',
      confirmLabel: e.isBlock ? 'Quitar el bloqueo' : 'Quitar la apertura',
      cancelLabel: 'Mantener',
      danger: true,
      icon: Icons.delete_outline_rounded,
    );
    if (!ok || !mounted) return;
    _report(
      await _repo.deleteException(_org!, _doctor, e.date, e.blockId),
      e.isBlock ? 'Bloqueo quitado' : 'Apertura quitada',
      subtitle: fechaLarga(day, year: false),
      icon: Icons.delete_outline_rounded,
    );
  }

  String _subtitle(String timezone) {
    final zone = nombreZona(timezone);
    final where = _clinic.isEmpty
        ? 'Lo que se puede agendar'
        : 'Lo que se puede agendar en $_clinic';
    final text = zone.isEmpty ? where : '$where · $zone';
    return !_own && _doctorName.isNotEmpty ? '$_doctorName · $text' : text;
  }

  @override
  Widget build(BuildContext context) {
    final wide = context.uiWide;
    return FutureBuilder<AppResult<Availability>>(
      future: _future,
      builder: (context, snapshot) {
        final data = snapshot.connectionState == ConnectionState.done ? snapshot.data : null;
        final header = UiSubpageHeader(
          title: _own ? 'Tu horario' : 'Horario de atención',
          subtitle: data is Success<Availability> ? _subtitle(data.value.timezone) : null,
          backLabel: 'Agenda',
          onBack: _back,
          actions: [
            UiButton(
              label: 'Bloquear un día',
              variant: UiButtonVariant.secondary,
              icon: Icons.event_busy_outlined,
              onPressed: data is Success ? _addException : null,
            ),
            UiButton(
              label: 'Agregar horario',
              icon: Icons.add_rounded,
              onPressed: data is Success ? _addRule : null,
            ),
          ],
        );
        return ListView(
          padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 24),
          children: [
            header,
            Padding(
              padding: EdgeInsets.symmetric(horizontal: context.uiPagePad),
              child: switch (data) {
                null => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: Center(child: CircularProgressIndicator()),
                ),
                FailureResult(failure: final f) => UiNotice(
                  tone: UiTone.error,
                  icon: Icons.cloud_off_rounded,
                  title: 'No pudimos cargar el horario',
                  body: f.message,
                  action: UiButton(
                    label: 'Reintentar',
                    variant: UiButtonVariant.secondary,
                    size: UiButtonSize.sm,
                    onPressed: _reload,
                  ),
                ),
                Success(value: final av) => _Content(
                  availability: av,
                  own: _own,
                  wide: wide,
                  onAddRule: _addRule,
                  onAddException: _addException,
                  onRemoveRule: _removeRule,
                  onRemoveException: _removeException,
                ),
              },
            ),
          ],
        );
      },
    );
  }
}

class _Content extends StatelessWidget {
  const _Content({
    required this.availability,
    required this.own,
    required this.wide,
    required this.onAddRule,
    required this.onAddException,
    required this.onRemoveRule,
    required this.onRemoveException,
  });

  final Availability availability;
  final bool own;
  final bool wide;
  final VoidCallback onAddRule;
  final VoidCallback onAddException;
  final ValueChanged<AvailabilityRule> onRemoveRule;
  final ValueChanged<AvailabilityException> onRemoveException;

  @override
  Widget build(BuildContext context) {
    final rules = [...availability.rules]
      ..sort((a, b) {
        final k = (a.isBreak ? 1 : 0).compareTo(b.isBreak ? 1 : 0);
        if (k != 0) return k;
        final d = (([...a.weekdays]..sort()).firstOrNull ?? 8).compareTo(
          ([...b.weekdays]..sort()).firstOrNull ?? 8,
        );
        return d != 0 ? d : a.start.compareTo(b.start);
      });
    final specials = [...availability.exceptions]
      ..sort((a, b) => '${a.date}${a.start ?? ''}'.compareTo('${b.date}${b.start ?? ''}'));
    final empty = rules.isEmpty;

    final week = UiSection(
      title: own ? 'Tu semana' : 'Su semana',
      bare: true,
      child: empty
          ? UiCard(
              child: UiEmptyState(
                icon: Icons.edit_calendar_outlined,
                title: own ? 'Todavía no tienes horario' : 'Todavía no tiene horario',
                body: own
                    ? 'Mientras no agregues tus horas de atención nadie podrá agendarte citas.'
                    : 'Mientras no tenga horas de atención nadie podrá agendarle citas.',
                action: UiButton(
                  label: 'Agregar horario',
                  icon: Icons.add_rounded,
                  onPressed: onAddRule,
                ),
              ),
            )
          : _WeekCard(rules: rules, own: own, wide: wide),
    );

    final defined = empty
        ? null
        : UiSection(
            title: 'Horarios y descansos',
            action: wide
                ? null
                : UiButton(
                    label: 'Agregar',
                    variant: UiButtonVariant.text,
                    size: UiButtonSize.sm,
                    icon: Icons.add_rounded,
                    onPressed: onAddRule,
                  ),
            child: UiItemList(
              children: [
                for (final r in rules)
                  _Row(
                    leading: UiIconBox(
                      icon: r.isBreak ? Icons.free_breakfast_outlined : Icons.schedule_rounded,
                      tone: r.isBreak ? UiTone.neutral : UiTone.brand,
                    ),
                    title: '${r.start} – ${r.end}',
                    detail:
                        '${r.isBreak ? 'Descanso' : (own ? 'Atiendes' : 'Atiende')} · '
                        '${nombraDias(r.weekdays)}',
                    onRemove: () => onRemoveRule(r),
                    removeLabel: 'Quitar ${r.start} – ${r.end}, ${nombraDias(r.weekdays)}',
                  ),
              ],
            ),
          );

    final specialDays = UiSection(
      title: 'Días especiales',
      bare: true,
      action: wide
          ? null
          : UiButton(
              label: 'Bloquear un día',
              variant: UiButtonVariant.text,
              size: UiButtonSize.sm,
              icon: Icons.event_busy_outlined,
              onPressed: onAddException,
            ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Próximos 90 días. Mandan sobre ${own ? 'tu' : 'su'} semana sólo en esa fecha.',
            style: context.ui.text.support,
          ),
          const SizedBox(height: 10),
          if (specials.isEmpty)
            UiCard(
              child: UiEmptyState(
                icon: Icons.event_available_outlined,
                title: 'Sin días especiales',
                body: own
                    ? 'Bloquea un día por vacaciones o abre uno extra fuera de tu horario.'
                    : 'Bloquea un día por vacaciones o abre uno extra fuera de su horario.',
              ),
            )
          else
            UiCard(
              padding: EdgeInsets.zero,
              clip: true,
              child: UiItemList(children: [for (final e in specials) _specialRow(e)]),
            ),
        ],
      ),
    );

    const footer = _Footer();
    if (wide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 125,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                week,
                if (defined != null) ...[const SizedBox(height: 28), defined],
              ],
            ),
          ),
          const SizedBox(width: 32),
          Expanded(
            flex: 100,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [specialDays, footer],
            ),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        week,
        if (defined != null) ...[const SizedBox(height: 28), defined],
        const SizedBox(height: 28),
        specialDays,
        footer,
      ],
    );
  }

  Widget _specialRow(AvailabilityException e) {
    final day = DateTime.parse(e.date);
    final hours = e.allDay ? 'todo el día' : '${e.start} – ${e.end}';
    final weekday = diasLargos[day.weekday - 1];
    return _Row(
      leading: _DateBox(day: day, block: e.isBlock),
      title: e.isBlock
          ? '${own ? 'No atiendes' : 'No atiende'} $hours'
          : '${own ? 'Atiendes' : 'Atiende'} $hours',
      detail: [
        '${weekday[0].toUpperCase()}${weekday.substring(1)}',
        if ((e.reason ?? '').isNotEmpty) e.reason!,
      ].join(' · '),
      onRemove: () => onRemoveException(e),
      removeLabel: 'Quitar ${e.isBlock ? 'el bloqueo' : 'la apertura'} del ${fechaEnFrase(day)}',
    );
  }
}

/// La semana de un vistazo: una barra por día con los tramos en que se atiende.
class _WeekCard extends StatelessWidget {
  const _WeekCard({required this.rules, required this.own, required this.wide});

  final List<AvailabilityRule> rules;
  final bool own;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final days = [for (var d = 1; d <= 7; d++) tramosDelDia(d, rules)];

    // De 7 a 21 h; se abre si alguien atiende antes o después.
    var from = 7 * 60, to = 21 * 60;
    for (final t in days.expand((x) => x)) {
      if (t.$1 < from) from = t.$1 ~/ 60 * 60;
      if (t.$2 > to) to = (t.$2 + 59) ~/ 60 * 60;
    }
    final ticks = from == 7 * 60 && to == 21 * 60
        ? const [7, 10, 13, 16, 19, 21]
        : _ticks(from ~/ 60, to ~/ 60);
    double x(int m) => (m.clamp(from, to) - from) / (to - from);

    const dayWidth = 46.0, totalWidth = 92.0;
    final meta = ui.text.meta.copyWith(fontSize: 11);
    return UiCard(
      padding: wide
          ? const EdgeInsets.symmetric(horizontal: 22, vertical: 18)
          : const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        children: [
          Row(
            children: [
              const SizedBox(width: dayWidth),
              Expanded(
                child: SizedBox(
                  height: 16,
                  child: LayoutBuilder(
                    builder: (context, box) => Stack(
                      clipBehavior: Clip.none,
                      children: [
                        for (final (i, h) in ticks.indexed)
                          Positioned(
                            left: box.maxWidth * x(h * 60),
                            child: FractionalTranslation(
                              translation: Offset(
                                i == 0
                                    ? 0
                                    : i == ticks.length - 1
                                    ? -1
                                    : -0.5,
                                0,
                              ),
                              child: Text('$h', style: meta),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              if (wide) const SizedBox(width: totalWidth),
            ],
          ),
          const SizedBox(height: 2),
          for (final (i, t) in days.indexed)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: BoxDecoration(
                border: i == 0 ? null : Border(top: BorderSide(color: uiSubtleBorder(c))),
              ),
              child: Semantics(
                label:
                    '${diasLargos[i]}: '
                    '${t.isEmpty ? (own ? 'no atiendes' : 'no atiende') : t.map((x) => '${hhmm(x.$1)} a ${hhmm(x.$2)}').join(', ')}',
                excludeSemantics: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: dayWidth,
                      child: Text(
                        weekdayLabels[i],
                        style: ui.text.item.copyWith(
                          fontSize: 14.5,
                          color: t.isEmpty ? c.textTertiary : c.text,
                        ),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 5),
                            child: _DayBar(segments: t, x: x),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            t.isEmpty
                                ? (own ? 'No atiendes' : 'No atiende')
                                : t.map((x) => '${hhmm(x.$1)}–${hhmm(x.$2)}').join(' · '),
                            style: ui.text.support.copyWith(
                              fontSize: 12.5,
                              color: t.isEmpty ? c.textTertiary : c.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (wide)
                      SizedBox(
                        width: totalWidth,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 1),
                          child: Text(
                            t.isEmpty ? '—' : duracion(t.fold(0, (s, x) => s + x.$2 - x.$1)),
                            textAlign: TextAlign.right,
                            style: ui.text.support,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Marcas de la escala: un paso redondo (1, 2, 3, 4 o 6 h) que deje 7 marcas o menos;
  /// la última es siempre el final, sin pegarse a la anterior.
  static List<int> _ticks(int from, int to) {
    final span = to - from;
    final step = const [1, 2, 3, 4, 6].firstWhere((s) => span / s <= 6, orElse: () => 6);
    final out = [for (var h = from; to - h >= step * 0.6; h += step) h];
    return [...out, to];
  }
}

class _DayBar extends StatelessWidget {
  const _DayBar({required this.segments, required this.x});

  final List<(int, int)> segments;
  final double Function(int) x;

  @override
  Widget build(BuildContext context) {
    final c = context.ui.colors;
    return LayoutBuilder(
      builder: (context, box) => Container(
        height: 10,
        decoration: BoxDecoration(color: c.surfaceAlt, borderRadius: BorderRadius.circular(5)),
        child: Stack(
          children: [
            for (final (a, b) in segments)
              Positioned(
                left: box.maxWidth * x(a),
                width: box.maxWidth * (x(b) - x(a)),
                top: 0,
                bottom: 0,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: c.primary,
                    borderRadius: BorderRadius.circular(5),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Fila de las listas del horario: algo a la izquierda, título y detalle, y el botón para
/// quitarla centrado a la derecha.
class _Row extends StatelessWidget {
  const _Row({
    required this.leading,
    required this.title,
    required this.detail,
    required this.onRemove,
    required this.removeLabel,
  });

  final Widget leading;
  final String title;
  final String detail;
  final VoidCallback onRemove;
  final String removeLabel;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
      child: Row(
        children: [
          leading,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: ui.text.item),
                const SizedBox(height: 2),
                Text(detail, style: ui.text.support),
              ],
            ),
          ),
          const SizedBox(width: 4),
          UiPressable(
            onTap: onRemove,
            scale: 0.9,
            semanticLabel: removeLabel,
            focusRadius: BorderRadius.circular(20),
            child: SizedBox(
              width: 40,
              height: 40,
              child: Icon(Icons.delete_outline_rounded, size: 20, color: ui.colors.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}

class _DateBox extends StatelessWidget {
  const _DateBox({required this.day, required this.block});

  static const _months = [
    'ENE',
    'FEB',
    'MAR',
    'ABR',
    'MAY',
    'JUN',
    'JUL',
    'AGO',
    'SEP',
    'OCT',
    'NOV',
    'DIC',
  ];

  final DateTime day;
  final bool block;

  @override
  Widget build(BuildContext context) {
    final c = context.ui.colors;
    final tone = block ? UiTone.error : UiTone.brand;
    final fg = tone.foreground(c);
    return Container(
      width: 48,
      height: 52,
      decoration: BoxDecoration(color: tone.container(c), borderRadius: BorderRadius.circular(14)),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${day.day}',
            style: context.ui.typography.strong(19, weight: FontWeight.w800, color: fg, height: 1),
          ),
          Text(
            _months[day.month - 1],
            style: context.ui.typography.strong(
              11.5,
              weight: FontWeight.w800,
              color: fg,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer();

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(Icons.info_outline_rounded, size: 15, color: ui.colors.textTertiary),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text('Ningún cambio cancela citas que ya están agendadas.', style: ui.text.meta),
          ),
        ],
      ),
    );
  }
}
