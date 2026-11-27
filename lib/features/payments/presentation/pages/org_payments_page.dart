import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/app_alert_banner.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../organizations/presentation/cubits/organizations_cubit.dart';
import '../../../organizations/presentation/cubits/organizations_state.dart';
import '../../../patients/presentation/components/patient_dialogs.dart'
    show activeOrganizationId, toast;
import '../../../scheduling/presentation/components/scheduling_widgets.dart'
    show AppointmentStatusBadge;
import '../../domain/payments_models.dart';
import '../../infrastructure/payments_repository.dart';
import '../components/payment_widgets.dart';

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
      return const _OrgPaymentScope(
        canRead: false,
        canManageSettings: false,
        canRefund: false,
      );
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

/// Hub de pagos electrónicos de la organización (Épica 11, HU-054..HU-061).
///
/// Cada pestaña respeta estrictamente las capacidades vigentes de la membresía
/// (`payments.read`, `payments.settings.manage`, `payments.refund`, D-03/D-07).
class OrgPaymentsPage extends StatefulWidget {
  const OrgPaymentsPage({
    super.key,
    this.initialTab,
    this.autoRefresh = false,
  });

  final String? initialTab;
  final bool autoRefresh;

  @override
  State<OrgPaymentsPage> createState() => _OrgPaymentsPageState();
}

class _OrgPaymentsPageState extends State<OrgPaymentsPage> {
  _PaymentsTab? _selected;

  @override
  void initState() {
    super.initState();
    _selected = _parseTab(widget.initialTab);
  }

  _PaymentsTab? _parseTab(String? slug) {
    if (slug == null) return null;
    for (final t in _PaymentsTab.values) {
      if (t.slug == slug) return t;
    }
    return null;
  }

  List<_PaymentsTab> _availableTabs(_OrgPaymentScope scope) => [
    if (scope.canRead) _PaymentsTab.payments,
    if (scope.canRead) _PaymentsTab.reconciliation,
    if (scope.canManageSettings || scope.canRead) _PaymentsTab.settings,
  ];

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(
      context,
    ).copyWith(color: colors.textMuted);

    return BlocBuilder<OrganizationsCubit, OrganizationsState>(
      builder: (context, _) {
        final org = activeOrganizationId(context);
        if (org == null) {
          return const Center(child: CircularProgressIndicator());
        }
        final scope = _OrgPaymentScope.of(context, org);
        final tabs = _availableTabs(scope);

        if (!scope.hasAny || tabs.isEmpty) {
          return SingleChildScrollView(
            padding: AppDimensions.paddingPage,
            child: PaymentSectionCard(
              title: 'Acceso restringido',
              icon: LucideIcons.shieldAlert,
              child: Text(
                'Tu membresía en la organización activa no tiene capacidades para '
                'consultar pagos, gestionar cobros ni realizar reembolsos.',
                style: muted,
              ),
            ),
          );
        }

        final activeTab = tabs.contains(_selected) ? _selected! : tabs.first;

        return SingleChildScrollView(
          padding: AppDimensions.paddingPage,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Pagos', style: AppTypography.heading2(context)),
              AppDimensions.gap4,
              Text(
                'Cobros electrónicos directos a tu organización, reembolsos, '
                'conciliación y configuración de la cuenta conectada.',
                style: muted,
              ),
              AppDimensions.gap16,
              Wrap(
                spacing: AppDimensions.space8,
                runSpacing: AppDimensions.space8,
                children: [
                  for (final t in tabs)
                    UiPill(
                      label: t.label,
                      selected: t == activeTab,
                      onPressed: () => setState(() => _selected = t),
                    ),
                ],
              ),
              AppDimensions.gap16,
              switch (activeTab) {
                _PaymentsTab.payments => _OrgPaymentsListTab(
                  key: ValueKey('pay/$org/${scope.canRefund}'),
                  org: org,
                  canRefund: scope.canRefund,
                ),
                _PaymentsTab.reconciliation => _ReconciliationTab(
                  key: ValueKey('rec/$org/${scope.canRefund}'),
                  org: org,
                  canRefund: scope.canRefund,
                ),
                _PaymentsTab.settings => _PaymentSettingsTab(
                  key: ValueKey('cfg/$org/${scope.canManageSettings}'),
                  org: org,
                  canManage: scope.canManageSettings,
                  autoRefresh: widget.autoRefresh,
                ),
              },
            ],
          ),
        );
      },
    );
  }
}

// ═══════════════════════ Tab 1: Pagos de la organización ═══════════════════════

