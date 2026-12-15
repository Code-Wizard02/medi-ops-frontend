import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../organizations/presentation/cubits/organizations_cubit.dart';
import '../../../organizations/presentation/cubits/organizations_state.dart';
import '../../../patients/presentation/components/patient_dialogs.dart' show activeOrganizationId;
import '../../domain/panic_models.dart';
import '../../infrastructure/panic_repository.dart';
import '../components/panic_widgets.dart';

const _refresh = Duration(seconds: 20);

/// Lo que se le pasa a la subpantalla de una alerta: cómo se veía en la bandeja y, si
/// alguien se adelantó, cómo quedó.
class PanicAlertArgs {
  const PanicAlertArgs(this.alert, {this.conflict});

  final PanicAlert alert;
  final PanicAlert? conflict;
}

/// Bandeja de alertas de pánico del tenant (HU-042, AP-95, AP-96).
///
/// Sólo la ve quien tiene `panicAlerts.manage`; el servidor lo vuelve a comprobar. Se
/// actualiza sola cada 20 segundos. «Sin atender» primero; quien se encarga deja la alerta
/// «En atención» y la cierra diciendo qué se hizo. En ventana ancha el detalle va a la
/// derecha; en el teléfono, en su propia pantalla.
class PanicInboxPage extends StatelessWidget {
  const PanicInboxPage({super.key, this.repository});

  final PanicRepository? repository;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<OrganizationsCubit, OrganizationsState>(
      builder: (context, _) {
        final org = activeOrganizationId(context);
        if (org == null) return const Center(child: CircularProgressIndicator());
        return _Inbox(
          key: ValueKey(org),
          org: org,
          isAdmin: _isAdmin(context, org),
          repo: repository ?? serviceLocator<PanicRepository>(),
        );
      },
    );
  }

  bool _isAdmin(BuildContext context, String org) {
    final auth = context.watch<AuthCubit>().state;
    if (auth is! Authenticated) return false;
    final m = auth.profile.memberships
        .where((m) => m.organizationId == org && m.status == 'ACTIVE')
        .firstOrNull;
    return m?.effectiveCapabilities.contains('org.admin') ?? false;
  }
}

class _Inbox extends StatefulWidget {
  const _Inbox({super.key, required this.org, required this.isAdmin, required this.repo});

  final String org;
  final bool isAdmin;
  final PanicRepository repo;

  @override
  State<_Inbox> createState() => _InboxState();
}

