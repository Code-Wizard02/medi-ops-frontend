import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../organizations/presentation/cubits/organizations_cubit.dart';
import '../../../organizations/presentation/cubits/organizations_state.dart';
import '../../../patients/presentation/components/patient_dialogs.dart' show activeOrganizationId;
import '../../../scheduling/domain/scheduling_models.dart';
import '../../../scheduling/infrastructure/scheduling_repository.dart';
import '../../domain/notifications_models.dart';
import '../../infrastructure/notifications_repository.dart';
import '../components/notification_delivery_detail.dart';
import '../components/notification_labels.dart';

/// Consola «Notificaciones» de la clínica (etapa 25, HU-044/045, AP-98, AP-102).
///
/// - Envíos: periodo en segmentos y «Filtros» en una hoja; los envíos por día con qué se
///   avisó, de qué cita y cómo le fue en palabras. El detalle se abre al lado en ventana
///   ancha y en su subpantalla en el teléfono.
/// - Recordatorios: el día con flechas y «Hoy», y las citas con su recordatorio por enviar.
///
/// La bitácora no trae nombres: se toman de la cita de cada envío. Exige `notifications.read`.
class NotificationsConsolePage extends StatefulWidget {
  const NotificationsConsolePage({super.key, this.now});

  /// Para pruebas: la hora «actual».
  final DateTime Function()? now;

  @override
  State<NotificationsConsolePage> createState() => _NotificationsConsolePageState();
}

enum _Tab { deliveries, reminders }

/// Periodo y filtros de los envíos. [days] 0 = fechas elegidas ([from]..[to]).
@immutable
class _Filters {
  const _Filters({this.days = 7, this.from, this.to, this.channel, this.status});

  final int days;
  final DateTime? from;
  final DateTime? to;
  final String? channel;
  final String? status;

  bool get custom => days == 0;

  _Filters copyWith({
    int? days,
    DateTime? from,
    DateTime? to,
    String? Function()? channel,
    String? Function()? status,
  }) => _Filters(
    days: days ?? this.days,
    from: from ?? this.from,
    to: to ?? this.to,
    channel: channel == null ? this.channel : channel(),
    status: status == null ? this.status : status(),
  );
}

const _maxRangeDays = 183;

class _NotificationsConsolePageState extends State<NotificationsConsolePage> {
  final _repo = serviceLocator<NotificationsRepository>();
  final _scheduling = serviceLocator<SchedulingRepository>();

  String? _org;
  _Tab _tab = _Tab.deliveries;
  _Filters _filters = const _Filters();

  // Envíos.
  final _items = <NotificationLogItem>[];
  String? _next;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  int _generation = 0;

  /// Los que no se pudieron enviar en el periodo (para el aviso de arriba).
  List<NotificationLogItem> _failed = const [];
  bool _failedMore = false;

  /// El envío abierto al lado (ventana ancha).
  NotificationLogItem? _selected;
  bool _autoSelected = false;

  // Citas de los envíos y recordatorios: de ahí salen el paciente y la fecha.
  final _appointments = <String, Appointment?>{};
  final _resolving = <String>{};

  // Recordatorios.
  late DateTime _day = dayOf(_now());
  final _reminders = <ScheduledReminder>[];
  String? _remindersNext;
  bool _remindersLoading = true;
  bool _remindersMore = false;
  String? _remindersError;
  int _remindersGeneration = 0;

  DateTime _now() => widget.now?.call() ?? DateTime.now();

  bool _canRead(BuildContext context, String org) {
    final auth = context.watch<AuthCubit>().state;
    if (auth is! Authenticated) return false;
    final membership = auth.profile.memberships
        .where((m) => m.organizationId == org && m.status == 'ACTIVE')
        .firstOrNull;
    return membership?.effectiveCapabilities.contains(NotificationCaps.read) ?? false;
  }

  void _init(String org) {
    _appointments.clear();
    _resolving.clear();
    _selected = null;
    _autoSelected = false;
    _loadDeliveries();
    _loadReminders();
  }

  // ───────────────────────────── envíos ─────────────────────────────

