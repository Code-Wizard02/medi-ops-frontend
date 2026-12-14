import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/network/idempotency_key.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../domain/clinical_models.dart';
import '../../infrastructure/clinical_repository.dart';
import 'clinical_dialogs.dart' show RadioCard, dayMonth, momentLabel;

const _pressure = ['PRESION_SISTOLICA', 'PRESION_DIASTOLICA'];

/// Opción de la gráfica: la presión arterial se ve como un solo tipo con dos líneas.
class _Series {
  const _Series(this.key, this.label, this.types);

  final String key;
  final String label;
  final List<String> types;
}

List<_Series> _seriesFor(List<VitalTypeInfo> types) => [
  if (types.any((t) => _pressure.contains(t.type)))
    const _Series('PRESION', 'Presión arterial', _pressure),
  for (final t in types.where((t) => !_pressure.contains(t.type)))
    _Series(t.type, t.label, [t.type]),
];

Color originColor(BuildContext context, String origin) {
  final c = context.ui.colors;
  return switch (origin) {
    'DOCTOR' => c.primary,
    'PATIENT' => c.warning,
    _ => c.info,
  };
}

/// Etiquetas cortas para la rejilla y los campos, donde «Frecuencia cardiaca» no cabe.
const _shortVitalLabels = {
  'FRECUENCIA_CARDIACA': 'Pulso',
  'FRECUENCIA_RESPIRATORIA': 'Respiración',
  'SATURACION_O2': 'SpO₂',
};

/// Abreviaturas de la lista de tomas.
const _abbr = {
  'PRESION': 'TA',
  'FRECUENCIA_CARDIACA': 'FC',
  'FRECUENCIA_RESPIRATORIA': 'FR',
  'TEMPERATURA': 'T',
  'SATURACION_O2': 'SpO₂',
  'GLUCOSA': 'Glu',
  'PESO': 'Peso',
  'TALLA': 'Talla',
};

String _num(double v, [int decimals = 0]) {
  if (v == v.roundToDouble()) return v.toStringAsFixed(0);
  return v.toStringAsFixed(decimals == 0 ? 1 : decimals);
}

