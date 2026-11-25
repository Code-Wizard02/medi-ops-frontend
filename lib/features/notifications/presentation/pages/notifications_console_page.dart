import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../organizations/presentation/cubits/organizations_cubit.dart';
import '../../../organizations/presentation/cubits/organizations_state.dart';
import '../../../patients/presentation/components/patient_dialogs.dart' show activeOrganizationId;
import '../../../scheduling/presentation/components/scheduling_widgets.dart'
    show AppointmentStatusBadge;
import '../../domain/notifications_models.dart';
import '../../infrastructure/notifications_repository.dart';
import '../components/notification_status_badge.dart';

/// Consola organizacional de notificaciones y recordatorios (`/notificaciones`).
///
/// Restringida por la capacidad `notifications.read` (D-03, D-07). Expone:
/// - Pestaña 1: Bitácora minimizada de envíos (`GET /organizations/{o}/notifications`, AP-102).
/// - Pestaña 2: Recordatorios programados por fecha (`GET /organizations/{o}/reminders`, AP-98).
class NotificationsConsolePage extends StatefulWidget {
  const NotificationsConsolePage({super.key});

  @override
  State<NotificationsConsolePage> createState() => _NotificationsConsolePageState();
}

enum _ConsoleTab { log, reminders }

class _NotificationsConsolePageState extends State<NotificationsConsolePage> {
  _ConsoleTab _tab = _ConsoleTab.log;

  // Filtros de la bitácora (AP-102).
  late DateTime _from = _today().subtract(const Duration(days: 6));
  late DateTime _to = _today();
  String? _channel;
  String? _status;

  // Fecha de recordatorios (AP-98).
  late DateTime _reminderDate = _today();