class _InboxState extends State<_Inbox> {
  late final _actions = PanicActions(widget.repo, widget.org);
  List<PanicAlert> _alerts = const [];
  String? _error;
  bool _loading = true;
  bool _loaded = false;
  DateTime? _updatedAt;
  Timer? _timer;
  String? _selected;
  PanicAlert? _conflict;
  String? _busy;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(_refresh, (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final result = await widget.repo.inbox(widget.org);
    if (!mounted) return;
    setState(() {
      _loading = false;
      switch (result) {
        case Success(value: final page):
          _alerts = page.items;
          _error = null;
          _loaded = true;
          _updatedAt = DateTime.now();
        case FailureResult(failure: final f):
          _error = f.message;
      }
    });
  }

  Future<void> _reload() async {
    setState(() => _loading = true);
    await _load();
  }

  void _open(PanicAlert a, {PanicAlert? conflict}) {
    if (context.uiWide) {
      setState(() {
        _selected = a.alertId;
        _conflict = conflict;
      });
      return;
    }
    context.push<bool>('/alertas/${a.alertId}', extra: PanicAlertArgs(a, conflict: conflict)).then((
      _,
    ) {
      if (mounted) _load();
    });
  }

  Future<void> _run(PanicAlert a, Future<PanicActionResult?> Function(VoidCallback) action) async {
    final result = await action(() => setState(() => _busy = a.alertId));
    if (!mounted) return;
    setState(() => _busy = null);
    if (result == null) return;
    await _load();
    if (!mounted) return;
    final conflict = result.conflict;
    if (conflict != null) {
      _open(a, conflict: conflict);
    } else if (context.uiWide) {
      setState(() => _conflict = null);
    }
  }

  void _acknowledge(PanicAlert a) =>
      _run(a, (busy) => _actions.acknowledge(context, a, onBusy: busy));

  void _close(PanicAlert a) => _run(a, (busy) => _actions.close(context, a, onBusy: busy));

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final wide = context.uiWide;
    final pad = context.uiPagePad;
    final now = DateTime.now();
    final open = _alerts.where((a) => a.isOpen).toList();
    final attending = _alerts.where((a) => a.status == 'ACKNOWLEDGED').toList();
    final selected = _alerts.where((a) => a.alertId == _selected).firstOrNull ?? _conflict;

    final subtitle = [
      if (_loaded) open.isEmpty ? 'Nada sin atender' : '${open.length} sin atender',
      if (_updatedAt != null) 'se actualiza sola, ${panicClock(_updatedAt)}',
    ].join(' · ');

    final header = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Alertas de pánico', style: ui.text.screen.copyWith(fontSize: wide ? 28 : 24)),
              if (subtitle.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(subtitle, style: ui.text.support),
              ],
            ],
          ),
        ),
        if (wide)
          UiButton(
            label: 'Actualizar',
            icon: Icons.refresh_rounded,
            variant: UiButtonVariant.secondary,
            size: UiButtonSize.sm,
            loading: _loading && _loaded,
            onPressed: _loading ? null : _reload,
          ),
      ],
    );

    Widget section(String title, List<PanicAlert> items) => UiSection(
      title: '$title · ${items.length}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, a) in items.indexed) ...[
            if (i > 0) Container(height: 1, color: uiSubtleBorder(ui.colors)),
            PanicAlertRow(
              alert: a,
              now: now,
              selected: wide && a.alertId == _selected,
              inlineActions: !wide,
              onTap: () => _open(a),
              onAcknowledge: _busy == null ? () => _acknowledge(a) : null,
              onCall: () => callPanicPhone(context, a.contactPhone ?? ''),
            ),
          ],
        ],
      ),
    );

    final List<Widget> body;
    if (!_loaded && _loading) {
      body = const [
        Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    } else if (!_loaded) {
      body = [
        UiEmptyState(
          icon: Icons.wifi_off_rounded,
          title: 'No pudimos abrir la bandeja',
          body: _error ?? 'Revisa tu conexión e inténtalo de nuevo.',
          action: UiButton(
            label: 'Reintentar',
            icon: Icons.refresh_rounded,
            variant: UiButtonVariant.secondary,
            onPressed: _reload,
          ),
        ),
      ];
    } else {
      body = [
        if (_error != null) ...[
          UiNotice(
            tone: UiTone.warning,
            icon: Icons.wifi_off_rounded,
            title: 'No pudimos actualizar la bandeja',
            body:
                'Lo que ves es de las ${panicClock(_updatedAt)} y puede haber cambiado. Revisa '
                'tu conexión.',
            action: UiButton(
              label: 'Reintentar',
              icon: Icons.refresh_rounded,
              variant: UiButtonVariant.secondary,
              size: UiButtonSize.sm,
              loading: _loading,
              onPressed: _loading ? null : _reload,
            ),
          ),
          const SizedBox(height: 20),
        ],
        if (_alerts.isEmpty)
          const UiCard(
            child: UiEmptyState(
              icon: Icons.verified_user_outlined,
              title: 'No hay alertas por atender',
              body:
                  'Cuando un paciente pida ayuda aparecerá aquí, con un número rojo en la '
                  'campana de arriba.',
            ),
          )
        else ...[
          if (open.isNotEmpty) section('Sin atender', open),
          if (open.isNotEmpty && attending.isNotEmpty) const SizedBox(height: 24),
          if (attending.isNotEmpty) section('En atención', attending),
        ],
        const SizedBox(height: 24),
        if (widget.isAdmin) ...[
          UiItemList(
            children: [
              UiListItem(
                leading: const UiIconBox(
                  icon: Icons.notifications_active_outlined,
                  tone: UiTone.neutral,
                  size: 36,
                ),
                title: 'Avisos de alertas',
                detail: 'Quién más se entera cuando alguien pide ayuda',
                chevron: true,
                onTap: () => context.push('/alertas/avisos'),
              ),
            ],
          ),
          const SizedBox(height: 16),
        ],
        Text(
          'MediOps no sustituye al 911. Si la persona está en riesgo, pídele que llame o '
          'llama tú.',
          style: ui.text.meta,
        ),
      ];
    }

    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        SizedBox(height: wide ? 24 : 20),
        ...body,
      ],
    );

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(pad, wide ? 18 : 10, pad, 32),
      child: !wide
          ? main
          : LayoutBuilder(
              builder: (context, box) => Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: main),
                  const SizedBox(width: 28),
                  SizedBox(
                    width: (box.maxWidth * 0.45).clamp(340.0, 440.0),
                    child: selected == null
                        ? const UiCard(
                            child: Padding(
                              padding: EdgeInsets.symmetric(vertical: 24),
                              child: UiEmptyState(
                                icon: LucideIcons.siren,
                                title: 'Elige una alerta',
                                body: 'Aquí verás su mensaje, cómo contactarle y qué ha pasado.',
                              ),
                            ),
                          )
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      selected.patientName,
                                      style: ui.text.section.copyWith(fontSize: 22),
                                    ),
                                  ),
                                  UiPressable(
                                    onTap: () => setState(() {
                                      _selected = null;
                                      _conflict = null;
                                    }),
                                    semanticLabel: 'Cerrar detalle',
                                    child: Padding(
                                      padding: const EdgeInsets.all(6),
                                      child: Icon(
                                        Icons.close_rounded,
                                        size: 20,
                                        color: ui.colors.textSecondary,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              PanicAlertDetail(
                                key: ValueKey('${selected.alertId}#${selected.status}'),
                                alert: selected,
                                now: now,
                                busy: _busy == selected.alertId,
                                notice: _conflict != null && _conflict!.alertId == selected.alertId
                                    ? panicConflictNotice(_conflict!)
                                    : null,
                                onAcknowledge: () => _acknowledge(selected),
                                onClose: () => _close(selected),
                              ),
                            ],
                          ),
                  ),
                ],
              ),
            ),
    );
  }
}