class _OrgPaymentsListTab extends StatefulWidget {
  const _OrgPaymentsListTab({
    super.key,
    required this.org,
    required this.canRefund,
  });

  final String org;
  final bool canRefund;

  @override
  State<_OrgPaymentsListTab> createState() => _OrgPaymentsListTabState();
}

class _OrgPaymentsListTabState extends State<_OrgPaymentsListTab> {
  final _repo = serviceLocator<PaymentsRepository>();
  late DateTime _from;
  late DateTime _to;
  String? _status;
  final List<PaymentView> _items = [];
  String? _nextToken;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _to = DateTime(now.year, now.month, now.day);
    _from = _to.subtract(const Duration(days: 29));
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
          _error = null;
        case FailureResult(failure: final f):
          _error = f.message;
      }
    });
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final now = DateTime.now();
    final current = isFrom ? _from : _to;
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 1),
    );
    if (picked == null || !mounted) return;
    final nextFrom = isFrom ? picked : _from;
    final nextTo = isFrom ? _to : picked;
    if (nextFrom.isAfter(nextTo)) {
      toast(
        context,
        'La fecha inicial no puede ser posterior a la final.',
        error: true,
      );
      return;
    }
    if (nextTo.difference(nextFrom).inDays > 184) {
      toast(
        context,
        'El rango máximo de consulta es de 6 meses.',
        error: true,
      );
      return;
    }
    setState(() {
      _from = nextFrom;
      _to = nextTo;
    });
    await _load(reset: true);
  }

  Future<void> _openDetail(PaymentView p) async {
    final changed = await PaymentDetailDialog.show(
      context,
      paymentId: p.paymentId,
      organizationId: widget.org,
      canRefund: widget.canRefund,
      loadDetail: () => _repo.orgPaymentDetail(widget.org, p.paymentId),
    );
    if (changed && mounted) {
      await _load(reset: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(
      context,
    ).copyWith(color: colors.textMuted);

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
              onPressed: () => _pickDate(isFrom: true),
              child: Text('Desde: ${paymentIsoDay(_from)}'),
            ),
            ShadButton.outline(
              size: ShadButtonSize.sm,
              leading: const Icon(LucideIcons.calendar, size: 14),
              onPressed: () => _pickDate(isFrom: false),
              child: Text('Hasta: ${paymentIsoDay(_to)}'),
            ),
            ShadButton.ghost(
              size: ShadButtonSize.sm,
              leading: const Icon(LucideIcons.refreshCw, size: 14),
              onPressed: _loading ? null : () => _load(reset: true),
              child: const Text('Actualizar'),
            ),
          ],
        ),
        AppDimensions.gap12,
        Wrap(
          spacing: AppDimensions.space8,
          runSpacing: AppDimensions.space8,
          children: [
            for (final (value, label) in const [
              (null, 'Todos'),
              ('PENDING', 'Pendientes'),
              ('SUCCEEDED', 'Confirmados'),
              ('FAILED', 'Fallidos'),
              ('CANCELLED', 'Cancelados'),
              ('REFUNDED', 'Reembolsados'),
            ])
              UiPill(
                label: label,
                selected: _status == value,
                hPad: 12,
                vPad: 6,
                onPressed: () {
                  if (_status == value) return;
                  setState(() => _status = value);
                  _load(reset: true);
                },
              ),
          ],
        ),
        AppDimensions.gap16,
        PaymentSectionCard(
          title: 'Pagos de la organización',
          subtitle:
              'Toca un pago para consultar su historial inmutable, reembolsos '
              'y solicitar devoluciones.',
          child: _loading
              ? const Padding(
                  padding: EdgeInsets.all(AppDimensions.space16),
                  child: Center(child: CircularProgressIndicator()),
                )
              : _error != null
              ? Text(_error!, style: muted.copyWith(color: colors.error))
              : _items.isEmpty
              ? Text(
                  'No hay pagos en el rango y filtro seleccionados.',
                  style: muted,
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final p in _items)
                      PaymentSummaryTile(
                        payment: p,
                        onTap: () => _openDetail(p),
                      ),
                    if (_nextToken != null) ...[
                      AppDimensions.gap8,
                      Align(
                        alignment: Alignment.center,
                        child: ShadButton.outline(
                          size: ShadButtonSize.sm,
                          onPressed: _loadingMore
                              ? null
                              : () => _load(reset: false),
                          child: Text(
                            _loadingMore ? 'Cargando…' : 'Cargar más',
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}

// ═══════════════════════════ Tab 2: Conciliación ═══════════════════════════

class _ReconciliationTab extends StatefulWidget {
  const _ReconciliationTab({
    super.key,
    required this.org,
    required this.canRefund,
  });

  final String org;
  final bool canRefund;

  @override
  State<_ReconciliationTab> createState() => _ReconciliationTabState();
}

class _ReconciliationTabState extends State<_ReconciliationTab> {
  final _repo = serviceLocator<PaymentsRepository>();
  final List<PaymentView> _pendingPayments = [];
  final List<PendingWebhookView> _pendingWebhooks = [];
  final List<MismatchedAppointmentView> _mismatched = [];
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
        _pendingWebhooks.clear();
        _mismatched.clear();
        _nextToken = null;
      });
    } else {
      if (_loadingMore || _nextToken == null) return;
      setState(() => _loadingMore = true);
    }

    final result = await _repo.orgReconciliation(
      widget.org,
      nextToken: reset ? null : _nextToken,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      _loadingMore = false;
      switch (result) {
        case Success(value: final data):
          _pendingPayments.addAll(data.pendingPayments);
          _pendingWebhooks.addAll(data.pendingWebhooks);
          _mismatched.addAll(data.mismatchedAppointments);
          _nextToken = data.nextToken;
          _error = null;
        case FailureResult(failure: final f):
          _error = f.message;
      }
    });
  }

  Future<void> _reconcile(String paymentId, {String? appointmentId}) async {
    final reason = await askReconcileReason(
      context,
      paymentId: paymentId,
      appointmentId: appointmentId,
    );
    if (reason == null || !mounted) return;

    final result = await _repo.reconcilePayment(
      widget.org,
      paymentId,
      reason: reason,
    );
    if (!mounted) return;
    switch (result) {
      case Success(value: final res):
        toast(context, reconcileActionLabel(res.actionTaken));
        await _load(reset: true);
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
  }

  Future<void> _openDetail(PaymentView p) async {
    final changed = await PaymentDetailDialog.show(
      context,
      paymentId: p.paymentId,
      organizationId: widget.org,
      canRefund: widget.canRefund,
      loadDetail: () => _repo.orgPaymentDetail(widget.org, p.paymentId),
    );
    if (changed && mounted) {
      await _load(reset: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(
      context,
    ).copyWith(color: colors.textMuted);

    if (_loading) {
      return const Padding(
        padding: EdgeInsets.all(AppDimensions.space24),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_error != null) {
      return Text(_error!, style: muted.copyWith(color: colors.error));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Monitorea pagos pendientes, webhooks sin procesar y desfases '
                'entre el pago y la cita (HU-060).',
                style: muted,
              ),
            ),
            AppDimensions.hGap8,
            ShadButton.outline(
              size: ShadButtonSize.sm,
              leading: const Icon(LucideIcons.refreshCw, size: 14),
              onPressed: () => _load(reset: true),
              child: const Text('Actualizar'),
            ),
          ],
        ),
        AppDimensions.gap16,
        PaymentSectionCard(
          title: 'Citas desincronizadas (${_mismatched.length})',
          icon: LucideIcons.alertTriangle,
          subtitle:
              'Pagos cuyo estado no coincide con el de la cita asociada. '
              'Conciliar nunca genera un nuevo cobro.',
          child: _mismatched.isEmpty
              ? Text('Sin citas desincronizadas.', style: muted)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final m in _mismatched)
                      Container(
                        margin: const EdgeInsets.only(
                          bottom: AppDimensions.space8,
                        ),
                        padding: const EdgeInsets.all(AppDimensions.space12),
                        decoration: BoxDecoration(
                          border: Border.all(color: colors.border),
                          borderRadius: AppDimensions.borderRadiusMd,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Pago ${m.paymentId}',
                                    style: AppTypography.labelMedium(context),
                                  ),
                                  Text(
                                    'Cita ${m.appointmentId}',
                                    style: muted,
                                  ),
                                  AppDimensions.gap8,
                                  Wrap(
                                    spacing: AppDimensions.space8,
                                    runSpacing: AppDimensions.space4,
                                    children: [
                                      PaymentStatusBadge(m.paymentStatus),
                                      AppointmentStatusBadge(
                                        m.appointmentStatus,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            if (widget.canRefund) ...[
                              AppDimensions.hGap8,
                              ShadButton.outline(
                                size: ShadButtonSize.sm,
                                onPressed: () => _reconcile(
                                  m.paymentId,
                                  appointmentId: m.appointmentId,
                                ),
                                child: const Text('Conciliar'),
                              ),
                            ],
                          ],
                        ),
                      ),
                  ],
                ),
        ),
        AppDimensions.gap16,
        PaymentSectionCard(
          title: 'Pagos pendientes (${_pendingPayments.length})',
          icon: LucideIcons.clock,
          subtitle: 'Pagos creados o en espera de confirmación del proveedor.',
          child: _pendingPayments.isEmpty
              ? Text('Sin pagos pendientes.', style: muted)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final p in _pendingPayments)
                      PaymentSummaryTile(
                        payment: p,
                        onTap: () => _openDetail(p),
                        trailing: widget.canRefund
                            ? ShadButton.outline(
                                size: ShadButtonSize.sm,
                                onPressed: () => _reconcile(
                                  p.paymentId,
                                  appointmentId: p.appointmentId,
                                ),
                                child: const Text('Conciliar'),
                              )
                            : null,
                      ),
                  ],
                ),
        ),
        AppDimensions.gap16,
        PaymentSectionCard(
          title: 'Webhooks pendientes (${_pendingWebhooks.length})',
          icon: LucideIcons.webhook,
          subtitle:
              'Eventos firmados recibidos del proveedor que aún no concluyen su procesamiento.',
          child: _pendingWebhooks.isEmpty
              ? Text('Sin webhooks pendientes.', style: muted)
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final w in _pendingWebhooks)
                      Container(
                        margin: const EdgeInsets.only(
                          bottom: AppDimensions.space8,
                        ),
                        padding: const EdgeInsets.all(AppDimensions.space12),
                        decoration: BoxDecoration(
                          border: Border.all(color: colors.border),
                          borderRadius: AppDimensions.borderRadiusMd,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${w.provider.toUpperCase()} · ${w.providerEventId}',
                                    style: AppTypography.labelMedium(context),
                                  ),
                                ),
                                StatusBadge(
                                  label: w.status,
                                  type: StatusType.warning,
                                  showDot: false,
                                ),
                              ],
                            ),
                            AppDimensions.gap4,
                            Text(
                              'Recibido: ${formatPaymentTimestamp(w.receivedAt)}',
                              style: muted,
                            ),
                            if ((w.error ?? '').isNotEmpty) ...[
                              AppDimensions.gap4,
                              Text(
                                w.error!,
                                style: muted.copyWith(color: colors.error),
                              ),
                            ],
                          ],
                        ),
                      ),
                  ],
                ),
        ),
        if (_nextToken != null) ...[
          AppDimensions.gap12,
          Align(
            alignment: Alignment.center,
            child: ShadButton.outline(
              size: ShadButtonSize.sm,
              onPressed: _loadingMore ? null : () => _load(reset: false),
              child: Text(_loadingMore ? 'Cargando…' : 'Cargar más'),
            ),
          ),
        ],
      ],
    );
  }
}