  static DateTime _today() {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day);
  }

  bool _hasReadCapability(BuildContext context, String org) {
    final auth = context.watch<AuthCubit>().state;
    if (auth is! Authenticated) return false;
    final membership = auth.profile.memberships
        .where((m) => m.organizationId == org && m.status == 'ACTIVE')
        .firstOrNull;
    return membership?.effectiveCapabilities.contains(NotificationCaps.read) ?? false;
  }

  void _applyPresetDays(int days) {
    final end = _today();
    setState(() {
      _to = end;
      _from = end.subtract(Duration(days: days - 1));
    });
  }

  Future<void> _pickDate({
    required DateTime current,
    required DateTime firstDate,
    required DateTime lastDate,
    required ValueChanged<DateTime> onPicked,
  }) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: current.isBefore(firstDate)
          ? firstDate
          : (current.isAfter(lastDate) ? lastDate : current),
      firstDate: firstDate,
      lastDate: lastDate,
    );
    if (picked != null && mounted) onPicked(picked);
  }

  bool get _rangeExceedsSixMonths => _to.difference(_from).inDays > 183;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);

    return BlocBuilder<OrganizationsCubit, OrganizationsState>(
      builder: (context, _) {
        final org = activeOrganizationId(context);
        if (org == null) return const Center(child: CircularProgressIndicator());

        if (!_hasReadCapability(context, org)) {
          return Center(
            child: Padding(
              padding: AppDimensions.paddingPage,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(LucideIcons.shieldAlert, size: 32, color: colors.textMuted),
                  AppDimensions.gap12,
                  Text(
                    'No tienes permiso para consultar la consola de notificaciones de esta '
                    'organización (se requiere `notifications.read`).',
                    textAlign: TextAlign.center,
                    style: muted,
                  ),
                ],
              ),
            ),
          );
        }

        final filters = NotificationLogFilters(
          from: _from,
          to: _to,
          channel: _channel,
          status: _status,
        );

        return SingleChildScrollView(
          padding: AppDimensions.paddingPage,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Notificaciones y recordatorios', style: AppTypography.heading2(context)),
              AppDimensions.gap4,
              Text(
                'Seguimiento operativo de correos, WhatsApp y recordatorios de citas en esta '
                'organización. Por privacidad, sólo se muestran metadatos minimizados (sin '
                'teléfonos, correos ni contenido clínico).',
                style: muted,
              ),
              AppDimensions.gap16,
              Wrap(
                spacing: AppDimensions.space8,
                runSpacing: AppDimensions.space8,
                children: [
                  UiPill(
                    label: 'Bitácora de envíos',
                    selected: _tab == _ConsoleTab.log,
                    onPressed: () => setState(() => _tab = _ConsoleTab.log),
                  ),
                  UiPill(
                    label: 'Recordatorios programados',
                    selected: _tab == _ConsoleTab.reminders,
                    onPressed: () => setState(() => _tab = _ConsoleTab.reminders),
                  ),
                ],
              ),
              AppDimensions.gap16,
              if (_tab == _ConsoleTab.log) ...[
                _buildLogFilters(context),
                AppDimensions.gap12,
                if (_from.isAfter(_to))
                  Text(
                    'La fecha inicial no puede ser posterior a la fecha final.',
                    style: muted.copyWith(color: colors.error),
                  )
                else if (_rangeExceedsSixMonths)
                  Text(
                    'El rango máximo de consulta es de 6 meses.',
                    style: muted.copyWith(color: colors.error),
                  )
                else
                  _OrgNotificationLogList(
                    key: ValueKey(
                      'log/$org/${isoNotificationDay(_from)}/${isoNotificationDay(_to)}/'
                      '$_channel/$_status',
                    ),
                    organizationId: org,
                    filters: filters,
                  ),
              ] else ...[
                _buildRemindersToolbar(context),
                AppDimensions.gap12,
                _OrgRemindersList(
                  key: ValueKey('rem/$org/${isoNotificationDay(_reminderDate)}'),
                  organizationId: org,
                  date: _reminderDate,
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildLogFilters(BuildContext context) {
    final today = _today();
    final minDate = DateTime(today.year - 2, today.month, today.day);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: AppDimensions.space8,
          runSpacing: AppDimensions.space8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ShadButton.outline(
              size: ShadButtonSize.sm,
              leading: const Icon(LucideIcons.calendar, size: 14),
              onPressed: () => _pickDate(
                current: _from,
                firstDate: minDate,
                lastDate: _to,
                onPicked: (d) => setState(() => _from = d),
              ),
              child: Text('Desde ${isoNotificationDay(_from)}'),
            ),
            ShadButton.outline(
              size: ShadButtonSize.sm,
              leading: const Icon(LucideIcons.calendar, size: 14),
              onPressed: () => _pickDate(
                current: _to,
                firstDate: _from,
                lastDate: today,
                onPicked: (d) => setState(() => _to = d),
              ),
              child: Text('Hasta ${isoNotificationDay(_to)}'),
            ),
            for (final (days, label) in const [
              (7, '7 días'),
              (30, '30 días'),
              (90, '90 días'),
            ])
              UiPill(
                label: label,
                selected: _to == today && _to.difference(_from).inDays == days - 1,
                onPressed: () => _applyPresetDays(days),
              ),
          ],
        ),
        AppDimensions.gap12,
        Wrap(
          spacing: AppDimensions.space8,
          runSpacing: AppDimensions.space8,
          children: [
            for (final (value, label) in const [
              (null, 'Todos los canales'),
              ('EMAIL', 'Correo electrónico'),
              ('WHATSAPP', 'WhatsApp'),
            ])
              UiPill(
                label: label,
                selected: _channel == value,
                onPressed: () => setState(() => _channel = value),
              ),
          ],
        ),
        AppDimensions.gap8,
        Wrap(
          spacing: AppDimensions.space8,
          runSpacing: AppDimensions.space8,
          children: [
            UiPill(
              label: 'Todos los estados',
              selected: _status == null,
              onPressed: () => setState(() => _status = null),
            ),
            for (final entry in notificationStatusLabels.entries)
              UiPill(
                label: entry.value.$1,
                selected: _status == entry.key,
                onPressed: () => setState(() => _status = entry.key),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildRemindersToolbar(BuildContext context) {
    final today = _today();
    return Wrap(
      spacing: AppDimensions.space8,
      runSpacing: AppDimensions.space8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        ShadButton.ghost(
          size: ShadButtonSize.sm,
          onPressed: () => setState(
            () => _reminderDate = _reminderDate.subtract(const Duration(days: 1)),
          ),
          child: const Icon(LucideIcons.chevronLeft, size: 16),
        ),
        ShadButton.outline(
          size: ShadButtonSize.sm,
          leading: const Icon(LucideIcons.calendar, size: 14),
          onPressed: () => _pickDate(
            current: _reminderDate,
            firstDate: today.subtract(const Duration(days: 365)),
            lastDate: today.add(const Duration(days: 365)),
            onPicked: (d) => setState(() => _reminderDate = d),
          ),
          child: Text(isoNotificationDay(_reminderDate)),
        ),
        ShadButton.ghost(
          size: ShadButtonSize.sm,
          onPressed: () => setState(
            () => _reminderDate = _reminderDate.add(const Duration(days: 1)),
          ),
          child: const Icon(LucideIcons.chevronRight, size: 16),
        ),
        ShadButton.outline(
          size: ShadButtonSize.sm,
          onPressed: () => setState(() => _reminderDate = today),
          child: const Text('Hoy'),
        ),
      ],
    );
  }
}

class _OrgNotificationLogList extends StatefulWidget {
  const _OrgNotificationLogList({
    super.key,
    required this.organizationId,
    required this.filters,
  });

  final String organizationId;
  final NotificationLogFilters filters;

  @override
  State<_OrgNotificationLogList> createState() => _OrgNotificationLogListState();
}

class _OrgNotificationLogListState extends State<_OrgNotificationLogList> {
  final _repo = serviceLocator<NotificationsRepository>();
  final List<NotificationLogItem> _items = [];
  String? _nextToken;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final result = await _repo.listOrgNotifications(
      widget.organizationId,
      filters: widget.filters,
      nextToken: _nextToken,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      switch (result) {
        case Success(value: final page):
          _items.addAll(page.notifications);
          _nextToken = page.nextToken;
        case FailureResult(failure: final f):
          _error = f.message;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);

    if (_loading && _items.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(AppDimensions.space24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null && _items.isEmpty) {
      return Text(_error!, style: muted.copyWith(color: colors.error));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_items.isEmpty)
          Text(
            _nextToken == null
                ? 'No hay envíos registrados con estos filtros.'
                : 'Esta página no trajo coincidencias; puede haber más registros.',
            style: muted,
          ),
        for (final item in _items) _NotificationLogTile(item: item),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: AppDimensions.space8),
            child: Text(_error!, style: muted.copyWith(color: colors.error)),
          ),
        if (_nextToken != null)
          Center(
            child: ShadButton.outline(
              size: ShadButtonSize.sm,
              onPressed: _loading
                  ? null
                  : () {
                      setState(() {
                        _loading = true;
                        _error = null;
                      });
                      _load();
                    },
              child: const Text('Ver más'),
            ),
          ),
      ],
    );
  }
}

