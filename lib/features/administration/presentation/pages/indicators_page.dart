import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../organizations/presentation/cubits/organizations_cubit.dart';
import '../../../organizations/presentation/cubits/organizations_state.dart';
import '../../../patients/presentation/components/patient_dialogs.dart' show activeOrganizationId;
import '../../../payments/presentation/components/patient_payment_widgets.dart' show shortMoney;
import '../../../scheduling/presentation/components/appointment_widgets.dart' show dayMonth;
import '../../domain/administration_models.dart';
import '../../infrastructure/administration_repository.dart';

/// Periodos del tablero. Las citas se cuentan por su fecha, así que también se puede mirar
/// hacia adelante (la agenda que viene).
enum IndicatorsRange {
  last30('30 días'),
  next14('Próximos 14'),
  last12m('12 meses');

  const IndicatorsRange(this.label);

  final String label;
}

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
]; // fmt: skip

/// «Del 29 oct al 27 nov» o «De dic 2025 a nov 2026».
String rangeLabel(IndicatorsRange r, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  String month(DateTime d) => '${_monthsShort[d.month - 1]} ${d.year}';
  return switch (r) {
    IndicatorsRange.last30 =>
      'Del ${dayMonth(today.subtract(const Duration(days: 29)))} al ${dayMonth(today)}',
    IndicatorsRange.next14 =>
      'Del ${dayMonth(today)} al ${dayMonth(today.add(const Duration(days: 13)))}',
    IndicatorsRange.last12m =>
      'De ${month(DateTime(today.year, today.month - 11))} a ${month(today)}',
  };
}

/// «Ciudad de México» para America/Mexico_City; la ciudad de la zona en otro caso.
String timezoneLabel(String tz) {
  if (tz.isEmpty) return '';
  if (tz == 'America/Mexico_City') return 'Ciudad de México';
  return tz.split('/').last.replaceAll('_', ' ');
}

/// Estados de cita en plural, como se cuentan en el tablero, y su color.
(String, Color) _statusStyle(String status, UiColors c) => switch (status) {
  'PENDING_PAYMENT' => ('Pago pendiente', c.info),
  'SCHEDULED' => ('Por confirmar', c.warning),
  'CONFIRMED' => ('Confirmadas', c.primary),
  'IN_ROOM' => ('En sala', c.accent),
  'ATTENDED' => ('Atendidas', c.success),
  'NO_SHOW' => ('No asistió', c.textTertiary),
  'CANCELLED' => ('Canceladas', c.danger),
  _ => (status, c.textSecondary),
};

/// «2 %», «Menos de 1 %» o null si el médico no tuvo horario en el periodo.
String? occupancyLabel(DoctorOccupancy d) {
  final o = d.occupancy;
  if (o == null || d.availableMinutes <= 0) return null;
  final pct = o * 100;
  if (pct > 0 && pct < 1) return 'Menos de 1 %';
  return '${pct.round()} %';
}

/// Indicadores de la clínica por periodo (HU-049): citas por estado, pacientes nuevos, lo
/// cobrado y la ocupación por médico. Son contadores; no muestran notas ni diagnósticos.
class IndicatorsPage extends StatefulWidget {
  const IndicatorsPage({super.key, this.now});

  /// Para las pruebas.
  final DateTime Function()? now;

  @override
  State<IndicatorsPage> createState() => _IndicatorsPageState();
}

class _IndicatorsPageState extends State<IndicatorsPage> {
  final _repo = serviceLocator<AdministrationRepository>();
  IndicatorsRange _range = IndicatorsRange.last30;
  bool _newPatients = false;
  AppResult<Dashboard>? _data;
  String? _loadedFor;

  DateTime get _now => widget.now?.call() ?? DateTime.now();

