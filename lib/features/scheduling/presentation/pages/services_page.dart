import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../patients/presentation/components/patient_dialogs.dart' show activeOrganizationId;
import '../../../payments/domain/payments_models.dart';
import '../../../payments/infrastructure/payments_repository.dart';
import '../../domain/scheduling_models.dart';
import '../../infrastructure/scheduling_repository.dart';
import '../components/service_sheet.dart';

/// Servicios de la clínica y cómo se confirman sus citas (AP-71, AP-147).
///
/// Lo configura quien gobierna la clínica. Apagar un servicio o cambiar la confirmación
/// no toca las citas ya agendadas.
class ServicesPage extends StatefulWidget {
  const ServicesPage({super.key, this.organizationId, this.canSeePayments});

  /// Para pruebas; si no, la clínica activa.
  final String? organizationId;

  /// Para pruebas; si no, según las capacidades de la membresía.
  final bool? canSeePayments;

  @override
  State<ServicesPage> createState() => _ServicesPageState();
}

const confirmationOptions = [
  ('AUTOMATICA', 'Se confirman solas', 'La cita queda confirmada en cuanto se agenda.'),
  (
    'MANUAL',
    'Las confirma el equipo',
    'Quedan por confirmar hasta que recepción o medicina las confirmen.',
  ),
];

class _ServicesPageState extends State<ServicesPage> {
  final _repo = serviceLocator<SchedulingRepository>();
  String? _org;
  SchedulingCatalog? _catalog;
  String? _error;

  /// Si la clínica ya puede cobrar en línea; null si no se sabe.
  bool? _paymentsReady;
  String? _policy;

