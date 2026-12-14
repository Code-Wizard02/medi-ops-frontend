import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../clinical/presentation/components/clinical_dialogs.dart' show whenInSentence;
import '../../../organizations/presentation/cubits/organizations_cubit.dart';
import '../../../organizations/presentation/cubits/organizations_state.dart';
import '../../../patients/presentation/components/patient_dialogs.dart'
    show activeOrganizationId, pickOption;
import '../../../scheduling/domain/scheduling_models.dart'
    show Appointment, appointmentStatusLabels;
import '../../../scheduling/presentation/components/appointment_widgets.dart' show dayMonth;
import '../../domain/payments_models.dart';
import '../../infrastructure/payments_repository.dart';
import '../components/org_payment_widgets.dart';
import '../components/patient_payment_widgets.dart' show shortMoney;
import '../components/payment_settings_view.dart';

enum _PaymentsTab {
  payments('pagos', 'Pagos'),
  reconciliation('conciliacion', 'Conciliación'),
  settings('configuracion', 'Configuración');

  const _PaymentsTab(this.slug, this.label);

  final String slug;
  final String label;
}

class _OrgPaymentScope {
  const _OrgPaymentScope({
    required this.canRead,
    required this.canManageSettings,
    required this.canRefund,
  });

  final bool canRead;
  final bool canManageSettings;
  final bool canRefund;

  bool get hasAny => canRead || canManageSettings || canRefund;

  static _OrgPaymentScope of(BuildContext context, String org) {
    final auth = context.watch<AuthCubit>().state;
    if (auth is! Authenticated) {
      return const _OrgPaymentScope(canRead: false, canManageSettings: false, canRefund: false);
    }
    final m = auth.profile.memberships
        .where((m) => m.organizationId == org && m.status == 'ACTIVE')
        .firstOrNull;
    final caps = m?.effectiveCapabilities ?? const <String>[];
    return _OrgPaymentScope(
      canRead: caps.contains(PaymentCaps.read),
      canManageSettings: caps.contains(PaymentCaps.settingsManage),
      canRefund: caps.contains(PaymentCaps.refund),
    );
  }
}

const _weekdays = ['Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado', 'Domingo'];

/// «Hoy · 27 nov», «Ayer · 26 nov», «Lunes · 24 nov».
String _dayGroup(DateTime? at, DateTime now) {
  if (at == null) return 'Sin fecha';
  final d = DateTime(at.year, at.month, at.day);
  final diff = DateTime(now.year, now.month, now.day).difference(d).inDays;
  final name = switch (diff) {
    0 => 'Hoy',
    1 => 'Ayer',
    _ => _weekdays[d.weekday - 1],
  };
  return '$name · ${dayMonth(d)}${d.year == now.year ? '' : ' ${d.year}'}';
}

/// Periodos que se ofrecen en la lista de pagos.
enum PaymentsPeriod {
  last7('Últimos 7 días'),
  last30('Últimos 30 días'),
  thisMonth('Este mes'),
  custom('Elegir fechas');

  const PaymentsPeriod(this.label);

  final String label;
}

/// Pagos en línea de la clínica (Épica 11, HU-054..HU-061). Cada pestaña respeta las
/// capacidades vigentes (`payments.read`, `payments.settings.manage`, `payments.refund`).
class OrgPaymentsPage extends StatefulWidget {
  const OrgPaymentsPage({super.key, this.initialTab, this.autoRefresh = false, this.now});

  final String? initialTab;
  final bool autoRefresh;

  /// Para las pruebas.
  final DateTime Function()? now;

  @override
  State<OrgPaymentsPage> createState() => _OrgPaymentsPageState();
}

class _OrgPaymentsPageState extends State<OrgPaymentsPage> {
  _PaymentsTab? _selected;
  int? _pending;

  @override
  void initState() {
    super.initState();
    _selected = _PaymentsTab.values.where((t) => t.slug == widget.initialTab).firstOrNull;
  }

