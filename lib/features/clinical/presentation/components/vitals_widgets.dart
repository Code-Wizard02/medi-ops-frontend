import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/network/idempotency_key.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../patients/presentation/components/patient_dialogs.dart' show toast;
import '../../domain/clinical_models.dart';
import '../../infrastructure/clinical_repository.dart';
import 'clinical_dialogs.dart' show formatDateTime;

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

/// Evolución de signos vitales (HU-023): periodo, tipo, gráfica por origen y tomas.
///
/// Cada punto lleva el color de su origen (enfermería, médico o autorregistro) y la
/// leyenda lo dice en texto. La banda sombreada es el rango de referencia.
class VitalsPanel extends StatefulWidget {
  const VitalsPanel({
    super.key,
    required this.types,
    required this.vitals,
    required this.periodDays,
    required this.onPeriodChanged,
    this.onRecord,
    this.header,
  });

  final List<VitalTypeInfo> types;
  final List<VitalSigns> vitals;
  final int periodDays;
  final ValueChanged<int> onPeriodChanged;
  final VoidCallback? onRecord;
  final Widget? header;

  @override
  State<VitalsPanel> createState() => _VitalsPanelState();
}

class _VitalsPanelState extends State<VitalsPanel> {
  String? _selected;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final colors = AppColors.of(context);
    final series = _seriesFor(widget.types);
    final withData = series
        .where((s) => widget.vitals.any((v) => s.types.any((t) => v.value(t) != null)))
        .toList();
    final selected = withData.where((s) => s.key == _selected).firstOrNull ?? withData.firstOrNull;
    final hasData = widget.vitals.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (widget.header != null) Expanded(child: widget.header!) else const Spacer(),
            if (widget.onRecord != null)
              ShadButton(
                size: ShadButtonSize.sm,
                leading: const Icon(LucideIcons.plus, size: 14),
                onPressed: widget.onRecord,
                child: const Text('Registrar toma'),
              ),
          ],
        ),
        AppDimensions.gap12,
        // Los cuatro periodos comparten el ancho: no se desbordan en un teléfono angosto.
        UiSegmentedToggle<int>.raised(
          segments: const [
            UiSegment(value: 7, label: '7 días'),
            UiSegment(value: 30, label: '30 días'),
            UiSegment(value: 90, label: '90 días'),
            UiSegment(value: 365, label: '1 año'),
          ],
          value: widget.periodDays,
          onChanged: widget.onPeriodChanged,
        ),
        AppDimensions.gap12,
        if (!hasData)
          Text('Sin tomas en este periodo.',
              style: AppTypography.bodySmall(context).copyWith(color: colors.textMuted))
        else ...[
          _LatestRow(vitals: widget.vitals),
          AppDimensions.gap16,
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in withData)
                UiPill(
                  label: s.label,
                  selected: s.key == selected?.key,
                  onPressed: () => setState(() => _selected = s.key),
                ),
            ],
          ),
          AppDimensions.gap12,
          if (selected != null)
            SizedBox(
              height: 220,
              child: _TrendChart(
                series: selected,
                types: widget.types,
                vitals: widget.vitals,
              ),
            ),
          AppDimensions.gap8,
          Wrap(
            spacing: 16,
            children: [
              for (final origin in vitalOriginLabels.keys)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: originColor(context, origin),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(vitalOriginLabels[origin]!,
                      style: ui.typography.body(12, color: ui.colors.textSecondary)),
                ]),
            ],
          ),
          AppDimensions.gap16,
          for (final v in widget.vitals.reversed.take(5)) _VitalsTile(vitals: v),
        ],
      ],
    );
  }
}

/// El valor más reciente de cada tipo en el periodo, con su fecha y origen.
class _LatestRow extends StatelessWidget {
  const _LatestRow({required this.vitals});