  (DateTime, DateTime) get _range {
    final today = dayOf(_now());
    final f = _filters;
    if (f.custom && f.from != null && f.to != null) return (f.from!, f.to!);
    return (today.subtract(Duration(days: f.days - 1)), today);
  }

  NotificationLogFilters _query({String? status, int limit = 25}) {
    final (from, to) = _range;
    return NotificationLogFilters(
      from: from,
      to: to,
      channel: _filters.channel,
      status: status ?? _filters.status,
      limit: limit,
    );
  }

  Future<void> _loadDeliveries() async {
    final org = _org;
    if (org == null) return;
    final gen = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
      _items.clear();
      _next = null;
      _failed = const [];
      _failedMore = false;
    });
    final checkFailed = _filters.status == null;
    final results = await Future.wait([
      _repo.listOrgNotifications(org, filters: _query()),
      if (checkFailed)
        _repo.listOrgNotifications(org, filters: _query(status: 'FAILED', limit: 100)),
    ]);
    if (!mounted || gen != _generation) return;
    setState(() {
      _loading = false;
      switch (results.first) {
        case Success(value: final page):
          _items.addAll(page.notifications);
          _next = page.nextToken;
        case FailureResult(failure: final f):
          _error = f.message;
      }
      if (results.elementAtOrNull(1) case Success(value: final page)) {
        _failed = page.notifications;
        _failedMore = page.nextToken != null;
      }
      // En ventana ancha se abre de una vez el último que no se pudo enviar.
      if (!_autoSelected && _selected == null && _failed.isNotEmpty && context.uiWide) {
        _selected = _failed.first;
      }
      _autoSelected = true;
    });
    _resolve([..._items, ..._failed].map((n) => n.appointmentId));
  }

  Future<void> _loadMore() async {
    final org = _org, next = _next;
    if (org == null || next == null) return;
    final gen = _generation;
    setState(() => _loadingMore = true);
    final result = await _repo.listOrgNotifications(org, filters: _query(), nextToken: next);
    if (!mounted || gen != _generation) return;
    setState(() {
      _loadingMore = false;
      switch (result) {
        case Success(value: final page):
          _items.addAll(page.notifications);
          _next = page.nextToken;
          _resolve(page.notifications.map((n) => n.appointmentId));
        case FailureResult():
          _next = next;
      }
    });
  }

  /// Pide cada cita una sola vez; si no se puede (permiso, ya no existe), queda sin nombre.
  void _resolve(Iterable<String?> ids) {
    final org = _org;
    if (org == null) return;
    for (final id in ids.whereType<String>().where((i) => i.isNotEmpty).toSet()) {
      if (_appointments.containsKey(id) || _resolving.contains(id)) continue;
      _resolving.add(id);
      _scheduling.appointment(org, id).then((result) {
        if (!mounted || org != _org) return;
        setState(() {
          _resolving.remove(id);
          _appointments[id] = switch (result) {
            Success(value: final a) => a,
            FailureResult() => null,
          };
        });
      });
    }
  }

  Appointment? _appointmentOf(NotificationLogItem n) {
    final id = n.appointmentId;
    return id == null ? null : _appointments[id];
  }

  /// El mismo aviso salió por correo (para decir «Por correo sí le llegó»).
  bool _emailArrived(NotificationLogItem n) {
    if (!n.isWhatsapp || n.appointmentId == null || n.createdAt == null) return false;
    return [..._items, ..._failed].any(
      (o) =>
          !o.isWhatsapp &&
          o.template == n.template &&
          o.appointmentId == n.appointmentId &&
          deliveryWentOut(o.status) &&
          o.createdAt != null &&
          o.createdAt!.difference(n.createdAt!).inMinutes.abs() <= 10,
    );
  }

  DeliveryDetailArgs _args(NotificationLogItem n) =>
      DeliveryDetailArgs(item: n, appointment: _appointmentOf(n), emailArrived: _emailArrived(n));

  void _open(NotificationLogItem n) {
    if (context.uiWide) {
      setState(() => _selected = n);
      return;
    }
    context.push('/notificaciones/envio', extra: _args(n));
  }

  void _setFilters(_Filters f) {
    setState(() {
      _filters = f;
      _selected = null;
    });
    _loadDeliveries();
  }

  Future<void> _openFilters() async {
    final picked = await showUiSheet<_Filters>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      desktopPlacement: UiSheetPlacement.side,
      builder: (_) => _FiltersSheet(filters: _filters, today: dayOf(_now())),
    );
    if (picked != null && mounted) _setFilters(picked);
  }

  String get _periodPhrase {
    final f = _filters;
    if (f.custom && f.from != null && f.to != null) {
      final now = _now();
      return 'del ${shortDay(f.from!, now)} al ${shortDay(f.to!, now)}';
    }
    return 'en los últimos ${f.days} días';
  }

  List<String> get _activeFilters => [
    if (_filters.custom && _filters.from != null && _filters.to != null)
      '${shortDay(_filters.from!, _now())} – ${shortDay(_filters.to!, _now())}',
    if (_filters.channel != null) channelName(_filters.channel!),
    if (_filters.status != null) deliveryStatus(_filters.status!).$1,
  ];

  void _removeFilter(String label) {
    final f = _filters;
    if (f.channel != null && label == channelName(f.channel!)) {
      _setFilters(f.copyWith(channel: () => null));
    } else if (f.status != null && label == deliveryStatus(f.status!).$1) {
      _setFilters(f.copyWith(status: () => null));
    } else {
      _setFilters(_Filters(channel: f.channel, status: f.status));
    }
  }

  // ───────────────────────────── recordatorios ─────────────────────────────

  Future<void> _loadReminders() async {
    final org = _org;
    if (org == null) return;
    final gen = ++_remindersGeneration;
    setState(() {
      _remindersLoading = true;
      _remindersError = null;
      _reminders.clear();
      _remindersNext = null;
    });
    final result = await _repo.listOrgReminders(org, date: _day);
    if (!mounted || gen != _remindersGeneration) return;
    setState(() {
      _remindersLoading = false;
      switch (result) {
        case Success(value: final page):
          _reminders.addAll(page.reminders);
          _remindersNext = page.nextToken;
        case FailureResult(failure: final f):
          _remindersError = f.message;
      }
    });
    _resolve(_reminders.map((r) => r.appointmentId));
  }

  Future<void> _moreReminders() async {
    final org = _org, next = _remindersNext;
    if (org == null || next == null) return;
    final gen = _remindersGeneration;
    setState(() => _remindersMore = true);
    final result = await _repo.listOrgReminders(org, date: _day, nextToken: next);
    if (!mounted || gen != _remindersGeneration) return;
    setState(() {
      _remindersMore = false;
      if (result case Success(value: final page)) {
        _reminders.addAll(page.reminders);
        _remindersNext = page.nextToken;
        _resolve(page.reminders.map((r) => r.appointmentId));
      }
    });
  }

  void _goToDay(DateTime d) {
    setState(() => _day = dayOf(d));
    _loadReminders();
  }

  void _refresh() => _tab == _Tab.deliveries ? _loadDeliveries() : _loadReminders();

  // ───────────────────────────── vista ─────────────────────────────

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<OrganizationsCubit, OrganizationsState>(
      builder: (context, _) {
        final org = activeOrganizationId(context);
        if (org == null) return const Center(child: CircularProgressIndicator());
        if (!_canRead(context, org)) {
          return const Center(
            child: UiEmptyState(
              icon: Icons.lock_outline_rounded,
              title: 'No puedes ver las notificaciones de esta clínica',
              body: 'Pide a la dueña o a la dirección que te den acceso a los envíos.',
            ),
          );
        }
        if (org != _org) {
          _org = org;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _org == org) _init(org);
          });
        }
        final wide = context.uiWide;
        final pad = context.uiPagePad;
        final content = _tab == _Tab.deliveries
            ? _deliveries(context, wide)
            : _remindersBody(context);
        final scroll = SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(pad, wide ? 18 : 10, pad, 16),
                child: _header(context, wide),
              ),
              UiTabs<_Tab>(
                tabs: const [
                  UiTabItem(id: _Tab.deliveries, label: 'Envíos'),
                  UiTabItem(id: _Tab.reminders, label: 'Recordatorios'),
                ],
                active: _tab,
                onChanged: (t) => setState(() => _tab = t),
              ),
              const SizedBox(height: 14),
              if (_tab == _Tab.deliveries) _filterBar(wide) else _dayBar(context, wide),
              Padding(padding: EdgeInsets.fromLTRB(pad, 18, pad, 8), child: content),
            ],
          ),
        );
        if (wide) return scroll;
        return RefreshIndicator(onRefresh: () async => _refresh(), child: scroll);
      },
    );
  }

  Widget _header(BuildContext context, bool wide) {
    final text = context.ui.text;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Notificaciones', style: text.screen.copyWith(fontSize: wide ? 28 : 24)),
              const SizedBox(height: 4),
              Text('Lo que la clínica envía por correo y WhatsApp.', style: text.support),
            ],
          ),
        ),
        if (wide) ...[
          const SizedBox(width: 12),
          UiButton(
            label: 'Actualizar',
            icon: Icons.refresh_rounded,
            variant: UiButtonVariant.secondary,
            size: UiButtonSize.sm,
            onPressed: _refresh,
          ),
        ],
      ],
    );
  }

  Widget _filterBar(bool wide) {
    final bar = UiFilterBar<int>(
      scope: const [
        UiSegment(value: 7, label: '7 días'),
        UiSegment(value: 30, label: '30 días'),
        UiSegment(value: 90, label: '90 días'),
      ],
      scopeValue: _filters.days,
      onScopeChanged: (d) => _setFilters(_filters.copyWith(days: d)),
      onOpenFilters: _openFilters,
      activeFilters: _activeFilters,
      onRemoveFilter: _removeFilter,
    );
    if (!wide) return bar;
    // En ventana ancha no se estira: los segmentos quedan de un tamaño cómodo.
    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 560 + context.uiPagePad * 2),
        child: bar,
      ),
    );
  }

  Widget _deliveries(BuildContext context, bool wide) {
    final list = _deliveryList(context, wide);
    if (!wide) return list;
    final selected = _selected;
    return LayoutBuilder(
      builder: (context, box) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: list),
          const SizedBox(width: 28),
          SizedBox(
            width: (box.maxWidth * 0.42).clamp(320.0, 440.0),
            child: selected == null
                ? const UiCard(
                    padding: EdgeInsets.zero,
                    child: UiEmptyState(
                      icon: Icons.send_outlined,
                      title: 'Elige un envío',
                      body: 'Verás a quién se envió, cómo le fue y, si no llegó, qué puedes hacer.',
                    ),
                  )
                : _SidePanel(
                    key: ValueKey(selected.idempotencyKey),
                    args: _args(selected),
                    now: widget.now,
                    onClose: () => setState(() => _selected = null),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _deliveryList(BuildContext context, bool wide) {
    final ui = context.ui;
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.only(top: 40),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return UiNotice(
        tone: UiTone.error,
        icon: Icons.wifi_off_rounded,
        title: 'No pudimos cargar los envíos',
        body: 'Revisa tu conexión. Si sigue pasando, inténtalo en unos minutos.',
        action: UiButton(
          label: 'Volver a intentar',
          icon: Icons.refresh_rounded,
          variant: UiButtonVariant.secondary,
          size: UiButtonSize.sm,
          onPressed: _loadDeliveries,
        ),
      );
    }
    final filtered = _filters.channel != null || _filters.status != null;
    if (_items.isEmpty) {
      final nextDays = switch (_filters.days) {
        7 => 30,
        30 => 90,
        _ => null,
      };
      return UiCard(
        padding: EdgeInsets.zero,
        child: filtered
            ? UiEmptyState(
                icon: Icons.filter_alt_off_outlined,
                title: 'Ningún envío con estos filtros',
                body: 'Prueba con otro periodo o quita los filtros.',
                action: UiButton(
                  label: 'Quitar filtros',
                  variant: UiButtonVariant.soft,
                  size: UiButtonSize.sm,
                  onPressed: () => _setFilters(const _Filters()),
                ),
              )
            : UiEmptyState(
                icon: Icons.send_outlined,
                title: 'Sin envíos $_periodPhrase',
                body:
                    'Cuando la clínica agende, confirme o cambie una cita, o salga un '
                    'recordatorio, lo verás aquí.',
                action: nextDays == null
                    ? null
                    : UiButton(
                        label: 'Ver los últimos $nextDays días',
                        variant: UiButtonVariant.soft,
                        size: UiButtonSize.sm,
                        onPressed: () => _setFilters(_filters.copyWith(days: nextDays)),
                      ),
              ),
      );
    }

    final now = _now();
    final groups = <DateTime, List<NotificationLogItem>>{};
    for (final n in _items) {
      groups.putIfAbsent(dayOf(n.createdAt ?? now), () => []).add(n);
    }
    final count = _items.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!filtered && _failed.isNotEmpty) ...[
          _failedNotice(context, now),
          const SizedBox(height: 24),
        ],
        if (filtered) ...[
          Text(
            _next == null
                ? '$count ${count == 1 ? 'envío' : 'envíos'} $_periodPhrase'
                : 'Los primeros $count envíos $_periodPhrase',
            style: ui.text.support,
          ),
          const SizedBox(height: 12),
        ],
        for (final (i, e) in groups.entries.indexed) ...[
          if (i > 0) const SizedBox(height: 24),
          UiSection(
            title: dayHeading(e.key, now),
            bare: true,
            child: UiItemList(
              children: [
                for (final n in e.value)
                  _DeliveryRow(
                    item: n,
                    appointment: _appointmentOf(n),
                    now: now,
                    selected: wide && _selected?.idempotencyKey == n.idempotencyKey,
                    onTap: () => _open(n),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
        if (_next != null) ...[
          Center(
            child: UiButton(
              label: 'Ver más envíos',
              variant: UiButtonVariant.secondary,
              size: UiButtonSize.sm,
              loading: _loadingMore,
              onPressed: _loadMore,
            ),
          ),
          const SizedBox(height: 16),
        ],
        Text(
          'Por privacidad sólo vemos qué se avisó, a quién y cómo le fue; nunca el mensaje.',
          textAlign: TextAlign.center,
          style: ui.text.meta,
        ),
      ],
    );
  }

  Widget _failedNotice(BuildContext context, DateTime now) {
    if (_failed.length == 1 && !_failedMore) {
      final n = _failed.first;
      final a = _appointmentOf(n);
      final who = a == null || a.patientName.isEmpty ? '' : ' de ${shortName(a.patientName)}';
      final when = n.createdAt == null ? '' : ', ${momentPhrase(n.createdAt!, now)}';
      final what = avisoTitle(n.template);
      return UiNotice(
        tone: UiTone.error,
        icon: Icons.warning_amber_rounded,
        title: 'Un aviso no se pudo enviar',
        body:
            'El${n.template == 'APPOINTMENT_REMINDER' ? ' recordatorio' : ' aviso «$what»'}$who '
            'por ${channelWord(n.channel)}$when.',
        action: UiButton(
          label: 'Ver qué pasó',
          variant: UiButtonVariant.secondary,
          size: UiButtonSize.sm,
          onPressed: () => _open(n),
        ),
      );
    }
    final total = _failedMore ? 'Más de ${_failed.length}' : '${_failed.length}';
    final period = _periodPhrase;
    return UiNotice(
      tone: UiTone.error,
      icon: Icons.warning_amber_rounded,
      title: '$total avisos no se pudieron enviar',
      body: '${period[0].toUpperCase()}${period.substring(1)}.',
      action: UiButton(
        label: 'Ver cuáles',
        variant: UiButtonVariant.secondary,
        size: UiButtonSize.sm,
        onPressed: () => _setFilters(_filters.copyWith(status: () => 'FAILED')),
      ),
    );
  }

  Widget _dayBar(BuildContext context, bool wide) {
    final ui = context.ui;
    final now = _now();
    final today = dayOf(now);
    final pad = context.uiPagePad;
    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: wide ? 760 + pad * 2 : double.infinity),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: pad),
          child: Row(
            children: [
              UiRoundButton(
                icon: Icons.chevron_left_rounded,
                size: 40,
                semanticLabel: 'Día anterior',
                onPressed: () => _goToDay(_day.subtract(const Duration(days: 1))),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      longDay(_day, now),
                      textAlign: TextAlign.center,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ui.text.item,
                    ),
                    Text(relativeDay(_day, now), style: ui.text.meta),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              UiRoundButton(
                icon: Icons.chevron_right_rounded,
                size: 40,
                semanticLabel: 'Día siguiente',
                onPressed: () => _goToDay(_day.add(const Duration(days: 1))),
              ),
              const SizedBox(width: 8),
              UiButton(
                label: 'Hoy',
                variant: UiButtonVariant.secondary,
                size: UiButtonSize.sm,
                onPressed: _day == today ? null : () => _goToDay(today),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _remindersBody(BuildContext context) {
    final now = _now();
    final Widget main;
    if (_remindersLoading) {
      main = const Padding(
        padding: EdgeInsets.only(top: 40),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (_remindersError != null) {
      main = UiNotice(
        tone: UiTone.error,
        icon: Icons.wifi_off_rounded,
        title: 'No pudimos cargar los recordatorios',
        body: 'Revisa tu conexión. Si sigue pasando, inténtalo en unos minutos.',
        action: UiButton(
          label: 'Volver a intentar',
          icon: Icons.refresh_rounded,
          variant: UiButtonVariant.secondary,
          size: UiButtonSize.sm,
          onPressed: _loadReminders,
        ),
      );
    } else if (_reminders.isEmpty) {
      main = UiCard(
        padding: EdgeInsets.zero,
        child: UiEmptyState(
          icon: Icons.notifications_off_outlined,
          title: 'No hay recordatorios por enviar',
          body: 'Ese día no hay citas, o sus recordatorios ya salieron.',
          action: UiButton(
            label: 'Ir a Envíos',
            variant: UiButtonVariant.soft,
            size: UiButtonSize.sm,
            onPressed: () => setState(() => _tab = _Tab.deliveries),
          ),
        ),
      );
    } else {
      main = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UiSection(
            title: 'Por enviar · ${_reminders.length}${_remindersNext == null ? '' : '+'}',
            bare: true,
            child: UiItemList(
              children: [
                for (final r in _reminders)
                  _ReminderRow(reminder: r, appointment: _appointments[r.appointmentId], now: now),
              ],
            ),
          ),
          if (_remindersNext != null) ...[
            const SizedBox(height: 16),
            Center(
              child: UiButton(
                label: 'Ver más',
                variant: UiButtonVariant.secondary,
                size: UiButtonSize.sm,
                loading: _remindersMore,
                onPressed: _moreReminders,
              ),
            ),
          ],
        ],
      );
    }
    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            main,
            const SizedBox(height: 20),
            UiNotice(
              tone: UiTone.info,
              icon: Icons.info_outline_rounded,
              body:
                  'Cada paciente elige con cuánta anticipación le llega (un día antes si no '
                  'elige). Si la cita cambia o se cancela, su recordatorio se mueve o se quita '
                  'solo. Los que ya salieron están en «Envíos».',
            ),
          ],
        ),
      ),
    );
  }
}

/// «● No se pudo enviar · Por WhatsApp».
class _StatusLine extends StatelessWidget {
  const _StatusLine({required this.item});

  final NotificationLogItem item;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final (label, tone) = deliveryStatus(item.status);
    final fg = tone.foreground(ui.colors);
    return Wrap(
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: ui.text.meta.copyWith(color: fg, fontWeight: FontWeight.w800),
            ),
          ],
        ),
        Text('· Por ${channelWord(item.channel)}', style: ui.text.meta),
      ],
    );
  }
}