  Future<void> _load(String org) async {
    final key = '$org/${_range.name}';
    _loadedFor = key;
    setState(() => _data = null);
    final today = DateTime(_now.year, _now.month, _now.day);
    final result = await switch (_range) {
      IndicatorsRange.last30 => _repo.dashboard(
        org,
        granularity: 'DAY',
        from: isoDay(today.subtract(const Duration(days: 29))),
        to: isoDay(today),
      ),
      IndicatorsRange.next14 => _repo.dashboard(
        org,
        granularity: 'DAY',
        from: isoDay(today),
        to: isoDay(today.add(const Duration(days: 13))),
      ),
      IndicatorsRange.last12m => _repo.dashboard(
        org,
        granularity: 'MONTH',
        from: isoMonth(DateTime(today.year, today.month - 11)),
        to: isoMonth(today),
      ),
    };
    if (mounted && _loadedFor == key) setState(() => _data = result);
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final wide = context.uiWide;
    final pad = context.uiPagePad;
    return BlocBuilder<OrganizationsCubit, OrganizationsState>(
      builder: (context, _) {
        final org = activeOrganizationId(context);
        if (org == null) return const Center(child: CircularProgressIndicator());
        if (_loadedFor != '$org/${_range.name}') {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _loadedFor != '$org/${_range.name}') _load(org);
          });
        }
        final data = switch (_data) {
          Success(value: final d) => d,
          _ => null,
        };
        final tz = data == null ? '' : timezoneLabel(data.timezone);
        return ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            const UiScreenHeader(
              title: 'Indicadores',
              subtitle: 'Cómo va la clínica: citas, pacientes nuevos y ocupación.',
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: Align(
                alignment: Alignment.topLeft,
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: wide ? 440 : double.infinity),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      UiSegmentedToggle<IndicatorsRange>.raised(
                        segments: [
                          for (final r in IndicatorsRange.values)
                            UiSegment(value: r, label: r.label),
                        ],
                        value: _range,
                        onChanged: (r) {
                          if (r == _range) return;
                          setState(() => _range = r);
                          _load(org);
                        },
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(
                            Icons.calendar_today_rounded,
                            size: 14,
                            color: ui.colors.textTertiary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              [
                                rangeLabel(_range, _now),
                                if (tz.isNotEmpty) 'hora de $tz',
                              ].join(' · '),
                              style: ui.text.meta,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(pad, 18, pad, 0),
              child: switch (_data) {
                null => const _Skeleton(),
                FailureResult(failure: final f) => UiNotice(
                  tone: UiTone.error,
                  icon: Icons.error_outline_rounded,
                  title: 'No pudimos cargar los indicadores',
                  body: f.message,
                  action: UiButton(
                    label: 'Reintentar',
                    variant: UiButtonVariant.secondary,
                    size: UiButtonSize.sm,
                    onPressed: () => _load(org),
                  ),
                ),
                Success(value: final d) => _Board(
                  data: d,
                  newPatients: _newPatients,
                  onSeries: (v) => setState(() => _newPatients = v),
                ),
              },
            ),
          ],
        );
      },
    );
  }
}

class _Skeleton extends StatelessWidget {
  const _Skeleton();

  @override
  Widget build(BuildContext context) {
    Widget box(double h) => SizedBox(height: h, child: const UiShimmer(radius: 22, repeat: true));
    if (context.uiWide) {
      return Row(
        children: [
          Expanded(flex: 13, child: box(250)),
          const SizedBox(width: 16),
          Expanded(flex: 10, child: box(250)),
          const SizedBox(width: 16),
          Expanded(flex: 10, child: box(250)),
        ],
      );
    }
    return Column(
      children: [
        box(250),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(child: box(140)),
            const SizedBox(width: 12),
            Expanded(child: box(140)),
          ],
        ),
        const SizedBox(height: 12),
        box(220),
      ],
    );
  }
}

class _Board extends StatelessWidget {
  const _Board({required this.data, required this.newPatients, required this.onSeries});