  final List<VitalSigns> vitals;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    // La serie llega de la más antigua a la más reciente: la última escritura gana.
    final latest = <String, (VitalSigns, VitalMeasurement)>{
      for (final v in vitals)
        for (final m in v.measurements) m.type: (v, m),
    };
    final items = <(String, String, bool, VitalSigns)>[];
    final systolic = latest['PRESION_SISTOLICA'];
    final diastolic = latest['PRESION_DIASTOLICA'];
    if (systolic != null && diastolic != null) {
      items.add((
        'Presión',
        '${systolic.$2.value.toStringAsFixed(0)}/${diastolic.$2.value.toStringAsFixed(0)} mmHg',
        systolic.$2.outOfReference || diastolic.$2.outOfReference,
        systolic.$1,
      ));
    }
    for (final (v, m) in latest.values.where((e) => !_pressure.contains(e.$2.type))) {
      items.add((m.label, m.display, m.outOfReference, v));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Valores más recientes del periodo',
            style: ui.typography.body(13, color: ui.colors.textSecondary)),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final (label, value, warn, v) in items)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: warn ? ui.colors.warning.withValues(alpha: 0.10) : ui.colors.surfaceAlt,
                  borderRadius: ui.shape.groupRadius,
                  border: Border.all(
                      color: warn ? ui.colors.warning.withValues(alpha: 0.5) : ui.colors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: ui.typography.body(12, color: ui.colors.textSecondary)),
                    const SizedBox(height: 2),
                    Text(value, style: ui.typography.strong(17, color: ui.colors.text)),
                    Text(
                      '${formatDateTime(v.measuredAt)} · '
                      '${vitalOriginLabels[v.origin] ?? v.origin}',
                      style: ui.typography.body(11, color: ui.colors.textTertiary),
                    ),
                    if (warn)
                      Text('Fuera de referencia',
                          style: ui.typography.strong(11, color: ui.colors.warning)),
                  ],
                ),
              ),
          ],
        ),
      ],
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
    for (final (i, type) in series.types.indexed) {
      final points = [
        for (final v in vitals)
          if (v.value(type) case final m?) (v, m),
      ];
      ys.addAll(points.map((p) => p.$2.value));
      bars.add(LineChartBarData(
        spots: [
          for (final (v, m) in points)
            FlSpot(v.measuredAt.millisecondsSinceEpoch.toDouble(), m.value),
        ],
        color: i == 0 ? ui.colors.textSecondary : ui.colors.textTertiary,
        barWidth: 2,
        dashArray: i == 0 ? null : [6, 4],
        dotData: FlDotData(
          getDotPainter: (spot, _, _, index) => FlDotCirclePainter(
            radius: 4.5,
            color: originColor(context, points[index].$1.origin),
            strokeWidth: 1.5,
            strokeColor: ui.colors.surface,
          ),
        ),
      ));
    }
    if (ys.isEmpty) return const SizedBox.shrink();
    final ref = info[series.types.first];
    final low = [...ys, ?ref?.referenceMin].reduce((a, b) => a < b ? a : b);
    final high = [...ys, ?ref?.referenceMax].reduce((a, b) => a > b ? a : b);
    final pad = ((high - low).abs() * 0.15).clamp(1, double.infinity).toDouble();
    final xs = vitals.map((v) => v.measuredAt.millisecondsSinceEpoch.toDouble());
    final minX = xs.reduce((a, b) => a < b ? a : b);
    final maxX = xs.reduce((a, b) => a > b ? a : b);
    // Un tipo: banda del rango de referencia. Presión: dos bandas se encimarían, así
    // que se marca el límite superior de cada una con una línea punteada.
    final single = series.types.length == 1;
    final bands = <HorizontalRangeAnnotation>[
      if (single && (ref?.referenceMin != null || ref?.referenceMax != null))
        HorizontalRangeAnnotation(
          y1: ref?.referenceMin ?? low - pad,
          y2: ref?.referenceMax ?? high + pad,
          color: ui.colors.success.withValues(alpha: 0.08),
        ),
    ];
    final limits = <HorizontalLine>[
      if (!single)
        for (final t in series.types)
          if (info[t]?.referenceMax case final double max)
            HorizontalLine(
              y: max,
              color: ui.colors.success.withValues(alpha: 0.6),
              strokeWidth: 1,
              dashArray: [4, 4],
            ),
    ];
    // Las etiquetas en los extremos se encimarían con las del intervalo.
    bool edge(double value, TitleMeta meta) => value == meta.min || value == meta.max;

    return LineChart(
      LineChartData(
        minX: minX == maxX ? minX - 3600000 : minX,
        maxX: minX == maxX ? maxX + 3600000 : maxX,
        minY: low - pad,
        maxY: high + pad,
        lineBarsData: bars,
        rangeAnnotations: RangeAnnotations(horizontalRangeAnnotations: bands),
        extraLinesData: ExtraLinesData(horizontalLines: limits),
        gridData: FlGridData(
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) => FlLine(color: ui.colors.border, strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        lineTouchData: LineTouchData(
          touchTooltipData: LineTouchTooltipData(
            getTooltipColor: (_) => ui.colors.text,
            getTooltipItems: (spots) => [
              for (final s in spots)
                LineTooltipItem(
                  '${s.y.toStringAsFixed(ref?.decimals ?? 0)} ${ref?.unit ?? ''}\n'
                  '${formatDateTime(DateTime.fromMillisecondsSinceEpoch(s.x.toInt()))}',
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
              reservedSize: 26,
              interval: ((maxX - minX) / 4).clamp(3600000, double.infinity).toDouble(),
              getTitlesWidget: (value, meta) {
                if (edge(value, meta)) return const SizedBox.shrink();
                final d = DateTime.fromMillisecondsSinceEpoch(value.toInt());
                return SideTitleWidget(
                  meta: meta,
                  child: Text('${d.day}/${d.month}',
                      style: ui.typography.body(11, color: ui.colors.textSecondary)),
                );
              },
            ),
          ),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 40,
              getTitlesWidget: (value, meta) => edge(value, meta)
                  ? const SizedBox.shrink()
                  : SideTitleWidget(
                      meta: meta,
                      child: Text(value.toStringAsFixed(ref?.decimals ?? 0),
                          style: ui.typography.body(11, color: ui.colors.textSecondary)),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

class _VitalsTile extends StatelessWidget {
  const _VitalsTile({required this.vitals});

  final VitalSigns vitals;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            margin: const EdgeInsets.only(top: 5),
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: originColor(context, vitals.origin),
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  vitals.measurements
                      .map((m) => '${m.label}: ${m.display}${m.outOfReference ? ' ⚠' : ''}')
                      .join(' · '),
                  style: ui.typography.body(13, color: ui.colors.text),
                ),
                Text(
                  '${formatDateTime(vitals.measuredAt)} · '
                  '${vitalOriginLabels[vitals.origin] ?? vitals.origin}'
                  '${vitals.authorName.isNotEmpty ? ' · ${vitals.authorName}' : ''}',
                  style: ui.typography.body(12, color: ui.colors.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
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

/// Una toma con las mediciones que se hayan hecho; la unidad la pone el servidor.
class RecordVitalsDialog extends StatefulWidget {
  const RecordVitalsDialog({super.key, required this.types, this.selfReport = false});

  final List<VitalTypeInfo> types;
  final bool selfReport;

  static Future<VitalsInput?> show(
    BuildContext context,
    List<VitalTypeInfo> types, {
    bool selfReport = false,
  }) =>
      showShadDialog<VitalsInput>(
        context: context,
        builder: (_) => RecordVitalsDialog(types: types, selfReport: selfReport),
      );

  @override
  State<RecordVitalsDialog> createState() => _RecordVitalsDialogState();
}

class _RecordVitalsDialogState extends State<RecordVitalsDialog> {
  final _controllers = <String, TextEditingController>{};
  final _note = TextEditingController();
  DateTime _when = DateTime.now();
  String? _error;

  TextEditingController _c(String type) => _controllers.putIfAbsent(type, TextEditingController.new);

  Future<void> _pickWhen() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _when,
      firstDate: now.subtract(const Duration(days: 30)),
      lastDate: now,
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_when));
    if (time == null) return;
    setState(() => _when = DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  void _save() {
    final values = <String, double>{};
    for (final t in widget.types) {
      final raw = _c(t.type).text.trim().replaceAll(',', '.');
      if (raw.isEmpty) continue;
      final value = double.tryParse(raw);
      if (value == null || value < t.technicalMin || value > t.technicalMax) {
        setState(() => _error = '${t.label}: escribe un valor entre '
            '${t.technicalMin.toStringAsFixed(0)} y ${t.technicalMax.toStringAsFixed(0)} ${t.unit}.');
        return;
      }
      values[t.type] = value;
    }
    if (values.isEmpty) {
      setState(() => _error = 'Registra al menos una medición.');
      return;
    }
    if (values.containsKey('PRESION_SISTOLICA') != values.containsKey('PRESION_DIASTOLICA')) {
      setState(() => _error = 'La presión arterial lleva sistólica y diastólica juntas.');
      return;
    }
    if (_when.isAfter(DateTime.now().add(const Duration(minutes: 5)))) {
      setState(() => _error = 'La fecha de medición no puede ser futura.');
      return;
    }
    Navigator.of(context).pop(VitalsInput(values, _when, _note.text.trim()));
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return ShadDialog(
      title: Text(widget.selfReport ? 'Registrar mis signos vitales' : 'Registrar toma'),
      description: Text(widget.selfReport
          ? 'Se guarda como autorregistro: el personal lo ve distinto de una medición clínica.'
          : 'Llena sólo lo que mediste. La toma no se puede editar después.'),
      constraints: const BoxConstraints(maxWidth: 560),
      actions: [
        ShadButton.outline(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        ShadButton(onPressed: _save, child: const Text('Guardar toma')),
      ],
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 460),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ShadButton.outline(
                size: ShadButtonSize.sm,
                leading: const Icon(LucideIcons.clock, size: 14),
                onPressed: _pickWhen,
                child: Text('Medido: ${formatDateTime(_when)}'),
              ),
              AppDimensions.gap12,
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final t in widget.types)
                    SizedBox(
                      width: 160,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(t.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTypography.bodySmall(context)
                                  .copyWith(color: colors.textMuted)),
                          const SizedBox(height: 4),
                          ShadInput(
                            controller: _c(t.type),
                            trailing: Text(t.unit,
                                style: AppTypography.bodySmall(context)
                                    .copyWith(color: colors.textMuted)),
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
                            ],
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              AppDimensions.gap12,
              ShadInput(controller: _note, placeholder: const Text('Nota (opcional)')),
              if (_error != null) ...[
                AppDimensions.gap8,
                Text(_error!, style: AppTypography.bodySmall(context).copyWith(color: colors.error)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

// ═════════════════════════ secciones ═════════════════════════
class _VitalsCard extends StatelessWidget {
  const _VitalsCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(AppDimensions.space16),
      decoration: BoxDecoration(
        border: Border.all(color: colors.border),
        borderRadius: AppDimensions.borderRadiusLg,
      ),
      child: child,
    );
  }
}

Widget _title(BuildContext context, String text) {
  final colors = AppColors.of(context);
  return Row(children: [
    Icon(LucideIcons.activity, size: 18, color: colors.primary),
    AppDimensions.hGap8,
    Flexible(child: Text(text, style: AppTypography.labelLarge(context))),
  ]);
}

DateTime _since(int days) => DateTime.now().subtract(Duration(days: days));

void _notify(BuildContext context, AppResult<VitalSigns> result) {
  switch (result) {
    case Success(value: final v):
      toast(
        context,
        !v.measurements.any((m) => m.outOfReference)
            ? 'Toma registrada.'
            : 'Toma registrada. Hay valores fuera del rango de referencia.',
      );
    case FailureResult(failure: final f):
      toast(context, f.message, error: true);
  }
}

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
  });

  final String organizationId;
  final String patientId;
  final bool enrollmentActive;

  @override
  State<VitalsSection> createState() => _VitalsSectionState();
}

class _VitalsSectionState extends State<VitalsSection> {
  final _repo = serviceLocator<ClinicalRepository>();
  bool _loading = true;
  bool _hidden = false;
  String? _message;
  List<VitalTypeInfo> _types = const [];
  List<VitalSigns> _vitals = const [];
  int _days = 30;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final latest = await _repo.latestVitals(widget.organizationId, widget.patientId);
    final series = await _repo.vitalsSeries(widget.organizationId, widget.patientId,
        from: _since(_days));
    if (!mounted) return;
    setState(() {
      _loading = false;
      switch ((latest, series)) {
        case (Success(value: final l), Success(value: final s)):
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
      types: _types,
    );
    if (saved && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (_hidden) return const SizedBox.shrink();
    final colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppDimensions.space16),
      child: _VitalsCard(
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _message != null
                ? Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    _title(context, 'Signos vitales'),
                    AppDimensions.gap8,
                    Text(_message!,
                        style: AppTypography.bodySmall(context).copyWith(color: colors.textMuted)),
                  ])
                : VitalsPanel(
                    header: _title(context, 'Signos vitales'),
                    types: _types,
                    vitals: _vitals,
                    periodDays: _days,
                    onPeriodChanged: (d) {
                      setState(() => _days = d);
                      _load();
                    },
                    onRecord: widget.enrollmentActive ? _record : null,
                  ),
      ),
    );
  }
}

/// La última toma en rejilla, para el resumen de la ficha. Lo fuera de referencia se marca.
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
    return UiCard(
      padding: const EdgeInsets.all(14),
      child: FutureBuilder(
        future: _future,
        builder: (context, snap) {
          final result = snap.data;
          if (result == null) {
            return const SizedBox(
              height: 60,
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            );
          }
          final latest = switch (result) {
            Success(value: final v) => v.$1,
            FailureResult() => null,
          };
          if (latest == null) {
            return Text(
              result is FailureResult ? 'No se pudieron cargar los signos.' : 'Sin tomas registradas.',
              style: ui.text.support,
            );
          }
          final cells = <(String, String, String, bool)>[];
          final sys = latest.value('PRESION_SISTOLICA');
          final dia = latest.value('PRESION_DIASTOLICA');
          if (sys != null && dia != null) {
            cells.add((
              'Presión arterial',
              '${sys.value.toStringAsFixed(0)}/${dia.value.toStringAsFixed(0)}',
              sys.unit,
              sys.outOfReference || dia.outOfReference,
            ));
          }
          for (final m in latest.measurements.where((m) => !_pressure.contains(m.type))) {
            final v = m.value == m.value.roundToDouble() ? m.value.toStringAsFixed(0) : '${m.value}';
            cells.add((_shortVitalLabels[m.type] ?? m.label, v, m.unit, m.outOfReference));
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Última toma', style: ui.text.item),
              Text(
                [
                  formatDateTime(latest.measuredAt),
                  vitalOriginLabels[latest.origin] ?? latest.origin,
                  if (latest.authorName.isNotEmpty) latest.authorName,
                ].join(' · '),
                style: ui.text.meta,
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, box) {
                  const gap = 8.0;
                  final cols = box.maxWidth >= 520 ? 4 : 3;
                  final w = (box.maxWidth - gap * (cols - 1)) / cols;
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      for (final (label, value, unit, out) in cells)
                        SizedBox(
                          width: label == 'Presión arterial' ? w * 2 + gap : w,
                          child: _VitalCell(label: label, value: value, unit: unit, out: out),
                        ),
                    ],
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Etiquetas cortas para la rejilla, donde «Frecuencia cardiaca» no cabe.
const _shortVitalLabels = {
  'FRECUENCIA_CARDIACA': 'Pulso',
  'FRECUENCIA_RESPIRATORIA': 'Respiración',
  'SATURACION_O2': 'SpO₂',
};

class _VitalCell extends StatelessWidget {
  const _VitalCell({required this.label, required this.value, required this.unit, required this.out});

  final String label;
  final String value;
  final String unit;
  final bool out;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final fg = out ? UiTone.error.foreground(c) : c.text;
    return Semantics(
      label: '$label: $value $unit${out ? ', fuera de referencia' : ''}',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
        decoration: BoxDecoration(
          color: out ? UiTone.error.container(c) : c.background,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ui.text.meta.copyWith(fontSize: 11.5, color: out ? fg : null),
                  ),
                ),
                if (out) Icon(Icons.priority_high_rounded, size: 13, color: fg),
              ],
            ),
            const SizedBox(height: 4),
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: value,
                    style: ui.typography.strong(19, weight: FontWeight.w800, color: fg, height: 1),
                  ),
                  TextSpan(text: ' $unit', style: ui.text.meta.copyWith(fontSize: 11)),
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

/// Registra una toma desde la ficha (HU-021). Devuelve true si se guardó.
Future<bool> recordVitalsFor(
  BuildContext context, {
  required String organizationId,
  required String patientId,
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
        toast(context, f.message, error: true);
        return false;
    }
  }
  final input = await RecordVitalsDialog.show(context, catalog);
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
  _notify(context, result);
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
    final result = await _repo.subjectVitals(patientId: widget.patientId, from: _since(_days));
    if (mounted) setState(() => _result = result);
  }

  Future<void> _record(List<VitalTypeInfo> types, String org) async {
    final input = await RecordVitalsDialog.show(context, types, selfReport: true);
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
    _notify(context, result);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    final title = widget.patientId == null ? 'Mis signos vitales' : 'Signos vitales';
    final result = _result;
    return _VitalsCard(
      child: switch (result) {
        null => const Center(child: CircularProgressIndicator()),
        FailureResult(failure: final f) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [_title(context, title), AppDimensions.gap8, Text(f.message, style: muted)],
          ),
        Success(value: (_, final orgs)) when orgs.isEmpty => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title(context, title),
              AppDimensions.gap8,
              Text('Aún no estás asociado a ninguna organización.', style: muted),
            ],
          ),
        Success(value: (final types, final orgs)) => () {
            final current = orgs.firstWhere((o) => o.organizationId == _org,
                orElse: () => orgs.first);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (orgs.length > 1) ...[
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final o in orgs)
                      UiPill(
                        label: o.organizationName.isNotEmpty ? o.organizationName : o.organizationId,
                        selected: o.organizationId == current.organizationId,
                        onPressed: () => setState(() => _org = o.organizationId),
                      ),
                  ]),
                  AppDimensions.gap12,
                ],
                VitalsPanel(
                  key: ValueKey(current.organizationId),
                  header: _title(
                    context,
                    orgs.length > 1 ? title : '$title · ${current.organizationName}',
                  ),
                  types: types,
                  vitals: current.vitals,
                  periodDays: _days,
                  onPeriodChanged: (d) {
                    setState(() => _days = d);
                    _load();
                  },
                  onRecord:
                      widget.canRecord ? () => _record(types, current.organizationId) : null,
                ),
              ],
            );
          }(),
      },
    );
  }
}