  @override
  void didUpdateWidget(covariant OrgPaymentsPage old) {
    super.didUpdateWidget(old);
    if (old.initialTab != widget.initialTab) {
      _selected = _PaymentsTab.values.where((t) => t.slug == widget.initialTab).firstOrNull;
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<OrganizationsCubit, OrganizationsState>(
      builder: (context, _) {
        final org = activeOrganizationId(context);
        if (org == null) return const Center(child: CircularProgressIndicator());
        final scope = _OrgPaymentScope.of(context, org);
        final tabs = [
          if (scope.canRead) _PaymentsTab.payments,
          if (scope.canRead) _PaymentsTab.reconciliation,
          if (scope.canManageSettings || scope.canRead) _PaymentsTab.settings,
        ];
        if (!scope.hasAny || tabs.isEmpty) {
          return ListView(
            children: [
              const UiScreenHeader(title: 'Pagos', subtitle: 'Cobros en línea de la clínica'),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: context.uiPagePad),
                child: const UiCard(
                  padding: EdgeInsets.zero,
                  child: UiEmptyState(
                    icon: Icons.lock_outline_rounded,
                    title: 'No puedes ver los pagos',
                    body:
                        'Se necesita el permiso de pagos. Pídeselo a la titular de la '
                        'clínica en Equipo.',
                  ),
                ),
              ),
            ],
          );
        }
        final active = tabs.contains(_selected) ? _selected! : tabs.first;
        final pad = context.uiPagePad;
        final now = widget.now?.call() ?? DateTime.now();
        return ListView(
          padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 24),
          children: [
            const UiScreenHeader(title: 'Pagos', subtitle: 'Cobros en línea de la clínica'),
            UiTabs<_PaymentsTab>(
              tabs: [
                for (final t in tabs)
                  UiTabItem(
                    id: t,
                    label: t.label,
                    count: t == _PaymentsTab.reconciliation && (_pending ?? 0) > 0
                        ? _pending
                        : null,
                  ),
              ],
              active: active,
              onChanged: (t) => setState(() => _selected = t),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(pad, 16, pad, 8),
              child: switch (active) {
                _PaymentsTab.payments => _PaymentsTabView(
                  key: ValueKey('pay/$org'),
                  org: org,
                  canRefund: scope.canRefund,
                  now: now,
                ),
                _PaymentsTab.reconciliation => _ReconciliationTab(
                  key: ValueKey('rec/$org'),
                  org: org,
                  canReconcile: scope.canRefund,
                  now: now,
                  onCount: (n) {
                    if (n != _pending) setState(() => _pending = n);
                  },
                ),
                _PaymentsTab.settings => PaymentSettingsView(
                  key: ValueKey('cfg/$org/${scope.canManageSettings}'),
                  org: org,
                  canManage: scope.canManageSettings,
                  autoRefresh: widget.autoRefresh,
                ),
              },
            ),
          ],
        );
      },
    );
  }
}

// ═══════════════════════════ Pagos ═══════════════════════════

class _PaymentsTabView extends StatefulWidget {
  const _PaymentsTabView({
    super.key,
    required this.org,
    required this.canRefund,
    required this.now,
  });

  final String org;
  final bool canRefund;
  final DateTime now;

  @override
  State<_PaymentsTabView> createState() => _PaymentsTabViewState();
}

class _PaymentsTabViewState extends State<_PaymentsTabView> {
  final _repo = serviceLocator<PaymentsRepository>();
  PaymentsPeriod _period = PaymentsPeriod.last30;
  late DateTime _to = _today;
  late DateTime _from = _to.subtract(const Duration(days: 29));
  String? _status;
  final List<PaymentView> _items = [];
  Map<String, Appointment> _appointments = const {};
  String? _nextToken;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;
  String? _selectedId;

