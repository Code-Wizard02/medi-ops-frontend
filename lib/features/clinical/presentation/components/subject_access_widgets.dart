import 'package:flutter/material.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../patients/presentation/components/patient_dialogs.dart' show toast;
import '../../domain/clinical_models.dart';
import '../../infrastructure/clinical_repository.dart';
import 'clinical_dialogs.dart' show AccessDecision, dayMonth, shortDate;

/// «tu expediente» o «el expediente de Mateo», según de quién sea.
String recordOf(String? patientName) =>
    patientName == null ? 'tu expediente' : 'el expediente de ${patientName.split(' ').first}';

/// «Expediente completo» → «expediente completo», para dentro de una frase.
String _scope(DoctorAccess a) => (accessScopeLabels[a.scope] ?? a.scope).toLowerCase();

String _daysLabel(int d) => d == 365 ? '1 año' : '$d días';

/* ───────────── P18 · la solicitud pendiente, arriba ───────────── */

/// Aviso de una o varias solicitudes por decidir, arriba de cualquier pestaña.
class SubjectAccessRequestNotice extends StatelessWidget {
  const SubjectAccessRequestNotice({
    super.key,
    required this.pending,
    required this.onReview,
    this.patientName,
  });

  final List<DoctorAccess> pending;
  final VoidCallback onReview;
  final String? patientName;

  @override
  Widget build(BuildContext context) {
    final record = recordOf(patientName);
    final first = pending.first;
    final many = pending.length > 1;
    return UiNotice(
      tone: UiTone.warning,
      icon: Icons.shield_outlined,
      title: many
          ? '${pending.length} médicos piden ver $record'
          : '${first.doctorLabel} pide ver $record',
      body: many
          ? 'Revisa cada solicitud y decide por cuánto tiempo.'
          : '${accessScopeLabels[first.scope] ?? first.scope} por ${_daysLabel(first.requestedDays)}.'
                '${first.reason.isEmpty ? '' : ' «${first.reason}»'}',
      action: UiButton(label: 'Revisar', size: UiButtonSize.sm, onPressed: onReview),
    );
  }
}

/* ───────────── pestaña Acceso ───────────── */

/// Quién puede ver el expediente, quién lo pide y quién ya no.
class SubjectAccessPanel extends StatelessWidget {
  const SubjectAccessPanel({
    super.key,
    required this.accesses,
    required this.onDecide,
    required this.onRevoke,
    this.patientName,
    this.highlight,
  });

  final List<DoctorAccess> accesses;
  final ValueChanged<DoctorAccess> onDecide;
  final ValueChanged<DoctorAccess> onRevoke;
  final String? patientName;