  final Dashboard data;
  final bool newPatients;
  final ValueChanged<bool> onSeries;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final wide = context.uiWide;
    if (data.appointments == 0 && data.newPatients == 0) {
      return const UiCard(
        padding: EdgeInsets.zero,
        child: UiEmptyState(
          icon: Icons.calendar_today_rounded,
          title: 'Sin citas en este periodo',
          body:
              'Cuando se agenden citas, aquí verás cuántas hay, cómo terminaron y la '
              'ocupación de cada médico.',
        ),
      );
    }
    final kpis = [
      _Kpi(
        icon: Icons.person_add_alt_rounded,
        label: 'Pacientes nuevos',
        value: '${data.newPatients}',
        note: data.newPatients > 0 ? 'Registrados en la clínica' : 'Ninguno en el periodo',
      ),
      if (data.confirmedPayments != null)
        _Kpi(
          icon: Icons.credit_card_rounded,
          label: 'Cobrado en línea',
          value: shortMoney(data.confirmedPaymentsAmountMinor ?? 0, 'MXN').replaceAll('.00', ''),
          unit: 'MXN',
          note: data.confirmedPayments == 1
              ? '1 pago confirmado'
              : '${data.confirmedPayments} pagos confirmados',
        ),
    ];
    final chart = _SeriesCard(data: data, newPatients: newPatients, onSeries: onSeries);
    final footer = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(Icons.info_outline_rounded, size: 15, color: ui.colors.textTertiary),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'Cuentan las citas desde que se activaron los indicadores. No incluyen notas ni '
            'diagnósticos.',
            style: ui.text.meta,
          ),
        ),
      ],
    );
    if (wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 13, child: _AppointmentsCard(data: data)),
                for (final k in kpis) ...[const SizedBox(width: 16), Expanded(flex: 10, child: k)],
              ],
            ),
          ),
          const SizedBox(height: 24),
          chart,
          const SizedBox(height: 24),
          _Occupancy(doctors: data.doctors),
          const SizedBox(height: 20),
          footer,
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _AppointmentsCard(data: data),
        const SizedBox(height: 12),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, k) in kpis.indexed) ...[
                if (i > 0) const SizedBox(width: 12),
                Expanded(child: k),
              ],
            ],
          ),
        ),
        const SizedBox(height: 24),
        chart,
        const SizedBox(height: 28),
        _Occupancy(doctors: data.doctors),
        const SizedBox(height: 20),
        footer,
      ],
    );
  }
}

/// «Citas» con la barra de composición y sólo los estados que tienen citas.
class _AppointmentsCard extends StatelessWidget {
  const _AppointmentsCard({required this.data});

  final Dashboard data;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final present = [
      for (final s in appointmentStatusOrder)
        if (data.count(s) > 0) s,
    ]..sort((a, b) => data.count(b).compareTo(data.count(a)));
    final missing = [
      for (final s in appointmentStatusOrder)
        if (data.count(s) == 0) _statusStyle(s, c).$1.toLowerCase(),
    ];
    return UiCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Citas', style: ui.text.support),
                    const SizedBox(height: 4),
                    Text('${data.appointments}', style: ui.text.figure.copyWith(fontSize: 40)),
                  ],
                ),
              ),
              const UiIconBox(icon: Icons.event_available_rounded, size: 40),
            ],
          ),
          if (present.isNotEmpty) ...[
            const SizedBox(height: 16),
            ClipRRect(
              borderRadius: BorderRadius.circular(99),
              child: SizedBox(
                height: 10,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, s) in present.indexed) ...[
                      if (i > 0) const SizedBox(width: 2),
                      Expanded(
                        flex: data.count(s),
                        child: ColoredBox(color: _statusStyle(s, c).$2),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            for (final s in present)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: _statusStyle(s, c).$2,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _statusStyle(s, c).$1,
                        style: ui.text.body.copyWith(color: c.text),
                      ),
                    ),
                    Text('${data.count(s)}', style: ui.text.item.copyWith(fontSize: 15)),
                  ],
                ),
              ),
          ],
          if (missing.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text('Sin citas: ${missing.join(', ')}.', style: ui.text.meta),
          ],
        ],
      ),
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi({
    required this.icon,
    required this.label,
    required this.value,
    required this.note,
    this.unit,
  });

  final IconData icon;
  final String label;
  final String value;
  final String? unit;
  final String note;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return UiCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UiIconBox(icon: icon, tone: UiTone.neutral, size: 34),
          const SizedBox(height: 12),
          Text(label, style: ui.text.support),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(value, style: ui.text.figure),
                ),
              ),
              if (unit != null) ...[
                const SizedBox(width: 4),
                Text(unit!, style: ui.text.meta.copyWith(fontWeight: FontWeight.w800)),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(note, style: ui.text.meta),
        ],
      ),
    );
  }
}

/// Una serie a la vez (citas o pacientes nuevos), con su eje y sin barras encimadas.
class _SeriesCard extends StatelessWidget {
  const _SeriesCard({required this.data, required this.newPatients, required this.onSeries});

  final Dashboard data;
  final bool newPatients;
  final ValueChanged<bool> onSeries;