  DateTime get _today => DateTime(widget.now.year, widget.now.month, widget.now.day);

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({required bool reset}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _error = null;
        _items.clear();
        _nextToken = null;
      });
    } else {
      if (_loadingMore || _nextToken == null) return;
      setState(() => _loadingMore = true);
    }
    final result = await _repo.orgPayments(
      widget.org,
      from: paymentIsoDay(_from),
      to: paymentIsoDay(_to),
      status: _status,
      nextToken: reset ? null : _nextToken,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      _loadingMore = false;
      switch (result) {
        case Success(value: final page):
          _items.addAll(page.payments);
          _nextToken = page.nextToken;
        case FailureResult(failure: final f):
          _error = f.message;
      }
    });
    final found = await loadOrgPaymentAppointments(widget.org, _items.map((p) => p.appointmentId));
    if (mounted) setState(() => _appointments = found);
  }

  Future<void> _pickPeriod() async {
    final picked = await pickOption(
      context,
      title: 'Periodo',
      selected: _period.name,
      options: {for (final p in PaymentsPeriod.values) p.name: p.label},
    );
    if (picked == null || !mounted) return;
    final period = PaymentsPeriod.values.byName(picked);
    var from = _from;
    var to = _to;
    switch (period) {
      case PaymentsPeriod.last7:
        to = _today;
        from = to.subtract(const Duration(days: 6));
      case PaymentsPeriod.last30:
        to = _today;
        from = to.subtract(const Duration(days: 29));
      case PaymentsPeriod.thisMonth:
        to = _today;
        from = DateTime(to.year, to.month);
      case PaymentsPeriod.custom:
        final range = await showDateRangePicker(
          context: context,
          firstDate: DateTime(_today.year - 5),
          lastDate: _today,
          initialDateRange: DateTimeRange(start: _from, end: _to),
          helpText: 'Elige hasta 6 meses',
        );
        if (range == null || !mounted) return;
        if (range.end.difference(range.start).inDays > 184) {
          showUiToast(
            context,
            'Elige hasta 6 meses',
            subtitle: 'El servidor no busca pagos en periodos más largos.',
            icon: Icons.info_outline_rounded,
            tone: UiTone.warning,
          );
          return;
        }
        from = range.start;
        to = range.end;
    }
    setState(() {
      _period = period;
      _from = from;
      _to = to;
    });
    await _load(reset: true);
  }

  Future<void> _openFilters() async {
    final picked = await showUiSheet<String>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      desktopPlacement: UiSheetPlacement.side,
      builder: (_) => _StatusSheet(status: _status),
    );
    if (picked == null || !mounted) return;
    final status = picked.isEmpty ? null : picked;
    if (status == _status) return;
    setState(() => _status = status);
    await _load(reset: true);
  }

  Future<void> _open(PaymentView p) async {
    if (context.uiWide) {
      setState(() => _selectedId = p.paymentId);
      return;
    }
    final changed = await context.push<bool>(
      '/pagos/pago/${p.paymentId}',
      extra: OrgPaymentArgs(
        payment: p,
        appointment: _appointments[p.appointmentId],
        canRefund: widget.canRefund,
      ),
    );
    if (changed == true && mounted) await _load(reset: true);
  }

  String get _rangeLabel => 'del ${dayMonth(_from)} al ${dayMonth(_to)}';

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final wide = context.uiWide;
    final statusLabel = _status == null ? null : _statusOptions[_status];
    final controls = Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: _Pill(
            icon: Icons.calendar_today_rounded,
            label: _period == PaymentsPeriod.custom
                ? '${dayMonth(_from)} – ${dayMonth(_to)}'
                : _period.label,
            onTap: _pickPeriod,
          ),
        ),
        const SizedBox(width: 8),
        _FiltersButton(count: _status == null ? 0 : 1, onTap: _openFilters),
      ],
    );
    final Widget list;
    if (_loading) {
      list = Column(
        children: [
          for (var i = 0; i < 4; i++)
            const Padding(
              padding: EdgeInsets.only(bottom: 10),
              child: SizedBox(height: 76, child: UiShimmer(radius: 18, repeat: true)),
            ),
        ],
      );
    } else if (_error != null) {
      list = UiNotice(
        tone: UiTone.error,
        icon: Icons.error_outline_rounded,
        title: 'No pudimos cargar los pagos',
        body: _error,
        action: UiButton(
          label: 'Reintentar',
          variant: UiButtonVariant.secondary,
          size: UiButtonSize.sm,
          onPressed: () => _load(reset: true),
        ),
      );
    } else if (_items.isEmpty) {
      list = UiCard(
        padding: EdgeInsets.zero,
        child: UiEmptyState(
          icon: Icons.receipt_long_outlined,
          title: 'Sin pagos en este periodo',
          body: _status == null
              ? 'Cuando los pacientes paguen en línea al agendar, aquí verás cada cobro.'
              : 'No hay pagos con ese estado $_rangeLabel.',
        ),
      );
    } else {
      final groups = <String, List<PaymentView>>{};
      for (final p in _items) {
        (groups[_dayGroup(p.createdAt, widget.now)] ??= []).add(p);
      }
      final selected = wide ? (_selectedId ?? _items.first.paymentId) : null;
      list = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final e in groups.entries) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(e.key.toUpperCase(), style: ui.text.group),
            ),
            UiItemList(
              children: [
                for (final p in e.value)
                  OrgPaymentRow(
                    payment: p,
                    appointment: _appointments[p.appointmentId],
                    selected: p.paymentId == selected,
                    onTap: () => _open(p),
                  ),
              ],
            ),
            const SizedBox(height: 18),
          ],
          if (_nextToken != null)
            Center(
              child: UiButton(
                label: 'Ver más',
                variant: UiButtonVariant.secondary,
                size: UiButtonSize.sm,
                loading: _loadingMore,
                onPressed: () => _load(reset: false),
              ),
            ),
        ],
      );
    }
    final column = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_loading && _error == null && _items.isNotEmpty) ...[
          _Summary(items: _items, rangeLabel: _rangeLabel, partial: _nextToken != null),
          const SizedBox(height: 16),
        ],
        controls,
        if (statusLabel != null) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _Chip(label: statusLabel),
              UiButton(
                label: 'Quitar filtro',
                variant: UiButtonVariant.text,
                size: UiButtonSize.sm,
                onPressed: () {
                  setState(() => _status = null);
                  _load(reset: true);
                },
              ),
            ],
          ),
        ],
        const SizedBox(height: 18),
        list,
      ],
    );
    if (!wide || _items.isEmpty || _loading) return column;
    final selected = _items.where((p) => p.paymentId == _selectedId).firstOrNull ?? _items.first;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(child: column),
        const SizedBox(width: 32),
        Expanded(
          child: UiCard(
            padding: const EdgeInsets.all(22),
            child: OrgPaymentDetail(
              key: ValueKey(selected.paymentId),
              organizationId: widget.org,
              payment: selected,
              appointment: _appointments[selected.appointmentId],
              canRefund: widget.canRefund,
              now: widget.now,
              onChanged: () => _load(reset: true),
            ),
          ),
        ),
      ],
    );
  }
}

