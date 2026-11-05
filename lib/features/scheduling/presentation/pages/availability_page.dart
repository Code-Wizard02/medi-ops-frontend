import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../patients/presentation/components/patient_dialogs.dart' show activeOrganizationId;
import '../../domain/scheduling_models.dart';
import '../../infrastructure/scheduling_repository.dart';
import '../components/scheduling_widgets.dart';

final _hhmm = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$|^24:00$');

/// Disponibilidad de un médico (HU-024): horario semanal, descansos y bloqueos.
///
/// Los bloqueos prevalecen sobre el horario y ningún cambio cancela citas: una cita que
/// ya existe sigue en la agenda aunque quede dentro de un bloqueo.
class AvailabilityPage extends StatefulWidget {
  const AvailabilityPage({super.key, required this.doctorUserId});

  final String doctorUserId;

  @override
  State<AvailabilityPage> createState() => _AvailabilityPageState();
}

class _AvailabilityPageState extends State<AvailabilityPage> {
  final _repo = serviceLocator<SchedulingRepository>();
  Future<AppResult<Availability>>? _future;
  String? _org;
  String _doctorName = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final org = activeOrganizationId(context);
      if (org == null) return;
      setState(() {
        _org = org;
        _future = _repo.availability(org, widget.doctorUserId);
      });
      _repo.catalog(org).then((r) {
        if (r case Success(value: final c) when mounted) {
          final d = c.doctors.where((d) => d.userId == widget.doctorUserId).firstOrNull;
          setState(() => _doctorName = d?.label ?? '');
        }
      });
    });
  }

  void _reload() => setState(() => _future = _repo.availability(_org!, widget.doctorUserId));

  Future<void> _done(AppResult<void> result, String ok) async {
    if (!mounted) return;
    if (notifyAppointment(context, result, ok)) _reload();
  }

  Future<void> _addRule() async {
    final rule = await showShadDialog<_RuleInput>(
      context: context,
      builder: (_) => const _RuleDialog(),
    );
    if (rule == null || _org == null) return;
    await _done(
      await _repo.addRule(
        _org!,
        widget.doctorUserId,
        kind: rule.kind,
        weekdays: rule.days,
        start: rule.start,
        end: rule.end,
      ),
      rule.kind == 'DESCANSO' ? 'Descanso agregado.' : 'Horario agregado.',
    );
  }

  Future<void> _addException() async {
    final input = await showShadDialog<_ExceptionInput>(
      context: context,
      builder: (_) => const _ExceptionDialog(),
    );
    if (input == null || _org == null) return;
    await _done(
      await _repo.addException(
        _org!,
        widget.doctorUserId,
        date: input.date,
        kind: input.kind,
        start: input.start,
        end: input.end,
        reason: input.reason,
      ),
      input.kind == 'BLOQUEO'
          ? 'Bloqueo agregado. Las citas existentes se conservan.'
          : 'Apertura agregada.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    return SingleChildScrollView(
      padding: AppDimensions.paddingPage,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ShadButton.ghost(
                size: ShadButtonSize.sm,
                onPressed: () => context.canPop() ? context.pop() : context.go('/agenda'),
                child: const Icon(LucideIcons.arrowLeft, size: 16),
              ),
              Expanded(
                child: Text(
                  _doctorName.isEmpty ? 'Disponibilidad' : 'Disponibilidad · $_doctorName',
                  style: AppTypography.heading2(context),
                ),
              ),
            ],
          ),
          AppDimensions.gap4,
          Text(
            'Lo que se ofrece para agendar. Los bloqueos ganan sobre el horario y ningún cambio '
            'cancela las citas que ya existen.',
            style: muted,
          ),
          AppDimensions.gap16,
          FutureBuilder<AppResult<Availability>>(
            future: _future,
            builder: (context, snapshot) => switch (snapshot.connectionState == ConnectionState.done
                ? snapshot.data
                : null) {
              null => const Center(child: CircularProgressIndicator()),
              FailureResult(failure: final f) => Text(f.message, style: muted),
              Success(value: final av) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SchedulingCard(
                    title: 'Horario semanal',
                    subtitle: 'Zona horaria ${av.timezone}',
                    icon: LucideIcons.clock,
                    action: ShadButton.outline(
                      size: ShadButtonSize.sm,
                      leading: const Icon(LucideIcons.plus, size: 14),
                      onPressed: _addRule,
                      child: const Text('Agregar'),
                    ),
                    child: av.rules.isEmpty
                        ? Text('Sin horario: no se ofrecen citas.', style: muted)
                        : Column(
                            children: [
                              for (final r in av.rules)
                                _Row(
                                  title:
                                      '${r.isBreak ? 'Descanso' : 'Atiende'} · ${r.start} a ${r.end}',
                                  subtitle: r.daysLabel,
                                  highlight: r.isBreak,
                                  onDelete: () async => _done(
                                    await _repo.deleteRule(_org!, widget.doctorUserId, r.ruleId),
                                    'Quitado del horario.',
                                  ),
                                ),
                            ],
                          ),
                  ),
                  AppDimensions.gap16,
                  SchedulingCard(
                    title: 'Bloqueos y aperturas',
                    subtitle: 'Próximos 90 días',
                    icon: LucideIcons.calendarX,
                    action: ShadButton.outline(
                      size: ShadButtonSize.sm,
                      leading: const Icon(LucideIcons.plus, size: 14),
                      onPressed: _addException,
                      child: const Text('Agregar'),
                    ),
                    child: av.exceptions.isEmpty
                        ? Text('Sin bloqueos.', style: muted)
                        : Column(
                            children: [
                              for (final e in av.exceptions)
                                _Row(
                                  title:
                                      '${e.isBlock ? 'Bloqueo' : 'Apertura extra'} · ${formatDay(e.date)}',
                                  subtitle: [
                                    e.hours,
                                    if ((e.reason ?? '').isNotEmpty) e.reason!,
                                  ].join(' · '),
                                  highlight: e.isBlock,
                                  onDelete: () async => _done(
                                    await _repo.deleteException(
                                      _org!,
                                      widget.doctorUserId,
                                      e.date,
                                      e.blockId,
                                    ),
                                    'Quitado.',
                                  ),
                                ),
                            ],
                          ),
                  ),
                ],
              ),
            },
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({
    required this.title,
    required this.subtitle,
    required this.onDelete,
    this.highlight = false,
  });

  final String title;
  final String subtitle;
  final bool highlight;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: AppDimensions.space8),
      padding: const EdgeInsets.symmetric(
        horizontal: AppDimensions.space12,
        vertical: AppDimensions.space8,
      ),
      decoration: BoxDecoration(
        color: highlight ? colors.warning.withValues(alpha: 0.10) : null,
        border: Border.all(color: colors.border),
        borderRadius: AppDimensions.borderRadiusMd,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTypography.labelMedium(context)),
                Text(
                  subtitle,
                  style: AppTypography.bodySmall(context).copyWith(color: colors.textMuted),
                ),
              ],
            ),
          ),
          ShadButton.ghost(
            size: ShadButtonSize.sm,
            onPressed: onDelete,
            child: const Icon(LucideIcons.trash2, size: 14),
          ),
        ],
      ),
    );
  }
}

