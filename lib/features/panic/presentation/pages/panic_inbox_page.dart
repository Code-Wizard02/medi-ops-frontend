import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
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
import '../../../patients/presentation/components/patient_dialogs.dart'
    show activeOrganizationId, toast;
import '../../domain/panic_models.dart';
import '../../infrastructure/panic_repository.dart';
import '../components/panic_widgets.dart';

/// Bandeja de alertas de pánico del tenant (HU-042, AP-95, AP-96).
///
/// Sólo la ve quien tiene `panicAlerts.manage`; el servidor lo vuelve a comprobar. La
/// bandeja se refresca sola cada 20 segundos y refleja el estado real de los avisos
/// enviados por correo o WhatsApp a cada destinatario (D-14, Épica 9).
class PanicInboxPage extends StatelessWidget {
  const PanicInboxPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<OrganizationsCubit, OrganizationsState>(
      builder: (context, _) {
        final org = activeOrganizationId(context);
        if (org == null) return const Center(child: CircularProgressIndicator());
        return _Inbox(key: ValueKey(org), org: org, isAdmin: _isAdmin(context, org));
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
  const _Inbox({super.key, required this.org, required this.isAdmin});

  final String org;
  final bool isAdmin;

  @override
  State<_Inbox> createState() => _InboxState();
}

class _InboxState extends State<_Inbox> {
  static const _refresh = Duration(seconds: 20);
  final _repo = serviceLocator<PanicRepository>();
  List<PanicAlert> _alerts = const [];
  String? _error;
  bool _loading = true;
  DateTime? _updatedAt;
  Timer? _timer;
  final Set<String> _busy = {};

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
    final result = await _repo.inbox(widget.org);
    if (!mounted) return;
    setState(() {
      _loading = false;
      switch (result) {
        case Success(value: final page):
          _alerts = page.items;
          _error = null;
          _updatedAt = DateTime.now();
        case FailureResult(failure: final f):
          _error = f.message;
      }
    });
  }

  Future<void> _act(PanicAlert alert, Future<AppResult<PanicAlert>> Function() run) async {
    setState(() => _busy.add(alert.alertId));
    final result = await run();
    if (!mounted) return;
    setState(() => _busy.remove(alert.alertId));
    switch (result) {
      case Success():
        toast(context, 'Alerta actualizada.');
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
    await _load();
  }

  Future<void> _acknowledge(PanicAlert alert) async {
    final note = await AcknowledgeAlertDialog.show(context, alert.patientName);
    if (note == null || !mounted) return;
    await _act(alert, () => _repo.acknowledge(widget.org, alert, note));
  }

  Future<void> _close(PanicAlert alert) async {
    final input = await CloseAlertDialog.show(context, alert.patientName);
    if (input == null || !mounted) return;
    await _act(alert, () => _repo.close(widget.org, alert, input.$1, input.$2));
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    final open = _alerts.where((a) => a.isOpen).toList();
    final acked = _alerts.where((a) => !a.isOpen).toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: AppDimensions.paddingPage,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(child: Text('Alertas de pánico', style: AppTypography.heading2(context))),
                ShadIconButton.ghost(
                  icon: const Icon(LucideIcons.refreshCw, size: 18),
                  onPressed: _load,
                ),
              ],
            ),
            AppDimensions.gap4,
            Text(
              'Las alertas que pacientes y tutores envían a esta organización. Reconócelas '
              'para que el equipo sepa que alguien las atiende y ciérralas con lo que se hizo. '
              'MEDI OPS no sustituye a los servicios de emergencia.',
              style: muted,
            ),
            if (_updatedAt != null) ...[
              AppDimensions.gap4,
              Text(
                'Actualizada a las ${formatPanicTime(_updatedAt).split(' ').last}; se refresca '
                'cada 20 segundos.',
                style: muted,
              ),
            ],
            AppDimensions.gap16,
            if (_loading && _alerts.isEmpty)
              const Center(child: CircularProgressIndicator())
            else if (_error != null && _alerts.isEmpty)
              Text(_error!, style: muted)
            else if (_alerts.isEmpty)
              Text(
                'No hay alertas abiertas.',
                style: AppTypography.bodyMedium(context).copyWith(color: colors.textMuted),
              )
            else ...[
              for (final a in [...open, ...acked])
                StaffAlertCard(
                  alert: a,
                  actions: [
                    if (a.isOpen)
                      ShadButton(
                        size: ShadButtonSize.sm,
                        enabled: !_busy.contains(a.alertId),
                        leading: const Icon(LucideIcons.eye, size: 14),
                        onPressed: () => _acknowledge(a),
                        child: const Text('Reconocer'),
                      ),
                    ShadButton.outline(
                      size: ShadButtonSize.sm,
                      enabled: !_busy.contains(a.alertId),
                      leading: const Icon(LucideIcons.circleCheck, size: 14),
                      onPressed: () => _close(a),
                      child: const Text('Cerrar'),
                    ),
                  ],
                ),
            ],
            if (widget.isAdmin) ...[
              AppDimensions.gap24,
              UiItemList(
                children: [
                  UiListItem(
                    leading: const UiIconBox(
                      icon: Icons.notification_important_outlined,
                      tone: UiTone.error,
                    ),
                    title: 'Avisos de alertas',
                    detail: 'Quién más se entera cuando un paciente pide ayuda',
                    chevron: true,
                    onTap: () => context.push('/alertas/avisos'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