String _hm(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// «90–140», «94 o más», «hasta 100»; `null` sin referencia.
String? _reference(VitalTypeInfo? t) {
  if (t == null) return null;
  final lo = t.referenceMin;
  final hi = t.referenceMax;
  if (lo != null && hi != null) return '${_num(lo, t.decimals)}–${_num(hi, t.decimals)}';
  if (lo != null) return '${_num(lo, t.decimals)} o más';
  if (hi != null) return 'hasta ${_num(hi, t.decimals)}';
  return null;
}

/// «Alta» o «Baja» según la referencia; `null` si está dentro.
String? _direction(double value, VitalTypeInfo? t) {
  if (t == null) return null;
  if (t.referenceMax != null && value > t.referenceMax!) return 'Alta';
  if (t.referenceMin != null && value < t.referenceMin!) return 'Baja';
  return null;
}

/// Un valor de la toma ya listo para mostrarse (la presión junta sistólica y diastólica).
class _Reading {
  const _Reading(this.key, this.label, this.value, this.unit, this.out, this.arrow);

  final String key;
  final String label;
  final String value;
  final String unit;
  final bool out;

  /// «↑», «↓» o vacío.
  final String arrow;
}

List<_Reading> _readings(VitalSigns v, Map<String, VitalTypeInfo> info) {
  String arrow(VitalMeasurement m) => switch (_direction(m.value, info[m.type])) {
    'Alta' => '↑',
    'Baja' => '↓',
    _ => '',
  };
  final list = <_Reading>[];
  final sys = v.value('PRESION_SISTOLICA');
  final dia = v.value('PRESION_DIASTOLICA');
  if (sys != null && dia != null) {
    final a = arrow(sys).isNotEmpty ? arrow(sys) : arrow(dia);
    list.add(
      _Reading(
        'PRESION',
        'Presión arterial',
        '${_num(sys.value)}/${_num(dia.value)}',
        sys.unit,
        sys.outOfReference || dia.outOfReference,
        a,
      ),
    );
  }
  for (final m in v.measurements.where((m) => !_pressure.contains(m.type))) {
    list.add(
      _Reading(
        m.type,
        _shortVitalLabels[m.type] ?? m.label,
        _num(m.value, info[m.type]?.decimals ?? 0),
        m.unit,
        m.outOfReference,
        arrow(m),
      ),
    );
  }
  return list;
}

// ═════════════════════════ última toma ═════════════════════════

/// La última toma en rejilla: lo fuera de referencia en rojo con «ALTA» o «BAJA».
class LatestVitalsGrid extends StatelessWidget {
  const LatestVitalsGrid({super.key, required this.latest, required this.types, this.now});

  final VitalSigns latest;
  final List<VitalTypeInfo> types;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final info = {for (final t in types) t.type: t};
    final cells = _readings(latest, info);
    return UiCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Última toma', style: ui.text.item),
          Text(
            [
              momentLabel(latest.measuredAt, now ?? DateTime.now()),
              vitalOriginLabels[latest.origin] ?? latest.origin,
              if (latest.authorName.isNotEmpty) latest.authorName,
            ].join(' · '),
            style: ui.text.meta,
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, box) {
              const gap = 8.0;
              final cols = box.maxWidth >= 620 ? 5 : (box.maxWidth >= 480 ? 4 : 3);
              final w = (box.maxWidth - gap * (cols - 1)) / cols;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final r in cells)
                    SizedBox(
                      width: r.key == 'PRESION' ? w * 2 + gap : w,
                      child: _VitalCell(reading: r),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _VitalCell extends StatelessWidget {
  const _VitalCell({required this.reading});

  final _Reading reading;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final r = reading;
    final fg = r.out ? UiTone.error.foreground(c) : c.text;
    final flag = r.arrow == '↓' ? 'BAJA' : 'ALTA';
    return Semantics(
      label: '${r.label}: ${r.value} ${r.unit}${r.out ? ', ${flag.toLowerCase()}' : ''}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
        decoration: BoxDecoration(
          color: r.out ? UiTone.error.container(c) : c.background,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    r.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ui.text.meta.copyWith(fontSize: 11.5, color: r.out ? fg : null),
                  ),
                ),
                if (r.out)
                  Text(
                    flag,
                    style: ui.typography.strong(10.5, weight: FontWeight.w800, color: fg),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: r.value,
                    style: ui.typography.strong(19, weight: FontWeight.w800, color: fg, height: 1),
                  ),
                  TextSpan(text: ' ${r.unit}', style: ui.text.meta.copyWith(fontSize: 11)),
                ],
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}

/// La última toma para el resumen de la ficha.
class LatestVitalsCard extends StatefulWidget {
  const LatestVitalsCard({super.key, required this.organizationId, required this.patientId});

  final String organizationId;
  final String patientId;

  @override
  State<LatestVitalsCard> createState() => _LatestVitalsCardState();
}

class _LatestVitalsCardState extends State<LatestVitalsCard> {
  late final Future<AppResult<(VitalSigns?, List<VitalTypeInfo>)>> _future =
      serviceLocator<ClinicalRepository>().latestVitals(widget.organizationId, widget.patientId);

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return FutureBuilder(
      future: _future,
      builder: (context, snap) {
        final result = snap.data;
        if (result == null) {
          return const UiCard(
            padding: EdgeInsets.all(14),
            child: SizedBox(
              height: 60,
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            ),
          );
        }
        return switch (result) {
          Success(value: (final VitalSigns latest, final types)) => LatestVitalsGrid(
            latest: latest,
            types: types,
          ),
          _ => UiCard(
            padding: const EdgeInsets.all(14),
            child: Text(
              result is FailureResult
                  ? 'No se pudieron cargar los signos.'
                  : 'Sin tomas registradas.',
              style: ui.text.support,
            ),
          ),
        };
      },
    );
  }
}

// ═════════════════════════ evolución y tomas ═════════════════════════

const _periods = [
  (7, '7 días', 'los últimos 7 días'),
  (30, '30 días', 'los últimos 30 días'),
  (90, '90 días', 'los últimos 90 días'),
  (365, '1 año', 'el último año'),
];

/// Evolución (HU-023): la serie se elige con un solo control y el periodo con segmentos.
/// La gráfica lleva la banda de referencia y cada punto el color de su origen; la leyenda
/// sólo nombra los orígenes que aparecen.
class VitalsEvolution extends StatefulWidget {
  const VitalsEvolution({
    super.key,
    required this.types,
    required this.vitals,
    required this.periodDays,
    required this.onPeriodChanged,
  });

  final List<VitalTypeInfo> types;
  final List<VitalSigns> vitals;
  final int periodDays;
  final ValueChanged<int> onPeriodChanged;

  @override
  State<VitalsEvolution> createState() => _VitalsEvolutionState();
}

class _VitalsEvolutionState extends State<VitalsEvolution> {
  String? _selected;

  List<_Series> get _withData => _seriesFor(
    widget.types,
  ).where((s) => widget.vitals.any((v) => s.types.any((t) => v.value(t) != null))).toList();

  Future<void> _pick(List<_Series> options, _Series current) async {
    final key = await showUiSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (context) => UiSheet(
        title: 'Qué graficar',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, s) in options.indexed) ...[
              if (i > 0) const SizedBox(height: 8),
              RadioCard(
                title: s.label,
                selected: s.key == current.key,
                onTap: () => Navigator.of(context).pop(s.key),
              ),
            ],
          ],
        ),
      ),
    );
    if (key != null && mounted) setState(() => _selected = key);
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final options = _withData;
    final selected = options.where((s) => s.key == _selected).firstOrNull ?? options.firstOrNull;
    final period = _periods.firstWhere((p) => p.$1 == widget.periodDays, orElse: () => _periods[1]);
    final wider = _periods.where((p) => p.$1 > widget.periodDays).lastOrNull;
    final segments = UiSegmentedToggle<int>.raised(
      segments: [for (final p in _periods) UiSegment(value: p.$1, label: p.$2)],
      value: widget.periodDays,
      onChanged: widget.onPeriodChanged,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Evolución', style: ui.text.section),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, box) {
            final picker = selected == null
                ? null
                : _SeriesButton(
                    label: selected.label,
                    onTap: options.length > 1 ? () => _pick(options, selected) : null,
                  );
            if (box.maxWidth >= 520) {
              return Row(
                children: [
                  if (picker != null) ...[picker, const SizedBox(width: 8)],
                  Expanded(child: segments),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (picker != null) ...[
                  Align(alignment: Alignment.centerLeft, child: picker),
                  const SizedBox(height: 10),
                ],
                segments,
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        UiCard(
          padding: const EdgeInsets.fromLTRB(8, 14, 14, 12),
          child: selected == null
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(6, 8, 0, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Sin tomas en ${period.$3}', style: ui.text.item),
                      if (wider != null) ...[
                        const SizedBox(height: 10),
                        UiButton(
                          label: 'Ver ${wider.$3}',
                          icon: Icons.date_range_rounded,
                          size: UiButtonSize.sm,
                          variant: UiButtonVariant.secondary,
                          onPressed: () => widget.onPeriodChanged(wider.$1),
                        ),
                      ],
                    ],
                  ),
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: 200,
                      child: _TrendChart(
                        series: selected,
                        types: widget.types,
                        vitals: widget.vitals,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.only(left: 6),
                      child: _Legend(series: selected, types: widget.types, vitals: widget.vitals),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _SeriesButton extends StatelessWidget {
  const _SeriesButton({required this.label, this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    return UiPressable(
      onTap: onTap,
      semanticLabel: 'Gráfica: $label',
      focusRadius: BorderRadius.circular(999),
      child: ExcludeSemantics(
        child: Container(
          height: 40,
          padding: const EdgeInsets.only(left: 14, right: 10),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: c.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(label, style: ui.typography.strong(14, color: c.text)),
              if (onTap != null) ...[
                const SizedBox(width: 6),
                Icon(Icons.expand_more_rounded, size: 18, color: c.textSecondary),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _TrendChart extends StatelessWidget {
  const _TrendChart({required this.series, required this.types, required this.vitals});

  final _Series series;
  final List<VitalTypeInfo> types;
  final List<VitalSigns> vitals;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final info = {for (final t in types) t.type: t};
    final bars = <LineChartBarData>[];
    final ys = <double>[];
    final xs = <double>[];
    for (final (i, type) in series.types.indexed) {
      final points = [
        for (final v in vitals)
          if (v.value(type) case final m?) (v, m),
      ];
      ys.addAll(points.map((p) => p.$2.value));
      xs.addAll(points.map((p) => p.$1.measuredAt.millisecondsSinceEpoch.toDouble()));
      bars.add(
        LineChartBarData(
          spots: [
            for (final (v, m) in points)
              FlSpot(v.measuredAt.millisecondsSinceEpoch.toDouble(), m.value),
          ],
          color: i == 0 ? ui.colors.textSecondary : ui.colors.textTertiary,
          barWidth: 2,
          dashArray: i == 0 ? null : [6, 4],
          dotData: FlDotData(
            getDotPainter: (spot, _, _, index) => FlDotCirclePainter(
              radius: i == 0 ? 5 : 4,
              color: originColor(context, points[index].$1.origin),
              strokeWidth: 2,
              strokeColor: ui.colors.surface,
            ),
          ),
        ),
      );
    }
    if (ys.isEmpty) return const SizedBox.shrink();
    // La banda es la referencia del primer tipo (la sistólica en la presión).
    final ref = info[series.types.first];
    final low = [...ys, ?ref?.referenceMin].reduce((a, b) => a < b ? a : b);
    final high = [...ys, ?ref?.referenceMax].reduce((a, b) => a > b ? a : b);
    final pad = ((high - low).abs() * 0.15).clamp(1, double.infinity).toDouble();
    final minX = xs.reduce((a, b) => a < b ? a : b);
    final maxX = xs.reduce((a, b) => a > b ? a : b);
    final span = maxX - minX;
    final edgePad = span == 0 ? 3600000.0 * 12 : span * 0.04;
    final band = ref?.referenceMin != null || ref?.referenceMax != null;
    // Las etiquetas en los extremos se encimarían con las del intervalo.
    bool edge(double value, TitleMeta meta) => value == meta.min || value == meta.max;

    return Semantics(
      label: '${series.label}: ${ys.length} valores',
      child: LineChart(
        LineChartData(
          minX: minX - edgePad,
          maxX: maxX + edgePad,
          minY: low - pad,
          maxY: high + pad,
          lineBarsData: bars,
          rangeAnnotations: RangeAnnotations(
            horizontalRangeAnnotations: [
              if (band)
                HorizontalRangeAnnotation(
                  y1: ref?.referenceMin ?? low - pad,
                  y2: ref?.referenceMax ?? high + pad,
                  color: ui.colors.primary.withValues(alpha: 0.07),
                ),
            ],
          ),
          extraLinesData: ExtraLinesData(
            horizontalLines: [
              for (final y in [?ref?.referenceMin, ?ref?.referenceMax])
                HorizontalLine(y: y, color: ui.colors.border, strokeWidth: 1, dashArray: [4, 4]),
            ],
          ),
          gridData: FlGridData(
            drawVerticalLine: false,
            getDrawingHorizontalLine: (_) =>
                FlLine(color: ui.colors.border.withValues(alpha: 0.6), strokeWidth: 1),
          ),
          borderData: FlBorderData(show: false),
          lineTouchData: LineTouchData(
            touchTooltipData: LineTouchTooltipData(
              getTooltipColor: (_) => ui.colors.text,
              getTooltipItems: (spots) => [
                for (final s in spots)
                  LineTooltipItem(
                    '${_num(s.y, ref?.decimals ?? 0)} ${ref?.unit ?? ''}\n'
                    '${dayMonth(DateTime.fromMillisecondsSinceEpoch(s.x.toInt()))}',
                    ui.typography.strong(12, color: ui.colors.surface),
                  ),
              ],
            ),
          ),
          titlesData: FlTitlesData(
            topTitles: const AxisTitles(),
            rightTitles: const AxisTitles(),
            bottomTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 24,
                interval: (span / 3).clamp(3600000, double.infinity).toDouble(),
                getTitlesWidget: (value, meta) {
                  if (edge(value, meta)) return const SizedBox.shrink();
                  final d = DateTime.fromMillisecondsSinceEpoch(value.toInt());
                  return SideTitleWidget(
                    meta: meta,
                    child: Text(dayMonth(d), style: ui.text.meta.copyWith(fontSize: 11)),
                  );
                },
              ),
            ),
            leftTitles: AxisTitles(
              sideTitles: SideTitles(
                showTitles: true,
                reservedSize: 38,
                getTitlesWidget: (value, meta) {
                  if (edge(value, meta)) return const SizedBox.shrink();
                  return SideTitleWidget(
                    meta: meta,
                    child: Text(
                      _num(value, ref?.decimals ?? 0),
                      style: ui.text.meta.copyWith(fontSize: 11),
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.series, required this.types, required this.vitals});

  final _Series series;
  final List<VitalTypeInfo> types;
  final List<VitalSigns> vitals;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final origins = {
      for (final v in vitals)
        if (series.types.any((t) => v.value(t) != null)) v.origin,
    };
    final ref = _reference(types.where((t) => t.type == series.types.first).firstOrNull);
    Widget item(Widget mark, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        mark,
        const SizedBox(width: 6),
        Text(label, style: ui.text.meta),
      ],
    );
    Widget line({bool dashed = false}) => SizedBox(
      width: 16,
      child: dashed
          ? Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                for (var i = 0; i < 3; i++) Container(width: 4, height: 2, color: c.textTertiary),
              ],
            )
          : Container(height: 2, color: c.textSecondary),
    );
    return Wrap(
      spacing: 14,
      runSpacing: 6,
      children: [
        for (final o in vitalOriginLabels.keys.where(origins.contains))
          item(
            Container(
              width: 9,
              height: 9,
              decoration: BoxDecoration(color: originColor(context, o), shape: BoxShape.circle),
            ),
            vitalOriginLabels[o]!,
          ),
        if (series.types.length > 1) ...[
          item(line(), 'Sistólica'),
          item(line(dashed: true), 'Diastólica'),
        ],
        if (ref != null)
          item(
            Container(
              width: 14,
              height: 10,
              decoration: BoxDecoration(
                color: c.primary.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            'Referencia $ref',
          ),
      ],
    );
  }
}

/// Tomas del periodo, la más reciente primero. «Ver todas» abre el resto en una hoja.
class VitalsTakes extends StatelessWidget {
  const VitalsTakes({super.key, required this.types, required this.vitals, this.limit = 5});

  final List<VitalTypeInfo> types;

  /// En orden cronológico (como llegan del servidor).
  final List<VitalSigns> vitals;
  final int limit;

  @override
  Widget build(BuildContext context) {
    final recent = vitals.reversed.toList();
    return UiSection(
      title: 'Tomas',
      bare: true,
      action: recent.length > limit
          ? UiButton(
              label: 'Ver todas',
              size: UiButtonSize.sm,
              variant: UiButtonVariant.text,
              onPressed: () => showUiSheet<void>(
                context: context,
                isScrollControlled: true,
                desktopPlacement: UiSheetPlacement.side,
                builder: (_) => UiSheet(
                  title: 'Tomas',
                  subtitle: '${recent.length} en el periodo',
                  child: _TakesList(types: types, takes: recent),
                ),
              ),
            )
          : null,
      child: recent.isEmpty
          ? const UiEmptyState(icon: Icons.monitor_heart_outlined, title: 'Sin tomas en el periodo')
          : _TakesList(types: types, takes: recent.take(limit).toList()),
    );
  }
}

class _TakesList extends StatelessWidget {
  const _TakesList({required this.types, required this.takes});

  final List<VitalTypeInfo> types;
  final List<VitalSigns> takes;

  @override
  Widget build(BuildContext context) {
    final info = {for (final t in types) t.type: t};
    return UiItemList(
      children: [for (final v in takes) _TakeItem(vitals: v, info: info)],
    );
  }
}

class _TakeItem extends StatelessWidget {
  const _TakeItem({required this.vitals, required this.info});

  final VitalSigns vitals;
  final Map<String, VitalTypeInfo> info;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final readings = _readings(vitals, info);
    final out = readings.any((r) => r.out);
    final red = UiTone.error.foreground(c);
    final at = vitals.measuredAt.toLocal();
    return UiListItem(
      leading: Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: originColor(context, vitals.origin),
            shape: BoxShape.circle,
          ),
        ),
      ),
      title: '${dayMonth(at)} · ${_hm(at)}',
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 2,
            children: [
              for (final r in readings)
                Text(
                  '${_abbr[r.key] ?? r.label} ${r.value}${r.out && r.arrow.isNotEmpty ? ' ${r.arrow}' : ''}',
                  semanticsLabel:
                      '${r.label} ${r.value} ${r.unit}${r.out ? ', fuera de referencia' : ''}',
                  style: ui.text.support.copyWith(
                    color: r.out ? red : c.text,
                    fontWeight: r.out ? FontWeight.w700 : null,
                  ),
                ),
            ],
          ),
          if (vitals.note != null && vitals.note!.trim().isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('«${vitals.note!.trim()}»', style: ui.text.meta),
            ),
        ],
      ),
      meta: [
        vitalOriginLabels[vitals.origin] ?? vitals.origin,
        if (vitals.authorName.isNotEmpty) vitals.authorName,
      ].join(' · '),
      trailing: out ? const UiStatusChip('Fuera de rango', tone: UiTone.error) : null,
    );
  }
}

// ═════════════════════════ pestaña Signos de la ficha ═════════════════════════

DateTime _since(int days, DateTime now) => now.subtract(Duration(days: days));

/// Signos vitales en la ficha del paciente (HU-021, HU-023).
///
/// Sólo la ve enfermería o un médico con `vitals.create`; al médico le hace falta
/// además un acceso vigente que cubra signos vitales. A quien no tiene rol clínico la
/// sección no le aparece. Registrar exige la asociación activa.
class VitalsSection extends StatefulWidget {
  const VitalsSection({
    super.key,
    required this.organizationId,
    required this.patientId,
    required this.enrollmentActive,
    this.patientName,
    this.now,
  });

  final String organizationId;
  final String patientId;
  final bool enrollmentActive;
  final String? patientName;
  final DateTime? now;

  @override
  State<VitalsSection> createState() => _VitalsSectionState();
}

class _VitalsSectionState extends State<VitalsSection> {
  final _repo = serviceLocator<ClinicalRepository>();
  bool _loading = true;
  bool _hidden = false;
  String? _message;
  VitalSigns? _latest;
  List<VitalTypeInfo> _types = const [];
  List<VitalSigns> _vitals = const [];
  int _days = 30;
  int _req = 0;

  DateTime get _now => widget.now ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final ticket = ++_req;
    final latest = await _repo.latestVitals(widget.organizationId, widget.patientId);
    final series = await _repo.vitalsSeries(
      widget.organizationId,
      widget.patientId,
      from: _since(_days, _now),
    );
    if (!mounted || ticket != _req) return;
    setState(() {
      _loading = false;
      switch ((latest, series)) {
        case (Success(value: final l), Success(value: final s)):
          _latest = l.$1;
          _types = l.$2;
          _vitals = s;
          _message = null;
        case (FailureResult(failure: final f), _) || (_, FailureResult(failure: final f)):
          final code = f is ClinicalFailure ? f.code : null;
          _hidden = code != 'SIN_ACCESO_CLINICO';
          _message = 'Necesitas un acceso vigente que cubra signos vitales para verlos.';
      }
    });
  }

  Future<void> _record() async {
    final saved = await recordVitalsFor(
      context,
      organizationId: widget.organizationId,
      patientId: widget.patientId,
      patientName: widget.patientName,
      types: _types,
    );
    if (saved && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_hidden) return const SizedBox.shrink();
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_message != null) {
      return UiNotice(
        tone: UiTone.info,
        icon: Icons.lock_outline_rounded,
        title: 'Sin acceso a signos vitales',
        body: _message,
      );
    }
    final latest = _latest;
    if (latest == null) {
      final name = widget.patientName?.split(' ').first;
      return UiEmptyState(
        icon: Icons.monitor_heart_outlined,
        title: 'Aún no hay signos registrados',
        body: widget.enrollmentActive
            ? 'Cuando registres la primera toma${name == null ? '' : ' de $name'}, aquí verás '
                  'sus valores y cómo cambian.'
            : 'No hay tomas registradas.',
        action: widget.enrollmentActive
            ? UiButton(
                label: 'Registrar signos',
                icon: Icons.monitor_heart_outlined,
                onPressed: _record,
              )
            : null,
      );
    }

    final grid = LatestVitalsGrid(latest: latest, types: _types, now: _now);
    final evolution = VitalsEvolution(
      types: _types,
      vitals: _vitals,
      periodDays: _days,
      onPeriodChanged: (d) {
        setState(() => _days = d);
        _load();
      },
    );
    final takes = VitalsTakes(types: _types, vitals: _vitals, limit: context.uiWide ? 5 : 4);
    if (context.uiWide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 135,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [grid, const SizedBox(height: 28), evolution],
            ),
          ),
          const SizedBox(width: 28),
          Expanded(flex: 100, child: takes),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [grid, const SizedBox(height: 24), evolution, const SizedBox(height: 24), takes],
    );
  }
}

// ═════════════════════════ registrar una toma ═════════════════════════

class VitalsInput {
  const VitalsInput(this.values, this.measuredAt, this.note);

  final Map<String, double> values;
  final DateTime measuredAt;
  final String note;
}

/// Hoja para registrar una toma (HU-021) o un autorregistro (HU-022).
Future<VitalsInput?> showRecordVitalsSheet(
  BuildContext context,
  List<VitalTypeInfo> types, {
  String? patientName,
  bool selfReport = false,
  DateTime Function()? clock,
}) => showUiSheet<VitalsInput>(
  context: context,
  isScrollControlled: true,
  desktopPlacement: UiSheetPlacement.side,
  builder: (_) => RecordVitalsSheet(
    types: types,
    patientName: patientName,
    selfReport: selfReport,
    clock: clock,
  ),
);

/// La presión en un renglón (sistólica / diastólica); el resto en dos columnas con su unidad
/// y su referencia. Fuera de referencia avisa en ámbar sin bloquear; fuera del rango posible
/// es un error.
class RecordVitalsSheet extends StatefulWidget {
  const RecordVitalsSheet({
    super.key,
    required this.types,
    this.patientName,
    this.selfReport = false,
    this.clock,
  });

  final List<VitalTypeInfo> types;
  final String? patientName;
  final bool selfReport;
  final DateTime Function()? clock;

  @override
  State<RecordVitalsSheet> createState() => _RecordVitalsSheetState();
}

class _RecordVitalsSheetState extends State<RecordVitalsSheet> {
  final _controllers = <String, TextEditingController>{};
  final _note = TextEditingController();
  late DateTime _when = _clock();
  bool _whenChanged = false;
  bool _tried = false;
  String? _error;

  DateTime _clock() => widget.clock?.call() ?? DateTime.now();

  TextEditingController _c(String type) =>
      _controllers.putIfAbsent(type, () => TextEditingController()..addListener(_changed));

  void _changed() => setState(() => _error = null);

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    _note.dispose();
    super.dispose();
  }

  double? _value(String type) => double.tryParse(_c(type).text.trim().replaceAll(',', '.'));

  /// Error del campo: fuera del rango posible o no es número.
  String? _fieldError(VitalTypeInfo t) {
    final raw = _c(t.type).text.trim();
    if (raw.isEmpty) return null;
    final v = _value(t.type);
    if (v == null || v < t.technicalMin || v > t.technicalMax) {
      return 'Entre ${_num(t.technicalMin, t.decimals)} y ${_num(t.technicalMax, t.decimals)}';
    }
    return null;
  }

  String? _fieldWarning(VitalTypeInfo t) {
    final v = _value(t.type);
    if (v == null || _fieldError(t) != null) return null;
    final dir = _direction(v, t);
    return dir == null ? null : '$dir · ref. ${_reference(t)}';
  }

  Future<void> _pickWhen() async {
    final now = _clock();
    final date = await showDatePicker(
      context: context,
      initialDate: _when,
      firstDate: now.subtract(const Duration(days: 30)),
      lastDate: now,
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_when));
    if (time == null) return;
    setState(() {
      _when = DateTime(date.year, date.month, date.day, time.hour, time.minute);
      _whenChanged = true;
    });
  }

  void _save() {
    setState(() => _tried = true);
    final values = <String, double>{};
    for (final t in widget.types) {
      if (_c(t.type).text.trim().isEmpty) continue;
      if (_fieldError(t) != null) {
        setState(() => _error = 'Revisa los valores marcados.');
        return;
      }
      values[t.type] = _value(t.type)!;
    }
    if (values.isEmpty) {
      setState(() => _error = 'Registra al menos una medición.');
      return;
    }
    if (values.containsKey('PRESION_SISTOLICA') != values.containsKey('PRESION_DIASTOLICA')) {
      setState(() => _error = 'La presión lleva sistólica y diastólica juntas.');
      return;
    }
    if (_when.isAfter(_clock().add(const Duration(minutes: 5)))) {
      setState(() => _error = 'La fecha de medición no puede ser futura.');
      return;
    }
    Navigator.of(context).pop(VitalsInput(values, _when, _note.text.trim()));
  }

  Widget _field(VitalTypeInfo t, {String? label, String? unitOverride}) {
    final ref = _reference(t);
    return UiField(
      label: label ?? _shortVitalLabels[t.type] ?? t.label,
      controller: _c(t.type),
      unit: unitOverride ?? t.unit,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))],
      textInputAction: TextInputAction.next,
      help: ref == null ? null : 'Ref. $ref',
      warning: _fieldWarning(t),
      error: _fieldError(t),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final byType = {for (final t in widget.types) t.type: t};
    final sys = byType['PRESION_SISTOLICA'];
    final dia = byType['PRESION_DIASTOLICA'];
    final rest = widget.types.where((t) => !_pressure.contains(t.type)).toList();
    final now = _clock();
    final whenLabel = _whenChanged
        ? momentLabel(_when, now)
        : 'Ahora · ${dayMonth(_when)}, ${_hm(_when)}';
    final pressureMissing =
        _tried &&
        sys != null &&
        dia != null &&
        (_c(sys.type).text.trim().isEmpty != _c(dia.type).text.trim().isEmpty);

    return UiSheet(
      title: widget.selfReport ? 'Registrar mis signos vitales' : 'Registrar signos vitales',
      subtitle: widget.selfReport
          ? 'Se guarda como autorregistro: el personal lo ve distinto de una medición clínica.'
          : widget.patientName,
      actions: [
        UiButton(
          label: 'Descartar',
          variant: UiButtonVariant.secondary,
          expand: true,
          onPressed: () => Navigator.of(context).pop(),
        ),
        UiButton(label: 'Guardar toma', expand: true, onPressed: _save),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
            decoration: BoxDecoration(color: c.background, borderRadius: BorderRadius.circular(16)),
            child: Row(
              children: [
                Icon(Icons.schedule_rounded, size: 18, color: c.textSecondary),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Medido', style: ui.text.meta),
                      Text(whenLabel, style: ui.typography.strong(14, color: c.text)),
                    ],
                  ),
                ),
                UiButton(
                  label: 'Cambiar',
                  size: UiButtonSize.sm,
                  variant: UiButtonVariant.text,
                  onPressed: _pickWhen,
                ),
              ],
            ),
          ),
          if (sys != null && dia != null) ...[
            const SizedBox(height: 20),
            Text('Presión arterial', style: ui.typography.strong(13, color: c.text, height: 1.2)),
            const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _pressureField(sys, 'sistólica')),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 30, 8, 0),
                  child: Text(
                    '/',
                    style: ui.typography.strong(22, color: c.textTertiary, height: 1),
                  ),
                ),
                Expanded(child: _pressureField(dia, 'diastólica')),
              ],
            ),
            if (pressureMissing)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Escribe la sistólica y la diastólica.',
                  style: ui.typography.strong(12.5, color: c.danger),
                ),
              ),
          ],
          const SizedBox(height: 20),
          LayoutBuilder(
            builder: (context, box) {
              const gap = 12.0;
              final w = (box.maxWidth - gap) / 2;
              return Wrap(
                spacing: gap,
                runSpacing: 16,
                children: [for (final t in rest) SizedBox(width: w, child: _field(t))],
              );
            },
          ),
          const SizedBox(height: 20),
          UiField(
            label: 'Nota (opcional)',
            controller: _note,
            lines: 2,
            hint: 'Ej. tomada en reposo, brazo izquierdo',
          ),
          const SizedBox(height: 12),
          Text(
            'Llena sólo lo que mediste. La toma no se puede editar después.',
            style: ui.text.meta,
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            UiNotice(tone: UiTone.error, icon: Icons.error_outline_rounded, body: _error),
          ],
        ],
      ),
    );
  }

  /// Campo de la presión: la etiqueta va arriba del renglón, así que aquí sólo la unidad
  /// dice cuál es.
  Widget _pressureField(VitalTypeInfo t, String which) {
    final ref = _reference(t);
    return Semantics(
      label: 'Presión $which',
      child: UiField(
        label: which[0].toUpperCase() + which.substring(1),
        controller: _c(t.type),
        unit: t.unit,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        textInputAction: TextInputAction.next,
        help: ref == null ? null : 'Ref. $ref',
        warning: _fieldWarning(t),
        error: _fieldError(t),
      ),
    );
  }
}