// ═══════════════════════ Tab 3: Configuración de cobros ═══════════════════════

class _PaymentSettingsTab extends StatefulWidget {
  const _PaymentSettingsTab({
    super.key,
    required this.org,
    required this.canManage,
    required this.autoRefresh,
  });

  final String org;
  final bool canManage;
  final bool autoRefresh;

  @override
  State<_PaymentSettingsTab> createState() => _PaymentSettingsTabState();
}

class _PaymentSettingsTabState extends State<_PaymentSettingsTab> {
  final _repo = serviceLocator<PaymentsRepository>();
  PaymentSettings? _settings;
  String? _error;
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await _load();
    if (widget.autoRefresh &&
        widget.canManage &&
        mounted &&
        (_settings?.isConfigured ?? false)) {
      await _refreshFromProvider();
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final result = await _repo.getPaymentSettings(widget.org);
    if (!mounted) return;
    setState(() {
      _loading = false;
      switch (result) {
        case Success(value: final s):
          _settings = s;
        case FailureResult(failure: final f):
          _error = f.message;
      }
    });
  }

  Future<void> _startOnboarding() async {
    if (_busy) return;
    setState(() => _busy = true);
    final result = await _repo.startOnboarding(
      widget.org,
      returnUrl: buildWebReturnUrl('/pagos?tab=configuracion&refresh=1'),
      refreshUrl: buildWebReturnUrl('/pagos?tab=configuracion&refresh=1'),
    );
    if (!mounted) return;
    setState(() => _busy = false);

    switch (result) {
      case Success(value: final res):
        if (res.onboardingUrl.isNotEmpty) {
          final uri = Uri.tryParse(res.onboardingUrl);
          if (uri != null &&
              (uri.scheme == 'http' || uri.scheme == 'https')) {
            final launched = await launchUrl(
              uri,
              mode: LaunchMode.externalApplication,
              webOnlyWindowName: '_blank',
            );
            if (!launched && mounted) {
              toast(
                context,
                'No se pudo abrir el enlace de configuración.',
                error: true,
              );
            }
          }
        }
        if (mounted) {
          toast(
            context,
            res.chargesEnabled
                ? 'Cuenta de cobros habilitada.'
                : 'Completa el registro en el proveedor y luego actualiza el estado.',
          );
          await _load();
        }
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
  }

  Future<void> _refreshFromProvider() async {
    if (_busy) return;
    setState(() => _busy = true);
    final result = await _repo.refreshPaymentSettings(widget.org);
    if (!mounted) return;
    setState(() => _busy = false);

    switch (result) {
      case Success(value: final s):
        setState(() => _settings = s);
        toast(context, 'Estado de la cuenta de cobros actualizado.');
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(
      context,
    ).copyWith(color: colors.textMuted);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppAlertBanner.info(
          'Cobros directos a tu organización (sin custodia ni CFDI): los pagos de '
          'los pacientes ingresan directamente a la cuenta conectada de esta '
          'organización médica. MEDI OPS no custodia fondos, no retiene comisiones '
          'ni emite comprobantes fiscales (CFDI); la facturación corresponde '
          'exclusivamente a la organización.',
        ),
        AppDimensions.gap16,
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(AppDimensions.space24),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (_error != null)
          Text(_error!, style: muted.copyWith(color: colors.error))
        else if (_settings != null) ...[
          PaymentSectionCard(
            title: 'Cuenta de cobros',
            icon: LucideIcons.landmark,
            action: PaymentSettingsStatusBadge(_settings!.status),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _SettingRow(
                  'Proveedor',
                  _settings!.provider.toUpperCase(),
                ),
                _SettingRow(
                  'Cuenta conectada',
                  _settings!.providerAccountId ?? 'Sin vincular',
                ),
                _SettingRow(
                  'Cobros habilitados',
                  _settings!.chargesEnabled ? 'Sí' : 'No',
                ),
                _SettingRow(
                  'Datos enviados',
                  _settings!.detailsSubmitted ? 'Sí' : 'Pendiente',
                ),
                if (_settings!.updatedAt != null)
                  _SettingRow(
                    'Última sincronización',
                    formatPaymentTimestamp(_settings!.updatedAt),
                  ),
                if (widget.canManage) ...[
                  AppDimensions.gap16,
                  Wrap(
                    spacing: AppDimensions.space8,
                    runSpacing: AppDimensions.space8,
                    children: [
                      ShadButton(
                        size: ShadButtonSize.sm,
                        leading: const Icon(LucideIcons.externalLink, size: 14),
                        onPressed: _busy ? null : _startOnboarding,
                        child: Text(
                          _settings!.status == 'NOT_CONFIGURED'
                              ? 'Configurar cobros'
                              : _settings!.isActive
                              ? 'Gestionar cuenta conectada'
                              : 'Continuar configuración',
                        ),
                      ),
                      if (_settings!.isConfigured)
                        ShadButton.outline(
                          size: ShadButtonSize.sm,
                          leading: const Icon(LucideIcons.refreshCw, size: 14),
                          onPressed: _busy ? null : _refreshFromProvider,
                          child: const Text('Actualizar estado'),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          AppDimensions.gap16,
          PaymentSectionCard(
            title: 'Funciones habilitadas (HU-061)',
            icon: _settings!.isActive
                ? LucideIcons.circleCheck
                : LucideIcons.lock,
            child: Text(
              _settings!.isActive
                  ? 'Los servicios marcados con «Exige pago» pueden generar cobros '
                        'electrónicos y las citas se confirman automáticamente en cuanto '
                        'el webhook del proveedor aprueba el pago.'
                  : 'Mientras la cuenta no tenga cobros habilitados, las citas de '
                        'servicios con pago permanecerán pendientes y no podrán iniciar '
                        'el checkout electrónico.',
              style: muted,
            ),
          ),
        ],
      ],
    );
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppDimensions.space8),
      child: Row(
        children: [
          SizedBox(
            width: 170,
            child: Text(
              label,
              style: AppTypography.bodySmall(
                context,
              ).copyWith(color: colors.textMuted),
            ),
          ),
          Expanded(
            child: Text(value, style: AppTypography.labelMedium(context)),
          ),
        ],
      ),
    );
  }
}
