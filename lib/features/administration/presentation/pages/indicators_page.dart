import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../organizations/presentation/cubits/organizations_cubit.dart';
import '../../../organizations/presentation/cubits/organizations_state.dart';
import '../../../patients/presentation/components/patient_dialogs.dart'
    show activeOrganizationId;
import '../../../payments/domain/payments_models.dart' show formatMoneyMinor;
import '../../../scheduling/domain/scheduling_models.dart'
    show appointmentStatusLabels;
import '../../domain/administration_models.dart';
import '../../infrastructure/administration_repository.dart';

/// Periodos que ofrece el dashboard. Las citas se cuentan por su fecha, así que también
/// tiene sentido mirar hacia adelante (la agenda que viene).
enum _Range {
  last30('Últimos 30 días'),
  next14('Próximos 14 días'),
  last12m('Últimos 12 meses');

  const _Range(this.label);

  final String label;
}

/// Indicadores del tenant por periodo (HU-049): citas por estado, pacientes nuevos y
/// ocupación por médico. Son contadores incrementales; no muestran notas ni diagnósticos.
class IndicatorsPage extends StatefulWidget {
  const IndicatorsPage({super.key});

  @override
  State<IndicatorsPage> createState() => _IndicatorsPageState();
}

class _IndicatorsPageState extends State<IndicatorsPage> {
  _Range _range = _Range.last30;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return BlocBuilder<OrganizationsCubit, OrganizationsState>(
      builder: (context, _) {
        final org = activeOrganizationId(context);
        if (org == null) {
          return const Center(child: CircularProgressIndicator());
        }
        return SingleChildScrollView(
          padding: AppDimensions.paddingPage,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Indicadores', style: AppTypography.heading2(context)),
              AppDimensions.gap4,
              Text(
                'Citas por estado, pacientes nuevos y ocupación de cada médico. Se calculan '
                'con contadores que se actualizan solos y no incluyen notas ni diagnósticos.',
                style: AppTypography.bodySmall(
                  context,
                ).copyWith(color: colors.textMuted),
              ),
              AppDimensions.gap16,
              Wrap(
                spacing: AppDimensions.space8,
                runSpacing: AppDimensions.space8,
                children: [
                  for (final r in _Range.values)
                    r == _range
                        ? ShadButton.secondary(
                            size: ShadButtonSize.sm,
                            onPressed: () {},
                            child: Text(r.label),
                          )
                        : ShadButton.ghost(
                            size: ShadButtonSize.sm,
                            onPressed: () => setState(() => _range = r),
                            child: Text(r.label),
                          ),
                ],
              ),
              AppDimensions.gap16,
              _DashboardView(
                key: ValueKey('$org/${_range.name}'),
                org: org,
                range: _range,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _DashboardView extends StatefulWidget {
  const _DashboardView({super.key, required this.org, required this.range});

  final String org;
  final _Range range;

  @override
  State<_DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends State<_DashboardView> {
  final _repo = serviceLocator<AdministrationRepository>();
  Dashboard? _data;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final result = switch (widget.range) {
      _Range.last30 => _repo.dashboard(
        widget.org,
        granularity: 'DAY',
        from: isoDay(today.subtract(const Duration(days: 29))),
        to: isoDay(today),
      ),
      _Range.next14 => _repo.dashboard(
        widget.org,
        granularity: 'DAY',
        from: isoDay(today),
        to: isoDay(today.add(const Duration(days: 13))),
      ),
      _Range.last12m => _repo.dashboard(
        widget.org,
        granularity: 'MONTH',
        from: isoMonth(DateTime(today.year, today.month - 11)),
        to: isoMonth(today),
      ),
    };
    final value = await result;
    if (!mounted) return;
    setState(() {
      switch (value) {
        case Success(value: final d):
          _data = d;
        case FailureResult(failure: final f):
          _error = f.message;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    if (_error != null) {
      return Text(_error!, style: TextStyle(color: colors.error));
    }
    final data = _data;
    if (data == null) return const Center(child: CircularProgressIndicator());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: AppDimensions.space12,
          runSpacing: AppDimensions.space12,
          children: [
            _Kpi('Citas', '${data.appointments}', LucideIcons.calendarDays),
            _Kpi(
              'Atendidas',
              '${data.count('ATTENDED')}',
              LucideIcons.circleCheck,
            ),
            _Kpi(
              'Canceladas',
              '${data.count('CANCELLED')}',
              LucideIcons.circleX,
            ),
            _Kpi('No asistió', '${data.count('NO_SHOW')}', LucideIcons.userX),
            _Kpi(
              'Pacientes nuevos',
              '${data.newPatients}',
              LucideIcons.userPlus,
            ),
            if (data.confirmedPayments != null)
              _Kpi(
                'Pagos confirmados',
                '${data.confirmedPayments}',
                LucideIcons.creditCard,
                detail: data.confirmedPaymentsAmountMinor != null
                    ? formatMoneyMinor(data.confirmedPaymentsAmountMinor!)
                    : null,
              ),
          ],
        ),
        AppDimensions.gap24,
        _Section(
          title: 'Citas por estado',
          subtitle: 'Por la fecha de la cita y su estado actual.',
          child: _StatusBars(data),
        ),
        AppDimensions.gap16,
        _Section(
          title: data.granularity == 'MONTH'
              ? 'Citas por mes'
              : 'Citas por día',
          subtitle: 'Total de citas y pacientes nuevos de cada periodo.',
          child: SizedBox(height: 200, child: _SeriesChart(data)),
        ),
        AppDimensions.gap16,
        _Section(
          title: 'Ocupación por médico',
          subtitle:
              'Tiempo reservado (toda cita salvo las canceladas) sobre el tiempo disponible '
              'según su horario.',
          child: _Occupancy(data.doctors),
        ),
        AppDimensions.gap8,
        Text(
          'Zona horaria: ${data.timezone}. Las citas anteriores a la activación de los '
          'indicadores no se cuentan.',
          style: AppTypography.caption(
            context,
          ).copyWith(color: colors.textMuted),
        ),
      ],
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi(this.label, this.value, this.icon, {this.detail});

  final String label;
  final String value;
  final IconData icon;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      width: 168,
      padding: const EdgeInsets.all(AppDimensions.space16),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(color: colors.border),
        borderRadius: AppDimensions.borderRadiusLg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: colors.primary),
          AppDimensions.gap8,
          Text(value, style: AppTypography.heading2(context)),
          Text(
            label,
            style: AppTypography.bodySmall(
              context,
            ).copyWith(color: colors.textMuted),
          ),
          if (detail != null) ...[
            AppDimensions.gap4,
            Text(
              detail!,
              style: AppTypography.caption(
                context,
              ).copyWith(color: colors.primary),
            ),
          ],
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.title,
    required this.subtitle,
    required this.child,
  });

  final String title;
  final String subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.all(AppDimensions.space16),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(color: colors.border),
        borderRadius: AppDimensions.borderRadiusLg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: AppTypography.heading3(context)),
          Text(
            subtitle,
            style: AppTypography.bodySmall(
              context,
            ).copyWith(color: colors.textMuted),
          ),
          AppDimensions.gap16,
          child,
        ],
      ),
    );
  }
}