  /// El médico al que se le acaba de dar acceso: se marca «Nuevo».
  final String? highlight;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final pending = [
      for (final a in accesses)
        if (a.isPending) a,
    ];
    final active = [
      for (final a in accesses)
        if (a.isActive) a,
    ];
    // Del historial, sólo lo último de cada médico que hoy no tiene acceso ni lo pide.
    String key(DoctorAccess a) => '${a.organizationId}/${a.doctorUserId}';
    final current = {
      for (final a in [...pending, ...active]) key(a),
    };
    final past = <String, DoctorAccess>{};
    for (final a in accesses) {
      if (a.isPending || a.isActive || current.contains(key(a))) continue;
      final seen = past[key(a)];
      if (seen == null || _when(a).isAfter(_when(seen))) past[key(a)] = a;
    }
    final history = past.values.toList()..sort((a, b) => _when(b).compareTo(_when(a)));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (pending.isNotEmpty) ...[
          UiSection(
            title: 'Por decidir',
            bare: true,
            child: Column(
              spacing: 12,
              children: [for (final a in pending) _Request(access: a, onReview: () => onDecide(a))],
            ),
          ),
          const SizedBox(height: 24),
        ],
        UiSection(
          title: 'Pueden verlo',
          bare: active.isNotEmpty,
          child: active.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text('Ningún médico tiene acceso ahora.', style: ui.text.support),
                )
              : UiItemList(
                  children: [
                    for (final a in active)
                      UiListItem(
                        leading: UiAvatar(name: a.doctorLabel, size: 40),
                        title: a.doctorLabel,
                        detail: [
                          accessScopeLabels[a.scope] ?? a.scope,
                          if (a.expiresAt != null) 'hasta el ${shortDate(a.expiresAt!)}',
                        ].join(' · '),
                        meta: a.organizationName.isEmpty ? null : a.organizationName,
                        trailing: a.doctorUserId == highlight
                            ? const UiStatusChip('Nuevo', tone: UiTone.success)
                            : const UiStatusChip('Vigente', tone: UiTone.success),
                        footer: [
                          UiButton(
                            label: 'Quitar acceso',
                            icon: Icons.remove_moderator_outlined,
                            variant: UiButtonVariant.secondary,
                            size: UiButtonSize.sm,
                            onPressed: () => onRevoke(a),
                          ),
                        ],
                      ),
                  ],
                ),
        ),
        if (history.isNotEmpty) ...[
          const SizedBox(height: 24),
          UiSection(
            title: 'Ya no pueden verlo',
            bare: true,
            child: UiItemList(
              children: [
                for (final a in history)
                  UiListItem(
                    leading: UiAvatar(name: a.doctorLabel, size: 40, tone: UiTone.neutral),
                    title: a.doctorLabel,
                    detail: _pastLine(a),
                    meta: a.organizationName.isEmpty ? null : a.organizationName,
                    trailing: UiStatusChip(switch (a.status) {
                      'REJECTED' => 'Rechazada',
                      'EXPIRED' => 'Vencido',
                      _ => 'Quitado',
                    }),
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),
        Text(
          'Puedes quitar un acceso cuando quieras. Si el médico lo necesita de nuevo, '
          'tendrá que pedírtelo.',
          style: ui.text.meta,
        ),
      ],
    );
  }

  static DateTime _when(DoctorAccess a) =>
      (a.status == 'EXPIRED' ? a.expiresAt : a.resolvedAt) ?? a.requestedAt ?? DateTime(0);

  static String _pastLine(DoctorAccess a) {
    final when = a.status == 'EXPIRED' ? a.expiresAt : a.resolvedAt;
    final on = when == null ? '' : ' el ${dayMonth(when)}';
    return switch (a.status) {
      'REJECTED' => 'Solicitud rechazada$on',
      'EXPIRED' => 'El acceso venció$on',
      _ => 'Acceso quitado$on',
    };
  }
}

class _Request extends StatelessWidget {
  const _Request({required this.access, required this.onReview});