const _statusOptions = {
  'SUCCEEDED': 'Confirmados',
  'PENDING': 'Pendientes',
  'FAILED': 'Fallidos',
  'CANCELLED': 'Cancelados',
  'REFUNDED': 'Reembolsados',
};

class _Summary extends StatelessWidget {
  const _Summary({required this.items, required this.rangeLabel, required this.partial});

  final List<PaymentView> items;
  final String rangeLabel;
  final bool partial;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    int count(bool Function(PaymentView) f) => items.where(f).length;
    final paid = items.where((p) => p.status == 'SUCCEEDED');
    final total = paid.fold<int>(0, (a, p) => a + p.amountMinor - p.refundedAmountMinor);
    final currency = items.first.currency;
    final parts = [
      (count((p) => p.status == 'SUCCEEDED'), 'confirmado', 'confirmados', c.success),
      (count((p) => p.isPending), 'pendiente', 'pendientes', c.warning),
      (count((p) => p.status == 'FAILED'), 'fallido', 'fallidos', c.danger),
      (count((p) => p.status == 'CANCELLED'), 'cancelado', 'cancelados', c.textTertiary),
      (count((p) => p.status == 'REFUNDED'), 'reembolsado', 'reembolsados', c.textTertiary),
    ].where((x) => x.$1 > 0);
    return UiCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Cobrado $rangeLabel', style: ui.text.support),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(shortMoney(total, currency), style: ui.text.figure.copyWith(fontSize: 32)),
              const SizedBox(width: 6),
              Text(
                currency.isEmpty ? 'MXN' : currency,
                style: ui.text.meta.copyWith(fontWeight: FontWeight.w800),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 16,
            runSpacing: 6,
            children: [
              for (final (n, one, many, color) in parts)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 6),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '$n ',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          TextSpan(text: n == 1 ? one : many),
                        ],
                      ),
                      style: ui.text.support.copyWith(color: c.text),
                    ),
                  ],
                ),
            ],
          ),
          if (partial) ...[
            const SizedBox(height: 8),
            Text('Suma de los pagos cargados; hay más abajo.', style: ui.text.meta),
          ],
        ],
      ),
    );
  }
}