Widget _timeField(TextEditingController c, String label) => SizedBox(
  width: 120,
  child: ShadInput(
    controller: c,
    placeholder: Text(label),
    keyboardType: TextInputType.datetime,
    inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9:]'))],
  ),
);

class _RuleInput {
  const _RuleInput(this.kind, this.days, this.start, this.end);

  final String kind;
  final List<int> days;
  final String start;
  final String end;
}

class _RuleDialog extends StatefulWidget {
  const _RuleDialog();

  @override
  State<_RuleDialog> createState() => _RuleDialogState();
}

class _RuleDialogState extends State<_RuleDialog> {
  String _kind = 'DISPONIBLE';
  final _days = <int>{1, 2, 3, 4, 5};
  final _start = TextEditingController(text: '09:00');
  final _end = TextEditingController(text: '14:00');
  String? _error;

  void _save() {
    final s = _start.text.trim(), e = _end.text.trim();
    if (!_hhmm.hasMatch(s) || !_hhmm.hasMatch(e)) {
      setState(() => _error = 'Usa horas como 09:00.');
      return;
    }
    if (s.compareTo(e) >= 0) {
      setState(() => _error = 'El inicio va antes del fin.');
      return;
    }
    if (_days.isEmpty) {
      setState(() => _error = 'Elige al menos un día.');
      return;
    }
    Navigator.of(context).pop(_RuleInput(_kind, _days.toList()..sort(), s, e));
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return ShadDialog(
      title: const Text('Agregar al horario'),
      description: const Text('Un descanso se resta del horario de atención de esos días.'),
      constraints: const BoxConstraints(maxWidth: 480),
      actions: [
        ShadButton.outline(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        ShadButton(onPressed: _save, child: const Text('Agregar')),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final (k, label) in const [
                ('DISPONIBLE', 'Horario de atención'),
                ('DESCANSO', 'Descanso'),
              ])
                UiPill(
                  label: label,
                  selected: _kind == k,
                  onPressed: () => setState(() => _kind = k),
                ),
            ],
          ),
          AppDimensions.gap12,
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (var d = 1; d <= 7; d++)
                UiPill(
                  label: weekdayLabels[d - 1],
                  selected: _days.contains(d),
                  hPad: 10,
                  vPad: 6,
                  onPressed: () =>
                      setState(() => _days.contains(d) ? _days.remove(d) : _days.add(d)),
                ),
            ],
          ),
          AppDimensions.gap12,
          Row(
            children: [
              _timeField(_start, 'Inicio'),
              AppDimensions.hGap8,
              const Text('a'),
              AppDimensions.hGap8,
              _timeField(_end, 'Fin'),
            ],
          ),
          if (_error != null) ...[
            AppDimensions.gap8,
            Text(_error!, style: AppTypography.bodySmall(context).copyWith(color: colors.error)),
          ],
        ],
      ),
    );
  }
}