/// Aviso al guardar: éxito normal, o ámbar diciendo qué quedó fuera de referencia.
void _notify(BuildContext context, AppResult<VitalSigns> result, List<VitalTypeInfo> types) {
  switch (result) {
    case Success(value: final v):
      final info = {for (final t in types) t.type: t};
      final out = _readings(v, info).where((r) => r.out).toList();
      if (out.isEmpty) {
        showUiToast(
          context,
          'Toma registrada',
          icon: Icons.check_circle_outline_rounded,
          tone: UiTone.success,
        );
      } else {
        final what = out.map((r) => '${r.label} (${r.value})').join(', ');
        showUiToast(
          context,
          'Toma registrada',
          subtitle: out.length == 1 ? '$what fuera de referencia' : 'Fuera de referencia: $what',
          icon: Icons.warning_amber_rounded,
          tone: UiTone.warning,
        );
      }
    case FailureResult(failure: final f):
      showUiToast(
        context,
        'No se guardó la toma',
        subtitle: f.message,
        icon: Icons.error_outline_rounded,
        tone: UiTone.error,
      );
  }
}

/// Registra una toma desde la ficha (HU-021). Devuelve true si se guardó.
Future<bool> recordVitalsFor(
  BuildContext context, {
  required String organizationId,
  required String patientId,
  String? patientName,
  List<VitalTypeInfo>? types,
}) async {
  final repo = serviceLocator<ClinicalRepository>();
  var catalog = types;
  if (catalog == null || catalog.isEmpty) {
    final latest = await repo.latestVitals(organizationId, patientId);
    if (!context.mounted) return false;
    switch (latest) {
      case Success(value: final v):
        catalog = v.$2;
      case FailureResult(failure: final f):
        showUiToast(
          context,
          'No pudimos abrir el registro',
          subtitle: f.message,
          icon: Icons.error_outline_rounded,
          tone: UiTone.error,
        );
        return false;
    }
  }
  final input = await showRecordVitalsSheet(context, catalog, patientName: patientName);
  if (input == null || !context.mounted) return false;
  final result = await repo.recordVitals(
    organizationId,
    patientId,
    values: input.values,
    measuredAt: input.measuredAt,
    note: input.note,
    idempotencyKey: IdempotencyKey.generate(),
  );
  if (!context.mounted) return false;
  _notify(context, result, catalog);
  return result is Success;
}