  final DoctorAccess access;
  final VoidCallback onReview;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final a = access;
    final strong = ui.text.support.copyWith(color: c.text, fontWeight: FontWeight.w700);
    return UiCard(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UiAvatar(name: a.doctorLabel, size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(a.doctorLabel, style: ui.text.item),
                Text(
                  [
                    if (a.organizationName.isNotEmpty) a.organizationName,
                    if (a.requestedAt != null) 'lo pidió el ${dayMonth(a.requestedAt!)}',
                  ].join(' · '),
                  style: ui.text.meta,
                ),
                const SizedBox(height: 8),
                Text.rich(
                  TextSpan(
                    style: ui.text.support.copyWith(color: uiBodyText(c)),
                    children: [
                      const TextSpan(text: 'Pide '),
                      TextSpan(text: _scope(a), style: strong),
                      const TextSpan(text: ' por '),
                      TextSpan(text: _daysLabel(a.requestedDays), style: strong),
                      const TextSpan(text: '.'),
                    ],
                  ),
                ),
                if (a.reason.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text('«${a.reason}»', style: ui.text.support.copyWith(color: uiBodyText(c))),
                ],
                const SizedBox(height: 12),
                UiButton(label: 'Revisar solicitud', size: UiButtonSize.sm, onPressed: onReview),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/* ───────────── P19 · decidir ───────────── */

/// Las vigencias que se pueden dar: las de siempre por debajo de lo pedido, y lo pedido.
List<int> grantOptions(int requested) {
  final max = requested <= 0 ? 30 : requested;
  return {
    for (final d in const [7, 30, 90, 180, 365])
      if (d < max) d,
    max,
  }.toList()..sort();
}

Future<AccessDecision?> showSubjectDecideSheet(
  BuildContext context,
  DoctorAccess access, {
  String? patientName,
}) => showUiSheet<AccessDecision>(
  context: context,
  isScrollControlled: true,
  desktopPlacement: UiSheetPlacement.side,
  builder: (_) => SubjectDecideSheet(access: access, patientName: patientName),
);

/// Qué pide, por cuánto y por qué; la vigencia en segmentos. Rechazar pide el motivo en
/// su propio paso, porque el médico lo ve.
class SubjectDecideSheet extends StatefulWidget {
  const SubjectDecideSheet({super.key, required this.access, this.patientName});

  final DoctorAccess access;
  final String? patientName;

  @override
  State<SubjectDecideSheet> createState() => _SubjectDecideSheetState();
}

class _SubjectDecideSheetState extends State<SubjectDecideSheet> {
  late final _options = grantOptions(widget.access.requestedDays);
  late int _days = _options.last;
  bool _rejecting = false;
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.access;
    final wide = context.uiWide;
    if (_rejecting) {
      final ok = _reason.text.trim().length >= 3;
      return UiSheet(
        title: 'Rechazar la solicitud',
        subtitle: '${a.doctorLabel} no podrá ver ${recordOf(widget.patientName)}.',
        actions: [
          UiButton(
            label: 'Volver',
            variant: UiButtonVariant.secondary,
            expand: !wide,
            onPressed: () => setState(() => _rejecting = false),
          ),
          UiButton(
            label: 'Rechazar solicitud',
            variant: UiButtonVariant.danger,
            expand: !wide,
            reason: ok ? null : 'Escribe el motivo',
            onPressed: ok
                ? () => Navigator.of(context).pop(AccessDecision(false, _reason.text.trim(), null))
                : null,
          ),
        ],
        child: UiField(
          label: 'Motivo',
          required: true,
          controller: _reason,
          lines: 3,
          hint: 'Por ejemplo, prefiero que me valore mi médico de siempre',
          help: 'El médico lo ve.',
          autofocus: true,
          onChanged: (_) => setState(() {}),
        ),
      );
    }
    final ui = context.ui;
    return UiSheet(
      title: '¿Dar acceso a ${a.doctorLabel}?',
      subtitle: [
        if (a.organizationName.isNotEmpty) a.organizationName,
        if (a.requestedAt != null) 'lo pidió el ${dayMonth(a.requestedAt!)}',
      ].join(' · '),
      actionFlex: const [1, 2],
      actions: [
        UiButton(
          label: 'Rechazar',
          variant: UiButtonVariant.secondary,
          expand: !wide,
          onPressed: () => setState(() => _rejecting = true),
        ),
        UiButton(
          label: 'Dar acceso por ${_daysLabel(_days)}',
          icon: Icons.verified_user_outlined,
          expand: !wide,
          onPressed: () => Navigator.of(context).pop(AccessDecision(true, '', _days)),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UiCard(
            padding: const EdgeInsets.all(14),
            child: UiDataGrid(
              children: [
                UiDatum(label: 'Pide', value: accessScopeLabels[a.scope] ?? a.scope),
                UiDatum(label: 'Por', value: _daysLabel(a.requestedDays)),
                if (a.reason.isNotEmpty) UiDatum(label: 'Motivo', value: a.reason, wide: true),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text('¿Por cuánto tiempo?', style: ui.text.section.copyWith(fontSize: 16)),
          const SizedBox(height: 10),
          if (_options.length > 1)
            UiSegmentedToggle<int>(
              expand: true,
              segments: [for (final d in _options) UiSegment(value: d, label: _daysLabel(d))],
              value: _days,
              onChanged: (d) => setState(() => _days = d),
            ),
          const SizedBox(height: 8),
          Text(
            _options.length > 1
                ? 'Puedes darle menos tiempo del que pide, y quitarle el acceso cuando quieras.'
                : 'Puedes quitarle el acceso cuando quieras.',
            style: ui.text.meta,
          ),
        ],
      ),
    );
  }
}

/* ───────────── quitar un acceso ───────────── */

Future<String?> showSubjectRevokeSheet(
  BuildContext context,
  DoctorAccess access, {
  String? patientName,
}) => showUiSheet<String>(
  context: context,
  isScrollControlled: true,
  desktopPlacement: UiSheetPlacement.side,
  builder: (_) => _RevokeSheet(access: access, patientName: patientName),
);

class _RevokeSheet extends StatefulWidget {
  const _RevokeSheet({required this.access, this.patientName});

  final DoctorAccess access;
  final String? patientName;

  @override
  State<_RevokeSheet> createState() => _RevokeSheetState();
}

class _RevokeSheetState extends State<_RevokeSheet> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wide = context.uiWide;
    final ok = _reason.text.trim().length >= 3;
    final a = widget.access;
    return UiSheet(
      title: '¿Quitar el acceso a ${a.doctorLabel}?',
      subtitle:
          'Dejará de ver ${recordOf(widget.patientName)}. Si lo necesita de nuevo, '
          'tendrá que pedírtelo.',
      actions: [
        UiButton(
          label: 'Mantener acceso',
          variant: UiButtonVariant.secondary,
          expand: !wide,
          onPressed: () => Navigator.of(context).pop(),
        ),
        UiButton(
          label: 'Quitar acceso',
          variant: UiButtonVariant.danger,
          expand: !wide,
          reason: ok ? null : 'Escribe el motivo',
          onPressed: ok ? () => Navigator.of(context).pop(_reason.text.trim()) : null,
        ),
      ],
      child: UiField(
        label: 'Motivo',
        required: true,
        controller: _reason,
        hint: 'Por ejemplo, ya terminó mi tratamiento',
        help: 'El médico lo ve.',
        autofocus: true,
        onChanged: (_) => setState(() {}),
      ),
    );
  }
}

/* ───────────── acciones ───────────── */

/// Decide una solicitud y avisa cómo quedó. Devuelve el acceso resultante si se dio.
Future<DoctorAccess?> decideSubjectAccess(
  BuildContext context,
  DoctorAccess a, {
  String? patientId,
  String? patientName,
}) async {
  final decision = await showSubjectDecideSheet(context, a, patientName: patientName);
  if (decision == null || !context.mounted) return null;
  final result = await serviceLocator<ClinicalRepository>().decideAsSubject(
    a.organizationId,
    a.doctorUserId,
    grant: decision.grant,
    reason: decision.reason,
    days: decision.days,
    patientId: patientId,
  );
  if (!context.mounted) return null;
  switch (result) {
    case Success(value: final granted) when decision.grant:
      showUiToast(
        context,
        granted.expiresAt == null
            ? 'Le diste acceso a ${a.doctorLabel}'
            : 'Le diste acceso a ${a.doctorLabel} hasta el ${shortDate(granted.expiresAt!)}',
        icon: Icons.verified_user_outlined,
      );
      return granted;
    case Success():
      showUiToast(context, 'Rechazaste la solicitud', icon: Icons.block_rounded);
    case FailureResult(failure: final f):
      toast(context, f.message, error: true);
  }
  return null;
}

/// Quita un acceso vigente. true si se quitó.
Future<bool> revokeSubjectAccess(
  BuildContext context,
  DoctorAccess a, {
  String? patientId,
  String? patientName,
}) async {
  final reason = await showSubjectRevokeSheet(context, a, patientName: patientName);
  if (reason == null || !context.mounted) return false;
  final result = await serviceLocator<ClinicalRepository>().revokeAsSubject(
    a.organizationId,
    a.doctorUserId,
    reason,
    patientId: patientId,
  );
  if (!context.mounted) return false;
  switch (result) {
    case Success():
      showUiToast(
        context,
        'Le quitaste el acceso a ${a.doctorLabel}',
        icon: Icons.remove_moderator_outlined,
      );
      return true;
    case FailureResult(failure: final f):
      toast(context, f.message, error: true);
      return false;
  }
}