class _DeliveryRow extends StatelessWidget {
  const _DeliveryRow({
    required this.item,
    required this.appointment,
    required this.now,
    required this.selected,
    required this.onTap,
  });

  final NotificationLogItem item;
  final Appointment? appointment;
  final DateTime now;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final n = item;
    final a = appointment;
    final apptAt = a == null ? null : appointmentLocal(a.date, a.time);
    final String? detail;
    if (staffTemplates.contains(n.template)) {
      detail = 'Para alguien del equipo';
    } else if (a != null && a.patientName.isNotEmpty) {
      detail = [a.patientName, if (apptAt != null) appointmentPhrase(apptAt, now)].join(' · ');
    } else {
      detail = null;
    }
    final tone = switch (n.status) {
      'FAILED' => UiTone.error,
      'SKIPPED' => UiTone.neutral,
      _ => UiTone.brand,
    };
    final row = UiListItem(
      leading: UiIconBox(icon: channelIcon(n.channel), tone: tone),
      title: avisoTitle(n.template),
      trailing: n.createdAt == null
          ? null
          : Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(clock(n.createdAt!), style: ui.text.meta),
            ),
      detail: detail,
      body: _StatusLine(item: n),
      chevron: true,
      onTap: onTap,
    );
    if (!selected) return row;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: c.surfaceAlt,
        border: Border(left: BorderSide(color: c.primary, width: 3)),
      ),
      child: row,
    );
  }
}