/// Signos vitales del propio paciente o de un representado (HU-022, HU-023).
///
/// Una serie por organización: el autorregistro se guarda en la que se elija y la ve
/// el personal de esa organización, marcado como tal. Ver exige `viewHistory` al
/// tutor y registrar `recordVitals`; el servidor lo vuelve a comprobar.
class SubjectVitalsSection extends StatefulWidget {
  const SubjectVitalsSection({super.key, this.patientId, this.canRecord = true});

  final String? patientId;
  final bool canRecord;

  @override
  State<SubjectVitalsSection> createState() => _SubjectVitalsSectionState();
}

class _SubjectVitalsSectionState extends State<SubjectVitalsSection> {
  final _repo = serviceLocator<ClinicalRepository>();
  AppResult<(List<VitalTypeInfo>, List<OrganizationVitals>)>? _result;
  String? _org;
  int _days = 30;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final result = await _repo.subjectVitals(
      patientId: widget.patientId,
      from: _since(_days, DateTime.now()),
    );
    if (mounted) setState(() => _result = result);
  }

  Future<void> _record(List<VitalTypeInfo> types, String org) async {
    final input = await showRecordVitalsSheet(context, types, selfReport: true);
    if (input == null || !mounted) return;
    final result = await _repo.recordSubjectVitals(
      org,
      patientId: widget.patientId,
      values: input.values,
      measuredAt: input.measuredAt,
      note: input.note,
      idempotencyKey: IdempotencyKey.generate(),
    );
    if (!mounted) return;
    _notify(context, result, types);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final result = _result;
    return switch (result) {
      null => const Padding(
        padding: EdgeInsets.all(24),
        child: Center(child: CircularProgressIndicator()),
      ),
      FailureResult(failure: final f) => UiNotice(
        tone: UiTone.error,
        icon: Icons.error_outline_rounded,
        title: 'No pudimos cargar los signos',
        body: f.message,
      ),
      Success(value: (_, final orgs)) when orgs.isEmpty => UiCard(
        child: UiEmptyState(
          icon: Icons.monitor_heart_outlined,
          title: 'Sin signos vitales',
          body: widget.patientId == null
              ? 'Aún no estás asociado a ninguna clínica.'
              : 'Aún no está asociado a ninguna clínica.',
        ),
      ),
      Success(value: (final types, final orgs)) => () {
        final current = orgs.firstWhere((o) => o.organizationId == _org, orElse: () => orgs.first);
        final record = widget.canRecord ? () => _record(types, current.organizationId) : null;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.patientId == null
                        ? 'Los que toma la clínica y los que registras tú.'
                        : 'Los que toma la clínica y los que registras tú por él o ella.',
                    style: ui.text.meta,
                  ),
                ),
                if (record != null) ...[
                  const SizedBox(width: 12),
                  UiButton(
                    label: 'Registrar toma',
                    icon: Icons.monitor_heart_outlined,
                    size: UiButtonSize.sm,
                    onPressed: record,
                  ),
                ],
              ],
            ),
            const SizedBox(height: 16),
            if (orgs.length > 1) ...[
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final o in orgs)
                    UiPill(
                      label: o.organizationName.isNotEmpty ? o.organizationName : 'Clínica',
                      selected: o.organizationId == current.organizationId,
                      onPressed: () => setState(() => _org = o.organizationId),
                    ),
                ],
              ),
              const SizedBox(height: 16),
            ],
            KeyedSubtree(
              key: ValueKey(current.organizationId),
              child: _SubjectVitalsBody(
                types: types,
                vitals: current.vitals,
                periodDays: _days,
                onPeriodChanged: (d) {
                  setState(() => _days = d);
                  _load();
                },
              ),
            ),
          ],
        );
      }(),
    };
  }
}