class _StatusBars extends StatelessWidget {
  const _StatusBars(this.data);

  final Dashboard data;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final top = math.max(1, data.appointmentsByStatus.values.fold(0, math.max));
    return Column(
      children: [
        for (final status in appointmentStatusOrder)
          Padding(
            padding: const EdgeInsets.only(bottom: AppDimensions.space8),
            child: Row(
              children: [
                SizedBox(
                  width: 120,
                  child: Text(
                    appointmentStatusLabels[status]?.$1 ?? status,
                    style: AppTypography.bodySmall(context),
                  ),
                ),
                Expanded(
                  child: ClipRRect(
                    borderRadius: AppDimensions.borderRadiusSm,
                    child: LinearProgressIndicator(
                      value: data.count(status) / top,
                      minHeight: 10,
                      backgroundColor: colors.surfaceSubtle,
                      color: status == 'CANCELLED' || status == 'NO_SHOW'
                          ? colors.warning
                          : colors.primary,
                    ),
                  ),
                ),
                SizedBox(
                  width: 48,
                  child: Text(
                    '${data.count(status)}',
                    textAlign: TextAlign.end,
                    style: AppTypography.labelMedium(context),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _SeriesChart extends StatelessWidget {
  const _SeriesChart(this.data);

  final Dashboard data;

  String _label(String period) {
    if (period.length == 7) {
      const months = [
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
      final m = int.tryParse(period.substring(5)) ?? 1;
      return months[(m - 1).clamp(0, 11)];
    }
    return period.length >= 10
        ? '${period.substring(8)}/${period.substring(5, 7)}'
        : period;
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final rows = data.series;
    if (rows.isEmpty) return const SizedBox.shrink();
    final top = rows.fold<int>(
      1,
      (m, r) => math.max(m, math.max(r.appointments, r.newPatients)),
    );
    final every = math.max(1, (rows.length / 8).ceil());
    return BarChart(
      BarChartData(
        maxY: top * 1.15,
        barGroups: [
          for (final (i, r) in rows.indexed)
            BarChartGroupData(
              x: i,
              barsSpace: 2,
              barRods: [
                BarChartRodData(
                  toY: r.appointments.toDouble(),
                  color: ui.colors.primary,
                  width: rows.length > 20 ? 5 : 9,
                  borderRadius: BorderRadius.circular(2),
                ),
                BarChartRodData(
                  toY: r.newPatients.toDouble(),
                  color: ui.colors.accent,
                  width: rows.length > 20 ? 5 : 9,
                  borderRadius: BorderRadius.circular(2),
                ),
              ],
            ),
        ],
        gridData: FlGridData(
          drawVerticalLine: false,
          getDrawingHorizontalLine: (_) =>
              FlLine(color: ui.colors.border, strokeWidth: 1),
        ),
        borderData: FlBorderData(show: false),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(),
          rightTitles: const AxisTitles(),
          leftTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 32,
              getTitlesWidget: (value, meta) =>
                  value == meta.max || value % 1 != 0
                  ? const SizedBox.shrink()
                  : Text(
                      '${value.toInt()}',
                      style: TextStyle(
                        fontSize: 11,
                        color: ui.colors.textSecondary,
                      ),
                    ),
            ),
          ),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              reservedSize: 24,
              getTitlesWidget: (value, meta) {
                final i = value.toInt();
                if (i < 0 || i >= rows.length || i % every != 0) {
                  return const SizedBox.shrink();
                }
                return Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    _label(rows[i].period),
                    style: TextStyle(
                      fontSize: 11,
                      color: ui.colors.textSecondary,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        barTouchData: BarTouchData(
          touchTooltipData: BarTouchTooltipData(
            getTooltipColor: (_) => ui.colors.text,
            getTooltipItem: (group, _, rod, rodIndex) => BarTooltipItem(
              '${_label(rows[group.x].period)}\n'
              '${rod.toY.toInt()} ${rodIndex == 0 ? 'citas' : 'pacientes nuevos'}',
              TextStyle(color: ui.colors.surface, fontSize: 12),
            ),
          ),
        ),
      ),
    );
  }
}

class _Occupancy extends StatelessWidget {
  const _Occupancy(this.doctors);

  final List<DoctorOccupancy> doctors;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(
      context,
    ).copyWith(color: colors.textMuted);
    if (doctors.isEmpty) {
      return Text('No hay médicos activos en la organización.', style: muted);
    }
    return Column(
      children: [
        for (final d in doctors)
          Padding(
            padding: const EdgeInsets.only(bottom: AppDimensions.space12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        d.label,
                        style: AppTypography.labelMedium(context),
                      ),
                    ),
                    Text(
                      d.occupancy == null
                          ? 'Sin horario'
                          : '${(d.occupancy! * 100).toStringAsFixed(d.occupancy! < 0.1 ? 1 : 0)} %',
                      style: AppTypography.labelMedium(context),
                    ),
                  ],
                ),
                AppDimensions.gap4,
                ClipRRect(
                  borderRadius: AppDimensions.borderRadiusSm,
                  child: LinearProgressIndicator(
                    value: (d.occupancy ?? 0).clamp(0, 1).toDouble(),
                    minHeight: 8,
                    backgroundColor: colors.surfaceSubtle,
                    color: (d.occupancy ?? 0) > 0.9
                        ? colors.warning
                        : colors.success,
                  ),
                ),
                AppDimensions.gap4,
                Text(
                  '${d.appointments} ${d.appointments == 1 ? 'cita' : 'citas'} · '
                  '${formatMinutes(d.bookedMinutes)} reservadas de '
                  '${formatMinutes(d.availableMinutes)} disponibles',
                  style: muted,
                ),
              ],
            ),
          ),
      ],
    );
  }
}