class _ExceptionInput {
  const _ExceptionInput(this.date, this.kind, this.start, this.end, this.reason);

  final String date;
  final String kind;
  final String? start;
  final String? end;
  final String reason;
}

class _ExceptionDialog extends StatefulWidget {
  const _ExceptionDialog();

  @override
  State<_ExceptionDialog> createState() => _ExceptionDialogState();
}

class _ExceptionDialogState extends State<_ExceptionDialog> {
  String _kind = 'BLOQUEO';
  bool _allDay = true;
  DateTime _day = DateTime.now();
  final _start = TextEditingController(text: '09:00');
  final _end = TextEditingController(text: '11:00');
  final _reason = TextEditingController();
  String? _error;

  Future<void> _pick() async {
    final now = DateTime.now();
    final d = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (d != null) setState(() => _day = d);
  }

  void _save() {
    final timed = !_allDay || _kind == 'DISPONIBLE';
    final s = _start.text.trim(), e = _end.text.trim();
    if (timed && (!_hhmm.hasMatch(s) || !_hhmm.hasMatch(e) || s.compareTo(e) >= 0)) {
      setState(() => _error = 'Indica un horario válido, con el inicio antes del fin.');
      return;
    }
    Navigator.of(context).pop(
      _ExceptionInput(isoDay(_day), _kind, timed ? s : null, timed ? e : null, _reason.text.trim()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final timed = !_allDay || _kind == 'DISPONIBLE';
    return ShadDialog(
      title: const Text('Bloquear o abrir un día'),
      description: const Text(
        'Prevalece sobre el horario semanal. Las citas que ya existen se conservan.',
      ),
      constraints: const BoxConstraints(maxWidth: 480),
      actions: [
        ShadButton.outline(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        ShadButton(onPressed: _save, child: const Text('Agregar')),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final (k, label) in const [
                ('BLOQUEO', 'Bloqueo'),
                ('DISPONIBLE', 'Apertura extra'),
              ])
                UiPill(
                  label: label,
                  selected: _kind == k,
                  onPressed: () => setState(() => _kind = k),
                ),
            ],
          ),
          AppDimensions.gap12,
          ShadButton.outline(
            size: ShadButtonSize.sm,
            leading: const Icon(LucideIcons.calendar, size: 14),
            onPressed: _pick,
            child: Text(formatDay(isoDay(_day))),
          ),
          if (_kind == 'BLOQUEO') ...[
            AppDimensions.gap8,
            ShadCheckbox(
              value: _allDay,
              onChanged: (v) => setState(() => _allDay = v),
              label: const Text('Todo el día'),
            ),
          ],
          if (timed) ...[
            AppDimensions.gap12,
            Row(
              children: [
                _timeField(_start, 'Inicio'),
                AppDimensions.hGap8,
                const Text('a'),
                AppDimensions.hGap8,
                _timeField(_end, 'Fin'),
              ],
            ),
          ],
          AppDimensions.gap12,
          ShadInput(
            controller: _reason,
            placeholder: const Text('Motivo (opcional), p. ej. vacaciones'),
          ),
          if (_error != null) ...[
            AppDimensions.gap8,
            Text(_error!, style: AppTypography.bodySmall(context).copyWith(color: colors.error)),
          ],
        ],
      ),
    );
  }
}