/// Última toma, evolución y tomas; en ventana ancha las tomas van a la derecha.
class _SubjectVitalsBody extends StatelessWidget {
  const _SubjectVitalsBody({
    required this.types,
    required this.vitals,
    required this.periodDays,
    required this.onPeriodChanged,
  });

  final List<VitalTypeInfo> types;
  final List<VitalSigns> vitals;
  final int periodDays;
  final ValueChanged<int> onPeriodChanged;

  @override
  Widget build(BuildContext context) {
    VitalSigns? latest;
    for (final v in vitals) {
      if (latest == null || v.measuredAt.isAfter(latest.measuredAt)) latest = v;
    }
    final grid = latest == null ? null : LatestVitalsGrid(latest: latest, types: types);
    final evolution = VitalsEvolution(
      types: types,
      vitals: vitals,
      periodDays: periodDays,
      onPeriodChanged: onPeriodChanged,
    );
    final takes = VitalsTakes(types: types, vitals: vitals, limit: context.uiWide ? 5 : 4);
    if (context.uiWide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 135,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (grid != null) ...[grid, const SizedBox(height: 28)],
                evolution,
              ],
            ),
          ),
          const SizedBox(width: 28),
          Expanded(flex: 100, child: takes),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (grid != null) ...[grid, const SizedBox(height: 24)],
        evolution,
        const SizedBox(height: 24),
        takes,
      ],
    );
  }
}
