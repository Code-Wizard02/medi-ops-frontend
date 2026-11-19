import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../memberships/domain/entities/membership.dart';
import '../../../memberships/domain/repositories/memberships_repository.dart';
import '../../../organizations/presentation/cubits/organizations_cubit.dart';
import '../../../organizations/presentation/cubits/organizations_state.dart';
import '../../../patients/presentation/components/patient_dialogs.dart'
    show activeOrganizationId, toast;
import '../../domain/panic_models.dart';
import '../../infrastructure/panic_repository.dart';
import '../components/panic_widgets.dart';

/// Bandeja de alertas de pánico del tenant (HU-042, AP-95, AP-96).
///
/// Sólo la ve quien tiene `panicAlerts.manage`; el servidor lo vuelve a comprobar. Mientras
/// no exista el envío por correo o WhatsApp (Épica 9), esta bandeja es el aviso al
/// personal: se refresca sola cada 20 segundos.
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
            if (widget.isAdmin) ...[AppDimensions.gap24, _RecipientsCard(org: widget.org)],
          ],
        ),
      ),
    );
  }
}

/// Destinatarios configurados de la organización (AP-136, AP-160). Sólo `org.admin` edita.
class _RecipientsCard extends StatefulWidget {
  const _RecipientsCard({required this.org});

  final String org;

  @override
  State<_RecipientsCard> createState() => _RecipientsCardState();
}

class _RecipientsCardState extends State<_RecipientsCard> {
  final _repo = serviceLocator<PanicRepository>();
  final _members = serviceLocator<MembershipsRepository>();
  final _emails = TextEditingController();
  List<Membership> _team = const [];
  final Set<String> _selected = {};
  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _emails.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final config = await _repo.recipients(widget.org);
    final team = await _members.getMembers(organizationId: widget.org, status: 'ACTIVE', limit: 50);
    if (!mounted) return;
    setState(() {
      _loading = false;
      switch (config) {
        case Success(value: final c):
          _selected
            ..clear()
            ..addAll(c.members.map((m) => m.$1));
          _emails.text = c.emails.join(', ');
        case FailureResult(failure: final f):
          _error = f.message;
      }
      if (team case Success(value: final page)) _team = page.items;
    });
  }

  Future<void> _save() async {
    final emails = _emails.text
        .split(RegExp(r'[,\s;]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    setState(() => _saving = true);
    final result = await _repo.setRecipients(
      widget.org,
      memberUserIds: _selected.toList(),
      emails: emails,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    switch (result) {
      case Success():
        toast(context, 'Destinatarios guardados.');
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(context).copyWith(color: colors.textMuted);
    return Container(
      padding: const EdgeInsets.all(AppDimensions.space16),
      decoration: BoxDecoration(
        border: Border.all(color: colors.border),
        borderRadius: AppDimensions.borderRadiusLg,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(LucideIcons.bellRing, size: 18, color: colors.primary),
              AppDimensions.hGap8,
              Expanded(
                child: Text(
                  'Destinatarios de las alertas',
                  style: AppTypography.labelLarge(context),
                ),
              ),
            ],
          ),
          AppDimensions.gap4,
          Text(
            'Además de los tutores con «Recibir notificaciones», cada alerta guarda a estos '
            'miembros y correos (hasta 10 y 5). El envío por correo o WhatsApp todavía no '
            'existe: hoy quedan registrados como pendientes. Ser destinatario no da acceso a '
            'esta bandeja.',
            style: muted,
          ),
          AppDimensions.gap12,
          if (_loading)
            const Center(child: CircularProgressIndicator())
          else if (_error != null)
            Text(_error!, style: muted)
          else ...[
            for (final m in _team)
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                value: _selected.contains(m.userId),
                title: Text(m.fullName.isEmpty ? m.email : m.fullName),
                subtitle: Text(m.email, style: muted),
                onChanged: (v) => setState(() {
                  if (v ?? false) {
                    if (_selected.length < 10) _selected.add(m.userId);
                  } else {
                    _selected.remove(m.userId);
                  }
                }),
              ),
            AppDimensions.gap8,
            ShadInput(
              controller: _emails,
              placeholder: const Text('Correos adicionales, separados por comas'),
            ),
            AppDimensions.gap12,
            Align(
              alignment: Alignment.centerRight,
              child: ShadButton(
                enabled: !_saving,
                onPressed: _save,
                child: const Text('Guardar destinatarios'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