class _ReminderRow extends StatelessWidget {
  const _ReminderRow({required this.reminder, required this.appointment, required this.now});

  final ScheduledReminder reminder;
  final Appointment? appointment;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final r = reminder;
    final a = appointment;
    final status = appointmentStatusInfo[a?.status ?? r.status]?.$1;
    final doctor = a == null || a.doctorName.isEmpty ? null : 'Con ${a.doctorName}';
    final sendAt = r.reminderScheduledAt;
    final apptAt = a?.start?.toLocal() ?? (a == null ? null : appointmentLocal(a.date, a.time));
    final lead = sendAt == null || apptAt == null
        ? null
        : leadLabel((apptAt.difference(sendAt).inMinutes / 60).round());
    final sends = sendAt == null
        ? null
        : sendAt.isBefore(now)
        ? 'Sale en cuanto se procese'
        : 'Sale ${sendPhrase(sendAt, now)}';
    final line = [?sends, ?lead].join(' · ');
    return UiListItem(
      leading: Container(
        width: 54,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: c.surfaceAlt, borderRadius: BorderRadius.circular(14)),
        child: Text(
          r.time.isEmpty ? '—' : r.time,
          style: ui.text.item.copyWith(
            fontSize: 15,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
      title: a == null || a.patientName.isEmpty ? 'Paciente' : a.patientName,
      detail: [?doctor, ?status].join(' · '),
      body: line.isEmpty
          ? null
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(
                    Icons.notifications_active_outlined,
                    size: 14,
                    color: c.textSecondary,
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(child: Text(line, style: ui.text.meta)),
              ],
            ),
    );
  }
}