class _StatusSheet extends StatefulWidget {
  const _StatusSheet({required this.status});

  final String? status;

  @override
  State<_StatusSheet> createState() => _StatusSheetState();
}

class _StatusSheetState extends State<_StatusSheet> {
  late String _status = widget.status ?? '';

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    const help = {
      '': 'Todos los cobros del periodo.',
      'SUCCEEDED': 'Stripe ya confirmó el cobro.',
      'PENDING': 'El paciente aún no termina de pagar.',
      'FAILED': 'La tarjeta se rechazó o hubo un error.',
      'CANCELLED': 'Se canceló antes de cobrar.',
      'REFUNDED': 'Se devolvió completo.',
    };
    final options = {'': 'Todos', ..._statusOptions};
    return UiSheet(
      title: 'Filtrar pagos',
      actions: [
        UiButton(
          label: 'Quitar filtro',
          variant: UiButtonVariant.secondary,
          onPressed: () => Navigator.of(context).pop(''),
        ),
        UiButton(label: 'Aplicar', onPressed: () => Navigator.of(context).pop(_status)),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Estado', style: ui.text.item.copyWith(fontSize: 15)),
          const SizedBox(height: 4),
          for (final (i, e) in options.entries.indexed)
            UiRadioRow(
              title: e.value,
              help: help[e.key] ?? '',
              selected: _status == e.key,
              divider: i > 0,
              onTap: () => setState(() => _status = e.key),
            ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    return UiPressable(
      onTap: onTap,
      semanticLabel: 'Periodo: $label',
      focusRadius: ui.shape.pillRadius,
      child: Container(
        height: 40,
        padding: const EdgeInsets.fromLTRB(14, 0, 10, 0),
        decoration: BoxDecoration(
          color: c.surface,
          borderRadius: ui.shape.pillRadius,
          border: Border.all(color: c.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: c.textSecondary),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ui.text.item.copyWith(fontSize: 13.5),
              ),
            ),
            const SizedBox(width: 4),
            Icon(Icons.expand_more_rounded, size: 18, color: c.textSecondary),
          ],
        ),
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
      semanticLabel: count == 0 ? 'Filtros' : 'Filtros, $count activo',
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

class _Chip extends StatelessWidget {
  const _Chip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    return Container(
      padding: const EdgeInsets.fromLTRB(11, 5, 11, 5),
      decoration: BoxDecoration(
        color: UiTone.brand.container(c),
        borderRadius: ui.shape.pillRadius,
      ),
      child: Text(
        label,
        style: ui.text.meta.copyWith(color: c.primary, fontWeight: FontWeight.w700),
      ),
    );
  }
}

// ═══════════════════════════ Conciliación ═══════════════════════════

/// Estado de un aviso de Stripe en palabras.
(String, UiTone) webhookStatus(String status) => switch (status.toUpperCase()) {
  'PROCESSING' || 'RECEIVED' => ('En proceso', UiTone.warning),
  'PENDING' || 'QUEUED' => ('En espera', UiTone.warning),
  'FAILED' || 'ERROR' => ('Con error', UiTone.error),
  _ => (
    status.isEmpty ? 'En espera' : status[0] + status.substring(1).toLowerCase(),
    UiTone.warning,
  ),
};

class _ReconciliationTab extends StatefulWidget {
  const _ReconciliationTab({
    super.key,
    required this.org,
    required this.canReconcile,
    required this.now,
    required this.onCount,
  });

  final String org;
  final bool canReconcile;
  final DateTime now;
  final ValueChanged<int> onCount;

  @override
  State<_ReconciliationTab> createState() => _ReconciliationTabState();
}

class _ReconciliationTabState extends State<_ReconciliationTab> {
  final _repo = serviceLocator<PaymentsRepository>();
  final List<PaymentView> _pendingPayments = [];
  final List<PendingWebhookView> _webhooks = [];
  final List<MismatchedAppointmentView> _mismatched = [];
  Map<String, Appointment> _appointments = const {};
  String? _nextToken;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({required bool reset}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _error = null;
        _pendingPayments.clear();
        _webhooks.clear();
        _mismatched.clear();
        _nextToken = null;
      });
    } else {
      if (_loadingMore || _nextToken == null) return;
      setState(() => _loadingMore = true);
    }
    final result = await _repo.orgReconciliation(widget.org, nextToken: reset ? null : _nextToken);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _loadingMore = false;
      switch (result) {
        case Success(value: final data):
          _pendingPayments.addAll(data.pendingPayments);
          _webhooks.addAll(data.pendingWebhooks);
          _mismatched.addAll(data.mismatchedAppointments);
          _nextToken = data.nextToken;
        case FailureResult(failure: final f):
          _error = f.message;
      }
    });
    if (_error == null) {
      widget.onCount(_pendingPayments.length + _webhooks.length + _mismatched.length);
    }
    final found = await loadOrgPaymentAppointments(widget.org, [
      for (final p in _pendingPayments) p.appointmentId,
      for (final m in _mismatched) m.appointmentId,
    ]);
    if (mounted) setState(() => _appointments = found);
  }

  Future<void> _reconcile(String paymentId, Appointment? a, String detail) async {
    final reason = await showUiSheet<String>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      desktopPlacement: UiSheetPlacement.side,
      builder: (_) => ReconcileSheet(
        title: 'Revisar el pago de ${orgPaymentPayer(a).split(' ').take(2).join(' ')}',
        subtitle: detail,
      ),
    );
    if (reason == null || !mounted) return;
    final result = await _repo.reconcilePayment(widget.org, paymentId, reason: reason);
    if (!mounted) return;
    switch (result) {
      case Success(value: final res):
        showUiToast(
          context,
          'Conciliaste el pago',
          subtitle: reconcileActionLabel(res.actionTaken),
        );
        await _load(reset: true);
      case FailureResult(failure: final f):
        showUiToast(
          context,
          'No se concilió el pago',
          subtitle: f.message,
          icon: Icons.error_outline_rounded,
          tone: UiTone.error,
        );
    }
  }

  void _openPayment(PaymentView p) => context.push(
    '/pagos/pago/${p.paymentId}',
    extra: OrgPaymentArgs(
      payment: p,
      appointment: _appointments[p.appointmentId],
      canRefund: false,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    if (_loading) {
      return Column(
        children: [
          for (var i = 0; i < 3; i++)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: SizedBox(height: 96, child: UiShimmer(radius: 18, repeat: true)),
            ),
        ],
      );
    }
    if (_error != null) {
      return UiNotice(
        tone: UiTone.error,
        icon: Icons.error_outline_rounded,
        title: 'No pudimos revisar los pagos',
        body: _error,
        action: UiButton(
          label: 'Reintentar',
          variant: UiButtonVariant.secondary,
          size: UiButtonSize.sm,
          onPressed: () => _load(reset: true),
        ),
      );
    }
    final maxWidth = context.uiWide ? 820.0 : double.infinity;
    if (_pendingPayments.isEmpty && _webhooks.isEmpty && _mismatched.isEmpty) {
      return Align(
        alignment: Alignment.topLeft,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: context.uiWide ? 720 : double.infinity),
          child: UiCard(
            padding: EdgeInsets.zero,
            child: UiEmptyState(
              icon: Icons.check_circle_outline_rounded,
              title: 'Todo cuadra',
              body:
                  'Los pagos y las citas coinciden con lo que avisó Stripe. Si algo no '
                  'cuadra, aparecerá aquí.',
              action: UiButton(
                label: 'Revisar otra vez',
                icon: Icons.refresh_rounded,
                variant: UiButtonVariant.secondary,
                size: UiButtonSize.sm,
                onPressed: () => _load(reset: true),
              ),
            ),
          ),
        ),
      );
    }
    Widget section(String title, Widget child) => Padding(
      padding: const EdgeInsets.only(bottom: 24),
      child: UiSection(title: title, bare: true, child: child),
    );
    String statusWord(String s) =>
        (paymentStatusLabels[s]?.$1 ?? s).toLowerCase().replaceAll('creado', 'sin pagar');
    String appointmentWord(String s) => switch (s) {
      'SCHEDULED' => 'por confirmar',
      'PENDING_PAYMENT' => 'esperando el pago',
      _ => (appointmentStatusLabels[s]?.$1 ?? s).toLowerCase(),
    };
    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    'Lo que no cuadró entre Stripe y las citas. Normalmente se arregla solo '
                    'en unos minutos.',
                    style: ui.text.support,
                  ),
                ),
                UiButton(
                  label: 'Actualizar',
                  icon: Icons.refresh_rounded,
                  variant: UiButtonVariant.text,
                  size: UiButtonSize.sm,
                  onPressed: () => _load(reset: true),
                ),
              ],
            ),
            const SizedBox(height: 16),
            if (_pendingPayments.isNotEmpty)
              section(
                'Pagos sin confirmar',
                UiItemList(
                  children: [
                    for (final p in _pendingPayments)
                      OrgPaymentRow(
                        payment: p,
                        appointment: _appointments[p.appointmentId],
                        note: 'Stripe no ha avisado si se cobró',
                        onTap: () => _openPayment(p),
                        footer: [
                          if (widget.canReconcile)
                            UiButton(
                              label: 'Revisar',
                              icon: Icons.balance_rounded,
                              variant: UiButtonVariant.secondary,
                              size: UiButtonSize.sm,
                              onPressed: () => _reconcile(
                                p.paymentId,
                                _appointments[p.appointmentId],
                                [
                                  shortMoney(p.amountMinor, p.currency),
                                  orgPaymentConcept(_appointments[p.appointmentId]),
                                ].join(' · '),
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            if (_mismatched.isNotEmpty)
              section(
                'Citas que no cuadran',
                UiItemList(
                  children: [
                    for (final m in _mismatched)
                      UiListItem(
                        leading: UiAvatar(
                          name: orgPaymentPayer(_appointments[m.appointmentId]),
                          tone: UiTone.neutral,
                        ),
                        title: orgPaymentPayer(_appointments[m.appointmentId]),
                        detail: [
                          orgPaymentConcept(_appointments[m.appointmentId]),
                          if (_appointments[m.appointmentId] case final a?)
                            '${dayMonth(DateTime.tryParse(a.date) ?? widget.now)}, ${a.time}',
                        ].join(' · '),
                        meta:
                            'El pago está ${statusWord(m.paymentStatus)}, pero la cita '
                            'está ${appointmentWord(m.appointmentStatus)}',
                        footer: [
                          if (widget.canReconcile)
                            UiButton(
                              label: 'Revisar',
                              icon: Icons.balance_rounded,
                              variant: UiButtonVariant.secondary,
                              size: UiButtonSize.sm,
                              onPressed: () => _reconcile(
                                m.paymentId,
                                _appointments[m.appointmentId],
                                'La cita está ${appointmentWord(m.appointmentStatus)}',
                              ),
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            if (_webhooks.isNotEmpty)
              section(
                'Avisos de Stripe por procesar',
                UiItemList(
                  children: [
                    for (final w in _webhooks)
                      UiListItem(
                        leading: const UiIconBox(
                          icon: Icons.inbox_outlined,
                          tone: UiTone.neutral,
                          size: 40,
                        ),
                        title: 'Aviso de Stripe',
                        trailing: UiStatusChip(
                          webhookStatus(w.status).$1,
                          tone: webhookStatus(w.status).$2,
                          dot: true,
                        ),
                        detail: w.receivedAt == null
                            ? null
                            : 'Llegó ${whenInSentence(w.receivedAt, widget.now)}',
                        meta: (w.error ?? '').isNotEmpty
                            ? '${w.providerEventId} · ${w.error}'
                            : '${w.providerEventId} · se reintenta solo',
                      ),
                  ],
                ),
              ),
            if (_nextToken != null)
              Center(
                child: UiButton(
                  label: 'Ver más',
                  variant: UiButtonVariant.secondary,
                  size: UiButtonSize.sm,
                  loading: _loadingMore,
                  onPressed: () => _load(reset: false),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

// ═══════════════════════════ Detalle a pantalla completa ═══════════════════════════

/// Lo que se pasa al abrir un pago desde la lista.
class OrgPaymentArgs {
  const OrgPaymentArgs({required this.payment, this.appointment, this.canRefund = false});

  final PaymentView payment;
  final Appointment? appointment;
  final bool canRefund;
}

/// Un pago de la clínica a pantalla completa en el teléfono. Al volver devuelve true si
/// se pidió un reembolso.
class OrgPaymentPage extends StatefulWidget {
  const OrgPaymentPage({super.key, required this.paymentId, this.args});

  final String paymentId;
  final OrgPaymentArgs? args;

  @override
  State<OrgPaymentPage> createState() => _OrgPaymentPageState();
}

class _OrgPaymentPageState extends State<OrgPaymentPage> {
  late PaymentView? _payment = widget.args?.payment;
  late Appointment? _appointment = widget.args?.appointment;
  String? _error;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    if (_payment == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _recover());
    }
  }

  /// Al recargar la página no hay args: se busca el pago y su cita.
  Future<void> _recover() async {
    final org = activeOrganizationId(context);
    if (org == null) return;
    final result = await serviceLocator<PaymentsRepository>().orgPaymentDetail(
      org,
      widget.paymentId,
    );
    if (!mounted) return;
    switch (result) {
      case Success(value: final d):
        setState(() => _payment = d.payment);
        final found = await loadOrgPaymentAppointments(org, [d.payment.appointmentId]);
        if (mounted) setState(() => _appointment = found[d.payment.appointmentId]);
      case FailureResult(failure: final f):
        setState(() => _error = f.message);
    }
  }

  void _back() => context.canPop() ? context.pop(_changed) : context.go('/pagos');

  @override
  Widget build(BuildContext context) {
    final pad = context.uiPagePad;
    final p = _payment;
    final org = activeOrganizationId(context);
    final auth = context.watch<AuthCubit>().state;
    final canRefund =
        widget.args?.canRefund ??
        (auth is Authenticated &&
            auth.profile.memberships.any(
              (m) =>
                  m.organizationId == org && m.effectiveCapabilities.contains(PaymentCaps.refund),
            ));
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          UiSubpageHeader(
            title: 'Pago',
            subtitle: p == null ? null : orgPaymentPayer(_appointment),
            backLabel: 'Pagos',
            onBack: _back,
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            child: Align(
              alignment: Alignment.topLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: p != null && org != null
                    ? OrgPaymentDetail(
                        organizationId: org,
                        payment: p,
                        appointment: _appointment,
                        canRefund: canRefund,
                        onChanged: () => _changed = true,
                      )
                    : _error != null
                    ? UiNotice(
                        tone: UiTone.error,
                        icon: Icons.error_outline_rounded,
                        title: 'No pudimos cargar el pago',
                        body: _error,
                      )
                    : const Padding(
                        padding: EdgeInsets.all(32),
                        child: Center(child: CircularProgressIndicator()),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