/// Una alerta en su propia pantalla (teléfono, sin barras). Se relee de la bandeja al abrir
/// y cada 20 segundos; si ya no está, se cerró.
class PanicAlertPage extends StatefulWidget {
  const PanicAlertPage({super.key, required this.alertId, this.args, this.repository});

  final String alertId;
  final PanicAlertArgs? args;
  final PanicRepository? repository;

  @override
  State<PanicAlertPage> createState() => _PanicAlertPageState();
}

class _PanicAlertPageState extends State<PanicAlertPage> {
  late final PanicRepository _repo = widget.repository ?? serviceLocator<PanicRepository>();
  String? _org;
  PanicAlert? _alert;
  PanicAlert? _conflict;
  bool _gone = false;
  bool _busy = false;
  bool _changed = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _alert = widget.args?.conflict ?? widget.args?.alert;
    _conflict = widget.args?.conflict;
    _timer = Timer.periodic(_refresh, (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final org = _org;
    if (org == null || (_alert?.isClosed ?? false)) return;
    final result = await _repo.inbox(org);
    if (!mounted) return;
    if (result case Success(value: final page)) {
      final found = page.items.where((a) => a.alertId == widget.alertId).firstOrNull;
      setState(() {
        if (found != null) {
          _alert = found;
        } else {
          _gone = true;
        }
      });
    }
  }

  void _back() {
    if (context.canPop()) {
      context.pop(_changed);
    } else {
      context.go('/alertas');
    }
  }

  Future<void> _run(
    Future<PanicActionResult?> Function(PanicActions, PanicAlert, VoidCallback) action,
  ) async {
    final org = _org, alert = _alert;
    if (org == null || alert == null) return;
    final result = await action(
      PanicActions(_repo, org),
      alert,
      () => setState(() => _busy = true),
    );
    if (!mounted) return;
    setState(() => _busy = false);
    if (result == null) return;
    _changed = true;
    if (result.conflict == null && (result.alert?.isClosed ?? false)) {
      _back();
      return;
    }
    setState(() {
      _alert = result.alert ?? _alert;
      _conflict = result.conflict;
    });
  }

  @override
  Widget build(BuildContext context) {
    final org = activeOrganizationId(context);
    if (org == null) return const Center(child: CircularProgressIndicator());
    if (org != _org) {
      _org = org;
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    }
    final alert = _alert;
    return PopScope<bool>(
      canPop: !_changed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            UiSubpageHeader(
              title: alert?.patientName ?? 'Alerta',
              backLabel: 'Alertas',
              onBack: _back,
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: context.uiPagePad),
              child: alert == null
                  ? (_gone
                        ? const UiEmptyState(
                            icon: Icons.check_circle_outline_rounded,
                            title: 'Esta alerta ya no está en la bandeja',
                            body: 'Alguien del equipo la cerró.',
                          )
                        : const Padding(
                            padding: EdgeInsets.all(32),
                            child: Center(child: CircularProgressIndicator()),
                          ))
                  : PanicAlertDetail(
                      alert: alert,
                      now: DateTime.now(),
                      busy: _busy,
                      notice: _conflict != null
                          ? panicConflictNotice(_conflict!)
                          : _gone && !alert.isClosed
                          ? const UiNotice(
                              tone: UiTone.neutral,
                              icon: Icons.check_circle_outline_rounded,
                              title: 'Ya no está en la bandeja',
                              body: 'Alguien del equipo la cerró.',
                            )
                          : null,
                      onAcknowledge: () =>
                          _run((a, x, busy) => a.acknowledge(context, x, onBusy: busy)),
                      onClose: () => _run((a, x, busy) => a.close(context, x, onBusy: busy)),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