  String? _label(int i) {
    final p = data.series[i].period;
    if (p.length == 7) {
      if (i % 2 != 0) return null;
      final m = int.tryParse(p.substring(5)) ?? 1;
      return _monthsShort[(m - 1).clamp(0, 11)];
    }
    if (i % 7 != 0) return null;
    final d = DateTime.tryParse(p);
    return d == null ? p : dayMonth(d);
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final monthly = data.granularity == 'MONTH';
    final rows = data.series;
    final values = [for (final r in rows) newPatients ? r.newPatients : r.appointments];
    final top = (math.max(4, values.fold(0, math.max)) / 2).ceil() * 2;
    final color = newPatients ? c.warning : c.primary;
    final wide = context.uiWide;
    final height = wide ? 200.0 : 150.0;
    final toggle = SizedBox(
      width: wide ? 300 : double.infinity,
      child: UiSegmentedToggle<bool>.raised(
        segments: const [
          UiSegment(value: false, label: 'Citas'),
          UiSegment(value: true, label: 'Pacientes nuevos'),
        ],
        value: newPatients,
        onChanged: onSeries,
      ),
    );
    final total = values.fold(0, (a, b) => a + b);
    return UiCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (wide)
            Row(
              children: [
                Expanded(child: Text(monthly ? 'Por mes' : 'Por día', style: ui.text.section)),
                toggle,
              ],
            )
          else ...[
            Text(monthly ? 'Por mes' : 'Por día', style: ui.text.section),
            const SizedBox(height: 12),
            toggle,
          ],
          const SizedBox(height: 16),
          Semantics(
            label:
                '$total ${newPatients ? 'pacientes nuevos' : 'citas'} en el periodo, '
                '${monthly ? 'por mes' : 'por día'}',
            child: ExcludeSemantics(
              child: SizedBox(
                height: height,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: 22,
                      child: Padding(
                        padding: const EdgeInsets.only(right: 6, bottom: 18),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            for (final v in [top, top ~/ 2, 0])
                              Text('$v', style: ui.text.meta.copyWith(fontSize: 11)),
                          ],
                        ),
                      ),
                    ),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, box) {
                          final n = math.max(1, rows.length);
                          final gap = n > 20 ? 2.0 : 6.0;
                          final slot = (box.maxWidth - gap * (n - 1)) / n;
                          final plot = box.maxHeight - 24;
                          return Stack(
                            clipBehavior: Clip.none,
                            children: [
                              for (final f in [0.0, 0.5, 1.0])
                                Positioned(
                                  left: 0,
                                  right: 0,
                                  top: 6 + plot * f,
                                  child: Container(
                                    height: 1,
                                    color: f == 1 ? c.border : uiSubtleBorder(c),
                                  ),
                                ),
                              for (final (i, v) in values.indexed)
                                if (v > 0)
                                  Positioned(
                                    left: i * (slot + gap) + math.max(0, (slot - 22) / 2),
                                    width: math.min(slot, 22),
                                    bottom: 18,
                                    height: math.max(3, plot * v / top),
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: color,
                                        borderRadius: const BorderRadius.vertical(
                                          top: Radius.circular(3),
                                          bottom: Radius.circular(1),
                                        ),
                                      ),
                                    ),
                                  ),
                              for (var i = 0; i < rows.length; i++)
                                if (_label(i) case final l?)
                                  Positioned(
                                    left: i * (slot + gap),
                                    bottom: 0,
                                    child: Text(
                                      l,
                                      softWrap: false,
                                      style: ui.text.meta.copyWith(fontSize: 11),
                                    ),
                                  ),
                            ],
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  newPatients
                      ? 'Pacientes registrados cada ${monthly ? 'mes' : 'día'}'
                      : 'Citas agendadas para cada ${monthly ? 'mes' : 'día'}',
                  style: ui.text.meta,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Tiempo con citas sobre el horario que publicó cada médico. Tabla en ventana ancha.
class _Occupancy extends StatelessWidget {
  const _Occupancy({required this.doctors});

