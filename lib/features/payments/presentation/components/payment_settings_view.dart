import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../scheduling/domain/scheduling_models.dart';
import '../../../scheduling/infrastructure/scheduling_repository.dart';
import '../../../scheduling/presentation/components/service_sheet.dart'
    show servicePrice, serviceSummary;
import '../../domain/payments_models.dart';
import '../../infrastructure/payments_repository.dart';
import 'payment_widgets.dart' show buildWebReturnUrl;

const _months = [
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
];

/// «Hoy a las 08:30», «Ayer a las 18:05», «27 nov 2026, 08:30».
String paymentCheckedAt(DateTime d, DateTime now) {
  final local = d.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  final time = '${two(local.hour)}:${two(local.minute)}';
  final day = DateTime(local.year, local.month, local.day);
  final today = DateTime(now.year, now.month, now.day);
  final diff = today.difference(day).inDays;
  if (diff == 0) return 'Hoy a las $time';
  if (diff == 1) return 'Ayer a las $time';
  return '${local.day} ${_months[local.month - 1]} ${local.year}, $time';
}

/// El estado de la cuenta de cobros en una frase.
enum PaymentAccountState { active, pending, none }

PaymentAccountState paymentAccountState(PaymentSettings s) => s.isActive
    ? PaymentAccountState.active
    : s.isConfigured
    ? PaymentAccountState.pending
    : PaymentAccountState.none;

/// Pestaña «Configuración» de Pagos: el estado de la cuenta de cobros con su siguiente
/// paso, los datos de la cuenta, qué servicios se cobran al agendar y la nota legal
/// (AP-108, AP-109, HU-054, HU-061).
class PaymentSettingsView extends StatefulWidget {
  const PaymentSettingsView({
    super.key,
    required this.org,
    required this.canManage,
    this.autoRefresh = false,
    this.now,
  });

  final String org;

  /// `payments.settings.manage`: conectar, continuar y actualizar.
  final bool canManage;

  /// Al volver de Stripe (`?refresh=1`) se pide el estado al proveedor.
  final bool autoRefresh;

  /// Para pruebas.
  final DateTime? now;

  @override
  State<PaymentSettingsView> createState() => _PaymentSettingsViewState();
}