class _NotificationLogTile extends StatelessWidget {
  const _NotificationLogTile({required this.item});

  final NotificationLogItem item;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    final meta = [
      if (item.createdAt != null) formatNotificationTimestamp(item.createdAt),
      if (item.finalizedAt != null) 'Fin: ${formatNotificationTimestamp(item.finalizedAt)}',
      'Intentos: ${item.attempts}',
    ].join(' · ');
    final refs = [
      if ((item.appointmentId ?? '').isNotEmpty) 'Cita ${item.appointmentId}',
      if ((item.providerMessageId ?? '').isNotEmpty) 'Ref. proveedor ${item.providerMessageId}',
    ].join(' · ');

    return Container(
      margin: const EdgeInsets.only(bottom: AppDimensions.space8),
      padding: const EdgeInsets.all(AppDimensions.space12),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(color: colors.border),
        borderRadius: AppDimensions.borderRadiusMd,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(item.templateLabel, style: AppTypography.labelMedium(context)),
              ),
              NotificationChannelChip(item.channel),
              AppDimensions.hGap8,
              NotificationStatusBadge(item.status),
            ],
          ),
          if (meta.isNotEmpty) ...[
            AppDimensions.gap4,
            Text(meta, style: muted),
          ],
          if (refs.isNotEmpty) ...[
            AppDimensions.gap4,
            SelectableText(refs, style: muted),
          ],
          if (item.error != null && item.error!.isNotEmpty) ...[
            AppDimensions.gap4,
            Text('Error: ${item.error}', style: muted.copyWith(color: colors.error)),
          ],
        ],
      ),
    );
  }
}