  final List<DoctorOccupancy> doctors;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final sorted = [...doctors]..sort((a, b) => (b.occupancy ?? -1).compareTo(a.occupancy ?? -1));
    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Ocupación por médico', style: ui.text.section),
        const SizedBox(height: 4),
        Text(
          'Tiempo con citas sobre el horario que publicó. Las canceladas no cuentan.',
          style: ui.text.support,
        ),
        const SizedBox(height: 12),
      ],
    );
    if (sorted.isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          title,
          Text('Aún no hay médicos en la clínica.', style: ui.text.support),
        ],
      );
    }
    Widget bar(DoctorOccupancy d) => ClipRRect(
      borderRadius: BorderRadius.circular(99),
      child: Container(
        height: 8,
        color: c.surfaceAlt,
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: math.max(0.02, (d.occupancy ?? 0).clamp(0, 1).toDouble()),
          child: Container(color: c.primary),
        ),
      ),
    );
    String count(DoctorOccupancy d) => d.appointments == 1 ? '1 cita' : '${d.appointments} citas';
    if (context.uiWide) {
      TextStyle head = ui.text.meta;
      Widget cell(Widget child, {int flex = 2, bool end = false}) => Expanded(
        flex: flex,
        child: Align(alignment: end ? Alignment.centerRight : Alignment.centerLeft, child: child),
      );
      Widget row(List<Widget> cells, {Color? color}) => Container(
        color: color,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(children: cells),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          title,
          UiItemList(
            header: row([
              cell(Text('Médico', style: head), flex: 5),
              cell(Text('Citas', style: head), end: true),
              cell(Text('Con citas', style: head), flex: 3, end: true),
              cell(Text('Horario', style: head), flex: 3, end: true),
              const SizedBox(width: 24),
              cell(Text('Ocupación', style: head), flex: 6),
            ], color: c.surfaceAlt),
            children: [
              for (final d in sorted)
                row([
                  cell(
                    Row(
                      children: [
                        UiAvatar(name: d.label, size: 32, tone: UiTone.neutral),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Text(
                            d.label,
                            style: ui.text.item.copyWith(fontSize: 14.5),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    flex: 5,
                  ),
                  cell(Text('${d.appointments}', style: ui.text.body), end: true),
                  cell(
                    Text(formatMinutes(d.bookedMinutes), style: ui.text.body),
                    flex: 3,
                    end: true,
                  ),
                  cell(
                    Text(
                      d.availableMinutes > 0 ? formatMinutes(d.availableMinutes) : 'Sin horario',
                      style: ui.text.body.copyWith(
                        color: d.availableMinutes > 0 ? null : c.textTertiary,
                      ),
                    ),
                    flex: 3,
                    end: true,
                  ),
                  const SizedBox(width: 24),
                  cell(
                    Row(
                      children: [
                        Expanded(child: occupancyLabel(d) == null ? const SizedBox() : bar(d)),
                        SizedBox(
                          width: 110,
                          child: Text(
                            occupancyLabel(d) ?? '—',
                            textAlign: TextAlign.end,
                            style: ui.text.item.copyWith(
                              fontSize: 14,
                              color: occupancyLabel(d) == null ? c.textTertiary : null,
                            ),
                          ),
                        ),
                      ],
                    ),
                    flex: 6,
                  ),
                ]),
            ],
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title,
        UiItemList(
          children: [
            for (final d in sorted)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        UiAvatar(name: d.label, size: 36, tone: UiTone.neutral),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(d.label, style: ui.text.item.copyWith(fontSize: 15)),
                              Text(
                                [
                                  if (d.appointments > 0)
                                    '${count(d)} · ${formatMinutes(d.bookedMinutes)}'
                                  else
                                    'Sin citas',
                                  if (d.availableMinutes > 0)
                                    'de ${formatMinutes(d.availableMinutes)}',
                                ].join(' '),
                                style: ui.text.meta,
                              ),
                            ],
                          ),
                        ),
                        if (occupancyLabel(d) case final l?)
                          Text(l, style: ui.text.item.copyWith(fontSize: 15)),
                      ],
                    ),
                    if (occupancyLabel(d) != null)
                      Padding(padding: const EdgeInsets.only(left: 48, top: 10), child: bar(d))
                    else
                      Padding(
                        padding: const EdgeInsets.only(left: 48, top: 6),
                        child: Row(
                          children: [
                            Icon(Icons.info_outline_rounded, size: 14, color: c.textTertiary),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Sin horario en el periodo: no se puede calcular.',
                                style: ui.text.meta,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }
}