/// Detalle al lado de la lista en ventana ancha: título del aviso y «Cerrar».
class _SidePanel extends StatelessWidget {
  const _SidePanel({super.key, required this.args, required this.onClose, this.now});

  final DeliveryDetailArgs args;
  final VoidCallback onClose;
  final DateTime Function()? now;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                avisoTitle(args.item.template),
                style: ui.text.screen.copyWith(fontSize: 24),
              ),
            ),
            const SizedBox(width: 8),
            UiPressable(
              onTap: onClose,
              semanticLabel: 'Cerrar el detalle',
              focusRadius: BorderRadius.circular(18),
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: ui.colors.surfaceAlt, shape: BoxShape.circle),
                child: Icon(Icons.close_rounded, size: 18, color: ui.colors.textSecondary),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        NotificationDeliveryDetail(args: args, now: now),
      ],
    );
  }
}

// ───────────────────────────── hoja de filtros ─────────────────────────────

/// Píldora que se elige (con palomita cuando está elegida).
class _Choice extends StatelessWidget {
  const _Choice({required this.label, required this.on, required this.onTap});

  final String label;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    return Semantics(
      selected: on,
      button: true,
      child: UiPressable(
        onTap: onTap,
        scale: 0.96,
        focusRadius: ui.shape.pillRadius,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          height: 36,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: on ? UiTone.brand.container(c) : c.surface,
            borderRadius: ui.shape.pillRadius,
            border: Border.all(color: on ? c.primary : c.border, width: on ? 1.6 : 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (on) ...[
                Icon(Icons.check_rounded, size: 16, color: c.primary),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: ui.typography.strong(13.5, color: on ? c.primary : c.text, height: 1),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FiltersSheet extends StatefulWidget {
  const _FiltersSheet({required this.filters, required this.today});

  final _Filters filters;
  final DateTime today;

  @override
  State<_FiltersSheet> createState() => _FiltersSheetState();
}

class _FiltersSheetState extends State<_FiltersSheet> {
  late int _days = widget.filters.days;
  late DateTime _from = widget.filters.from ?? widget.today.subtract(const Duration(days: 29));
  late DateTime _to = widget.filters.to ?? widget.today;
  late String? _channel = widget.filters.channel;
  late String? _status = widget.filters.status;

  String? get _rangeError {
    if (_days != 0) return null;
    if (_from.isAfter(_to)) return 'La fecha de inicio va antes de la final.';
    if (_to.difference(_from).inDays > _maxRangeDays) return 'Elige hasta 6 meses a la vez.';
    return null;
  }

  Future<void> _pick({required bool from}) async {
    final first = DateTime(widget.today.year - 2, widget.today.month, widget.today.day);
    final current = from ? _from : _to;
    final picked = await showDatePicker(
      context: context,
      initialDate: current.isBefore(first) ? first : current,
      firstDate: first,
      lastDate: widget.today,
      helpText: from ? 'Desde' : 'Hasta',
    );
    if (picked == null || !mounted) return;
    setState(() => from ? _from = picked : _to = picked);
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final error = _rangeError;
    Widget label(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Text(text, style: ui.text.item),
    );
    return UiSheet(
      title: 'Filtros',
      actions: [
        UiButton(
          label: 'Quitar filtros',
          variant: UiButtonVariant.secondary,
          onPressed: () => Navigator.of(context).pop(const _Filters()),
        ),
        UiButton(
          label: 'Aplicar',
          reason: error == null ? null : 'Revisa las fechas',
          onPressed: error != null
              ? null
              : () => Navigator.of(context).pop(
                  _Filters(
                    days: _days,
                    from: _days == 0 ? _from : null,
                    to: _days == 0 ? _to : null,
                    channel: _channel,
                    status: _status,
                  ),
                ),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          label('Periodo'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final d in const [7, 30, 90])
                _Choice(label: '$d días', on: _days == d, onTap: () => setState(() => _days = d)),
              _Choice(
                label: 'Elegir fechas',
                on: _days == 0,
                onTap: () => setState(() => _days = 0),
              ),
            ],
          ),
          if (_days == 0) ...[
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: UiSelectField(
                    label: 'Desde',
                    value: fullShortDay(_from),
                    icon: Icons.calendar_month_outlined,
                    error: error == null ? null : '',
                    onTap: () => _pick(from: true),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: UiSelectField(
                    label: 'Hasta',
                    value: fullShortDay(_to),
                    icon: Icons.calendar_month_outlined,
                    error: error == null ? null : '',
                    onTap: () => _pick(from: false),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              error ?? 'Hasta 6 meses a la vez.',
              style: error == null ? ui.text.meta : ui.text.meta.copyWith(color: ui.colors.danger),
            ),
          ],
          const SizedBox(height: 24),
          label('Por dónde'),
          UiSegmentedToggle<String>.raised(
            segments: const [
              UiSegment(value: '', label: 'Todos'),
              UiSegment(value: 'EMAIL', label: 'Correo'),
              UiSegment(value: 'WHATSAPP', label: 'WhatsApp'),
            ],
            value: _channel ?? '',
            onChanged: (v) => setState(() => _channel = v.isEmpty ? null : v),
          ),
          const SizedBox(height: 24),
          label('Cómo le fue'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _Choice(
                label: 'Todos',
                on: _status == null,
                onTap: () => setState(() => _status = null),
              ),
              for (final s in filterStatuses)
                _Choice(
                  label: deliveryStatus(s).$1,
                  on: _status == s,
                  onTap: () => setState(() => _status = s),
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '«Entregado» y «Leído» sólo los informa WhatsApp; del correo sabemos que salió.',
            style: ui.text.meta,
          ),
        ],
      ),
    );
  }
}