  /// La confirmación vigente en el servidor.
  String? _savedPolicy;
  bool _savingPolicy = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _org = widget.organizationId ?? activeOrganizationId(context);
      if (_org == null) return;
      _load();
      if (widget.canSeePayments ?? _paymentCaps()) _loadPayments();
    });
  }

  bool _paymentCaps() {
    final auth = context.read<AuthCubit>().state;
    if (auth is! Authenticated) return false;
    final m = auth.profile.memberships
        .where((m) => m.organizationId == _org && m.status == 'ACTIVE')
        .firstOrNull;
    final caps = m?.effectiveCapabilities ?? const <String>[];
    return caps.contains(PaymentCaps.read) || caps.contains(PaymentCaps.settingsManage);
  }

  Future<void> _load() async {
    final result = await _repo.catalog(_org!);
    if (!mounted) return;
    setState(() {
      switch (result) {
        case Success(value: final c):
          _catalog = c;
          _error = null;
          if (_policy == null || _policy == _savedPolicy) _policy = c.confirmation;
          _savedPolicy = c.confirmation;
        case FailureResult(failure: final f):
          _error = f.message;
      }
    });
  }

  Future<void> _loadPayments() async {
    final result = await serviceLocator<PaymentsRepository>().getPaymentSettings(_org!);
    if (!mounted) return;
    if (result case Success(value: final s)) setState(() => _paymentsReady = s.isActive);
  }

  void _back() => context.canPop() ? context.pop() : context.go('/agenda');

  /// Quien administra la clínica sin operar agendas (la dueña) entra aquí desde el menú:
  /// la pantalla es de primer nivel y no regresa a una agenda que no tiene.
  /// Con [ServicesPage.organizationId] dado (pruebas) se toma como parte de la agenda.
  bool _operatesAgenda(BuildContext context) {
    if (widget.organizationId != null) return true;
    final auth = context.read<AuthCubit>().state;
    if (auth is! Authenticated) return true;
    final org = _org ?? activeOrganizationId(context);
    final m = auth.profile.memberships
        .where((m) => m.organizationId == org && m.status == 'ACTIVE')
        .firstOrNull;
    if (m == null) return true;
    return m.operationalRole == 'DOCTOR' || m.effectiveCapabilities.contains(SchedulingCaps.manage);
  }

  Future<void> _savePolicy() async {
    final value = _policy!;
    setState(() => _savingPolicy = true);
    final result = await _repo.setPolicy(_org!, value);
    if (!mounted) return;
    setState(() => _savingPolicy = false);
    switch (result) {
      case Success():
        setState(() => _savedPolicy = value);
        showUiToast(
          context,
          value == 'MANUAL'
              ? 'Las citas nuevas esperarán a que el equipo las confirme'
              : 'Las citas nuevas se confirmarán solas',
        );
      case FailureResult(failure: final f):
        showUiToast(
          context,
          'No se guardó la confirmación',
          subtitle: f.message,
          icon: Icons.error_outline_rounded,
          tone: UiTone.error,
        );
    }
  }

  Future<void> _edit([Service? current]) async {
    final saved = await showUiSheet<ServiceSaved>(
      context: context,
      isScrollControlled: true,
      desktopPlacement: UiSheetPlacement.side,
      builder: (_) => ServiceSheet(
        current: current,
        paymentsReady: _paymentsReady,
        save: (input) async {
          final result = await _repo.saveService(
            _org!,
            serviceId: current?.serviceId,
            name: input.name,
            durationMin: input.duration,
            modalities: input.modalities,
            active: input.active,
            requiresPayment: input.requiresPayment,
            price: input.price,
          );
          return switch (result) {
            Success() => null,
            FailureResult(failure: final f) => f.message,
          };
        },
      ),
    );
    if (saved == null || !mounted) return;
    if (current == null) {
      showUiToast(context, 'Agregaste «${saved.name}»');
    } else if (current.active && !saved.active) {
      showUiToast(context, '«${saved.name}» ya no se ofrece', subtitle: 'Sus citas se conservan.');
    } else {
      showUiToast(context, 'Guardaste «${saved.name}»');
    }
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final wide = context.uiWide;
    final catalog = _catalog;
    final empty = catalog != null && catalog.services.isEmpty;
    const subtitle = 'Lo que ofreces al agendar y cómo se confirman las citas.';
    final add = catalog == null || empty
        ? null
        : UiButton(
            label: 'Nuevo servicio',
            icon: Icons.add_rounded,
            size: wide ? UiButtonSize.md : UiButtonSize.sm,
            onPressed: () => _edit(),
          );
    final Widget header = _operatesAgenda(context)
        ? UiSubpageHeader(
            title: 'Servicios',
            subtitle: subtitle,
            backLabel: 'Agenda',
            onBack: _back,
            titleAction: add,
          )
        : UiScreenHeader(title: 'Servicios', subtitle: subtitle, actions: [?add]);
    final Widget body;
    if (catalog == null && _error != null) {
      body = UiEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No pudimos abrir tus servicios',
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
    } else if (catalog == null) {
      body = const Column(
        children: [
          SizedBox(height: 220, child: UiShimmer(radius: 20)),
          SizedBox(height: 28),
          SizedBox(height: 180, child: UiShimmer(radius: 20)),
        ],
      );
    } else {
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UiSection(
            title: empty ? 'Servicios' : 'Servicios · ${catalog.services.length}',
            bare: true,
            child: empty ? _Empty(onAdd: () => _edit()) : _list(catalog),
          ),
          const SizedBox(height: 28),
          _confirmation(),
        ],
      );
    }
    return ListView(
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom + 24),
      children: [
        header,
        Padding(
          padding: EdgeInsets.symmetric(horizontal: context.uiPagePad),
          child: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 860), child: body),
          ),
        ),
      ],
    );
  }

  Widget _list(SchedulingCatalog catalog) {
    final charging = catalog.services
        .where((s) => s.active && s.requiresPayment)
        .map((s) => '«${s.name}»')
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_paymentsReady == false && charging.isNotEmpty) ...[
          UiNotice(
            tone: UiTone.warning,
            icon: Icons.credit_card_rounded,
            title: 'Aún no cobras en línea',
            body:
                'Las citas de ${_join(charging)} quedan pendientes de pago hasta que conectes '
                'tu cuenta.',
            action: UiButton(
              label: 'Conectar cobros',
              icon: Icons.arrow_forward_rounded,
              variant: UiButtonVariant.text,
              size: UiButtonSize.sm,
              onPressed: () => context.push('/pagos?tab=configuracion'),
            ),
          ),
          const SizedBox(height: 12),
        ],
        UiItemList(
          children: [
            for (final s in catalog.services)
              Opacity(
                opacity: s.active ? 1 : 0.62,
                child: UiListItem(
                  leading: UiIconBox(
                    icon: s.modalities.length == 1 && s.modalities.first == 'VIDEOCONSULTA'
                        ? Icons.videocam_outlined
                        : Icons.medical_services_outlined,
                    tone: s.active ? UiTone.brand : UiTone.neutral,
                  ),
                  title: s.name,
                  detail: serviceSummary(s),
                  trailing: !s.active
                      ? const UiStatusChip('No se ofrece')
                      : s.requiresPayment && s.price != null
                      ? UiStatusChip('Se cobra · ${servicePrice(s.price!)}', tone: UiTone.brand)
                      : null,
                  chevron: true,
                  onTap: () => _edit(s),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _confirmation() {
    final ui = context.ui;
    final saved = _savedPolicy;
    return UiSection(
      title: 'Confirmación de citas',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (id, title, help) in confirmationOptions)
              UiRadioRow(
                title: title,
                help: help,
                selected: _policy == id,
                divider: id != confirmationOptions.first.$1,
                onTap: _savingPolicy ? null : () => setState(() => _policy = id),
              ),
            const SizedBox(height: 4),
            Text(
              'Las que se cobran al agendar se confirman al aprobarse el pago.',
              style: ui.text.meta,
            ),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: UiButton(
                label: 'Guardar',
                size: UiButtonSize.sm,
                loading: _savingPolicy,
                reason: _policy == saved ? 'Sin cambios' : null,
                onPressed: _policy != saved && !_savingPolicy ? _savePolicy : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// ««A»», ««A» y «B»», ««A», «B» y «C»».
String _join(List<String> items) => items.length == 1
    ? items.first
    : '${items.sublist(0, items.length - 1).join(', ')} y ${items.last}';

class _Empty extends StatelessWidget {
  const _Empty({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return UiCard(
      padding: EdgeInsets.all(context.uiWide ? 24 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const UiIconBox(icon: Icons.medical_services_outlined, size: 44),
          const SizedBox(height: 12),
          Text('Aún no tienes servicios', style: ui.text.item.copyWith(fontSize: 16)),
          const SizedBox(height: 4),
          Text(
            'Al pedir cita, el paciente elige un servicio: agrega al menos uno para abrir tu '
            'agenda.',
            style: ui.text.body.copyWith(color: uiBodyText(ui.colors)),
          ),
          const SizedBox(height: 8),
          Text('Por ejemplo: Consulta general, 30 min, presencial.', style: ui.text.meta),
          const SizedBox(height: 16),
          UiButton(label: 'Agregar el primero', icon: Icons.add_rounded, onPressed: onAdd),
        ],
      ),
    );
  }
}