class _OrgRemindersList extends StatefulWidget {
  const _OrgRemindersList({
    super.key,
    required this.organizationId,
    required this.date,
  });

  final String organizationId;
  final DateTime date;

  @override
  State<_OrgRemindersList> createState() => _OrgRemindersListState();
}

class _OrgRemindersListState extends State<_OrgRemindersList> {
  final _repo = serviceLocator<NotificationsRepository>();
  final List<ScheduledReminder> _items = [];
  String? _nextToken;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final result = await _repo.listOrgReminders(
      widget.organizationId,
      date: widget.date,
      nextToken: _nextToken,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      switch (result) {
        case Success(value: final page):
          _items.addAll(page.reminders);
          _nextToken = page.nextToken;
        case FailureResult(failure: final f):
          _error = f.message;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);

    if (_loading && _items.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(AppDimensions.space24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null && _items.isEmpty) {
      return Text(_error!, style: muted.copyWith(color: colors.error));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_items.isEmpty)
          Text(
            'No hay recordatorios pendientes programados para ${isoNotificationDay(widget.date)}.',
            style: muted,
          ),
        for (final r in _items) _ScheduledReminderTile(reminder: r),
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: AppDimensions.space8),
            child: Text(_error!, style: muted.copyWith(color: colors.error)),
          ),
        if (_nextToken != null)
          Center(
            child: ShadButton.outline(
              size: ShadButtonSize.sm,
              onPressed: _loading
                  ? null
                  : () {
                      setState(() {
                        _loading = true;
                        _error = null;
                      });
                      _load();
                    },
              child: const Text('Ver más'),
            ),
          ),
      ],
    );
  }
}

class _ScheduledReminderTile extends StatelessWidget {
  const _ScheduledReminderTile({required this.reminder});

  final ScheduledReminder reminder;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    final refs = [
      if (reminder.appointmentId.isNotEmpty) 'Cita ${reminder.appointmentId}',
      if (reminder.patientId.isNotEmpty) 'Paciente ${reminder.patientId}',
      if (reminder.doctorUserId.isNotEmpty) 'Médico ${reminder.doctorUserId}',
    ].join(' · ');

    return Container(
      margin: const EdgeInsets.only(bottom: AppDimensions.space8),
      padding: const EdgeInsets.all(AppDimensions.space12),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(color: colors.border),
        borderRadius: AppDimensions.borderRadiusMd,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 60,
            child: Text(
              reminder.time.isEmpty ? '—' : reminder.time,
              style: AppTypography.labelLarge(context),
            ),
          ),
          AppDimensions.hGap8,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (reminder.status.isNotEmpty) AppointmentStatusBadge(reminder.status),
                    if (reminder.reminderScheduledAt != null) ...[
                      AppDimensions.hGap8,
                      Expanded(
                        child: Text(
                          'Programado: ${formatNotificationTimestamp(reminder.reminderScheduledAt)}',
                          style: muted,
                        ),
                      ),
                    ],
                  ],
                ),
                if (refs.isNotEmpty) ...[
                  AppDimensions.gap4,
                  SelectableText(refs, style: muted),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