class _PaymentSettingsViewState extends State<PaymentSettingsView> {
  final _repo = serviceLocator<PaymentsRepository>();
  PaymentSettings? _settings;
  List<Service>? _charged;
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await Future.wait([_load(), _loadServices()]);
    if (widget.autoRefresh && widget.canManage && mounted && (_settings?.isConfigured ?? false)) {
      await _refresh();
    }
  }

  Future<void> _load() async {
    final result = await _repo.getPaymentSettings(widget.org);
    if (!mounted) return;
    setState(() {
      switch (result) {
        case Success(value: final s):
          _settings = s;
          _error = null;
        case FailureResult(failure: final f):
          _error = f.message;
      }
    });
  }

  Future<void> _loadServices() async {
    final result = await serviceLocator<SchedulingRepository>().catalog(widget.org);
    if (!mounted) return;
    if (result case Success(value: final c)) {
      setState(() => _charged = c.services.where((s) => s.active && s.requiresPayment).toList());
    }
  }

  Future<void> _onboard() async {
    if (_busy) return;
    setState(() => _busy = true);
    final back = buildWebReturnUrl('/pagos?tab=configuracion&refresh=1');
    final result = await _repo.startOnboarding(widget.org, returnUrl: back, refreshUrl: back);
    if (!mounted) return;
    setState(() => _busy = false);
    switch (result) {
      case Success(value: final res):
        final uri = Uri.tryParse(res.onboardingUrl);
        if (uri != null && (uri.scheme == 'http' || uri.scheme == 'https')) {
          final opened = await launchUrl(
            uri,
            mode: LaunchMode.externalApplication,
            webOnlyWindowName: '_blank',
          );
          if (!mounted) return;
          if (!opened) {
            _fail('No pudimos abrir Stripe', 'Inténtalo de nuevo en un momento.');
            return;
          }
        }
        showUiToast(
          context,
          res.chargesEnabled ? 'Ya puedes cobrar en línea' : 'Te llevamos a Stripe',
          subtitle: res.chargesEnabled
              ? null
              : 'Al terminar, vuelve aquí y toca «Actualizar estado».',
          icon: res.chargesEnabled ? Icons.check_rounded : Icons.open_in_new_rounded,
        );
        await _load();
      case FailureResult(failure: final f):
        _fail('No pudimos abrir Stripe', f.message);
    }
  }

  Future<void> _refresh() async {
    if (_busy) return;
    setState(() => _busy = true);
    final result = await _repo.refreshPaymentSettings(widget.org);
    if (!mounted) return;
    setState(() => _busy = false);
    switch (result) {
      case Success(value: final s):
        setState(() => _settings = s);
        showUiToast(context, switch (paymentAccountState(s)) {
          PaymentAccountState.active => 'Puedes cobrar en línea',
          PaymentAccountState.pending => 'Aún falta terminar el registro',
          PaymentAccountState.none => 'Aún no conectas una cuenta',
        }, subtitle: 'Revisamos el estado con Stripe.');
      case FailureResult(failure: final f):
        _fail('No pudimos revisar la cuenta', f.message);
    }
  }

  void _fail(String title, String message) => showUiToast(
    context,
    title,
    subtitle: message,
    icon: Icons.error_outline_rounded,
    tone: UiTone.error,
  );

  @override
  Widget build(BuildContext context) {
    final settings = _settings;
    if (settings == null && _error != null) {
      return UiEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No pudimos leer tu cuenta de cobros',
        body: _error,
        action: UiButton(
          label: 'Reintentar',
          variant: UiButtonVariant.secondary,
          onPressed: () {
            setState(() => _error = null);
            _load();
          },
        ),
      );
    }
    if (settings == null) {
      return const Column(
        children: [
          SizedBox(height: 170, child: UiShimmer(radius: 20)),
          SizedBox(height: 24),
          SizedBox(height: 240, child: UiShimmer(radius: 20)),
        ],
      );
    }
    final state = paymentAccountState(settings);
    final status = _StatusCard(
      state: state,
      busy: _busy,
      onConnect: widget.canManage ? _onboard : null,
      onRefresh: widget.canManage && settings.isConfigured ? _refresh : null,
    );
    final account = settings.isConfigured ? _account(settings, state) : null;
    final services = _charged == null ? null : _services(state);
    final legal = _legal();
    if (context.uiWide) {
      return ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1100),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  status,
                  if (account != null) ...[const SizedBox(height: 24), account],
                ],
              ),
            ),
            const SizedBox(width: 24),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (services != null) ...[services, const SizedBox(height: 24)],
                  legal,
                ],
              ),
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        status,
        if (account != null) ...[const SizedBox(height: 24), account],
        if (services != null) ...[const SizedBox(height: 24), services],
        const SizedBox(height: 24),
        legal,
      ],
    );
  }

  Widget _account(PaymentSettings s, PaymentAccountState state) {
    final active = state == PaymentAccountState.active;
    final provider = s.provider.isEmpty
        ? 'Stripe'
        : '${s.provider[0].toUpperCase()}${s.provider.substring(1)}';
    return UiSection(
      title: 'La cuenta',
      bare: true,
      child: UiItemList(
        children: [
          _Row('Proveedor', provider),
          if (s.providerAccountId != null) _Row('Cuenta', s.providerAccountId!, mono: true),
          _Row(
            'Datos de la clínica',
            s.detailsSubmitted ? 'Enviados' : 'Faltan datos',
            muted: !s.detailsSubmitted,
          ),
          _Row('Cobros', s.chargesEnabled ? 'Habilitados' : 'Aún no', muted: !active),
          if (s.updatedAt != null)
            _Row('Revisado', paymentCheckedAt(s.updatedAt!, widget.now ?? DateTime.now())),
        ],
      ),
    );
  }

  Widget _services(PaymentAccountState state) {
    final ui = context.ui;
    final charged = _charged!;
    return UiSection(
      title: 'Qué se cobra al agendar',
      bare: true,
      action: UiButton(
        label: 'Servicios',
        variant: UiButtonVariant.text,
        size: UiButtonSize.sm,
        onPressed: () => context.push('/agenda/servicios'),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (charged.isEmpty)
            UiCard(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Ningún servicio se cobra al agendar todavía. Lo activas al editar cada servicio.',
                style: ui.text.body.copyWith(color: uiBodyText(ui.colors)),
              ),
            )
          else
            UiItemList(
              children: [
                for (final s in charged)
                  UiListItem(
                    title: s.name,
                    detail: serviceSummary(s),
                    trailing: s.price == null
                        ? null
                        : Text(servicePrice(s.price!), style: ui.text.item.copyWith(fontSize: 15)),
                  ),
              ],
            ),
          if (charged.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              state == PaymentAccountState.active
                  ? 'Los demás servicios se pagan en la clínica, como hasta ahora.'
                  : 'Hasta que puedas cobrar, estas citas quedan pendientes de pago.',
              style: ui.text.meta,
            ),
          ],
        ],
      ),
    );
  }

  Widget _legal() {
    final ui = context.ui;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(Icons.info_outline_rounded, size: 16, color: ui.colors.textSecondary),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            'El dinero va directo a la cuenta de la clínica: MediOps no lo guarda ni cobra '
            'comisión. Las facturas (CFDI) las emite la clínica.',
            style: ui.text.meta,
          ),
        ),
      ],
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.state,
    required this.busy,
    required this.onConnect,
    required this.onRefresh,
  });

  final PaymentAccountState state;
  final bool busy;
  final VoidCallback? onConnect;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final (icon, tone, title, body) = switch (state) {
      PaymentAccountState.active => (
        Icons.check_circle_outline_rounded,
        UiTone.success,
        'Puedes cobrar en línea',
        'Los pacientes pagan al agendar y el dinero llega a la cuenta de Stripe de la clínica.',
      ),
      PaymentAccountState.pending => (
        Icons.schedule_rounded,
        UiTone.warning,
        'Falta terminar el registro',
        'Stripe todavía necesita datos de la clínica para habilitar los cobros. Sigue donde '
            'lo dejaste.',
      ),
      PaymentAccountState.none => (
        Icons.credit_card_rounded,
        UiTone.neutral,
        'Aún no cobras en línea',
        'Conecta una cuenta de Stripe para que los pacientes paguen al agendar. Ten a la mano '
            'los datos fiscales y la cuenta bancaria de la clínica.',
      ),
    };
    final connect = onConnect == null
        ? null
        : switch (state) {
            PaymentAccountState.active => UiButton(
              label: 'Abrir Stripe',
              icon: Icons.open_in_new_rounded,
              variant: UiButtonVariant.secondary,
              size: UiButtonSize.sm,
              onPressed: busy ? null : onConnect,
            ),
            PaymentAccountState.pending => UiButton(
              label: 'Continuar en Stripe',
              icon: Icons.open_in_new_rounded,
              size: UiButtonSize.sm,
              loading: busy,
              onPressed: busy ? null : onConnect,
            ),
            PaymentAccountState.none => UiButton(
              label: 'Conectar con Stripe',
              icon: Icons.open_in_new_rounded,
              size: UiButtonSize.sm,
              loading: busy,
              onPressed: busy ? null : onConnect,
            ),
          };
    final refresh = onRefresh == null
        ? null
        : UiButton(
            label: 'Actualizar estado',
            icon: Icons.refresh_rounded,
            variant: UiButtonVariant.text,
            size: UiButtonSize.sm,
            onPressed: busy ? null : onRefresh,
          );
    return UiCard(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              UiIconBox(icon: icon, tone: tone, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: ui.text.item.copyWith(fontSize: 16.5)),
                    const SizedBox(height: 4),
                    Text(body, style: ui.text.body.copyWith(color: uiBodyText(ui.colors))),
                  ],
                ),
              ),
            ],
          ),
          if (connect != null || refresh != null) ...[
            const SizedBox(height: 16),
            Wrap(spacing: 8, runSpacing: 8, children: [?connect, ?refresh]),
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value, {this.mono = false, this.muted = false});

  final String label;
  final String value;
  final bool mono;
  final bool muted;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    return Semantics(
      label: '$label: $value',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: ui.text.support),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                value,
                textAlign: TextAlign.right,
                style: ui.text.body.copyWith(
                  fontWeight: FontWeight.w600,
                  color: muted ? c.textSecondary : c.text,
                  fontFamily: mono ? 'monospace' : null,
                  fontSize: mono ? 13 : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
