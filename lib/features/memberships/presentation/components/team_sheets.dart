import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../auth/presentation/widgets/sign_in_layout.dart';
import '../../domain/entities/membership.dart';
import 'team_labels.dart';

/// Envía la invitación y devuelve el token del enlace.
typedef InviteSender =
    Future<AppResult<String>> Function({
      required String email,
      required String governanceRole,
      required String operationalRole,
      required int expiresInDays,
    });

/// Correo con usuario, @ y dominio con punto.
String? inviteEmailError(String raw) {
  final email = raw.trim();
  if (email.isEmpty) return 'Escribe su correo.';
  final at = email.indexOf('@');
  if (at <= 0 || at != email.lastIndexOf('@') || email.contains(' ')) {
    return 'Escribe un correo válido, como nombre@correo.com.';
  }
  final domain = email.substring(at + 1);
  final dot = domain.lastIndexOf('.');
  if (dot <= 0 || domain.length - dot - 1 < 2) {
    return 'Revisa el correo: le falta el dominio completo (por ejemplo, .com).';
  }
  return null;
}

const _weekdays = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
const _monthsLong = [
  'enero',
  'febrero',
  'marzo',
  'abril',
  'mayo',
  'junio',
  'julio',
  'agosto',
  'septiembre',
  'octubre',
  'noviembre',
  'diciembre',
];

/// «el lunes 21 de diciembre».
String inviteDueDate(DateTime d) =>
    'el ${_weekdays[d.weekday - 1]} ${d.day} de ${_monthsLong[d.month - 1]}';

const _expiryDays = [1, 3, 7, 14, 30];
String _daysLabel(int d) => d == 1 ? '1 día' : '$d días';

/// Áreas en tarjetas con radio; la elegida resaltada.
class TeamAreaOptions extends StatelessWidget {
  const TeamAreaOptions({super.key, required this.value, required this.onChanged});

  final String? value;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final id in teamAreaOrder) ...[
          if (id != teamAreaOrder.first) const SizedBox(height: 8),
          SignInOption(
            icon: teamAreas[id]!.icon,
            title: teamAreas[id]!.label,
            help: teamAreas[id]!.detail,
            selected: value == id,
            onTap: onChanged == null ? null : () => onChanged!(id),
          ),
        ],
      ],
    );
  }
}

/// Permisos en segmentos con lo que permite cada uno debajo.
class TeamPermissionPicker extends StatelessWidget {
  const TeamPermissionPicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.withOwner = false,
  });

  final String value;
  final ValueChanged<String>? onChanged;
  final bool withOwner;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final ids = withOwner ? teamPermissionOrder : teamPermissionOrder.take(2).toList();
    final locked = onChanged == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        IgnorePointer(
          ignoring: locked,
          child: Opacity(
            opacity: locked ? 0.5 : 1,
            child: UiSegmentedToggle<String>.raised(
              segments: [
                for (final id in ids) UiSegment(value: id, label: teamPermissions[id]!.label),
              ],
              value: value,
              onChanged: (v) => onChanged?.call(v),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(teamPermissions[value]?.detail ?? '', style: ui.text.meta),
      ],
    );
  }
}

class _Group extends StatelessWidget {
  const _Group(this.title, this.child, {this.top = 18});

  final String title;
  final Widget child;
  final double top;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(top: top),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: context.ui.text.item.copyWith(fontSize: 14)),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

/* ───────────── invitar ───────────── */

/// Hoja para invitar. Al enviar, la misma hoja confirma y ofrece el enlace.
class InviteSheet extends StatefulWidget {
  const InviteSheet({super.key, required this.send, this.now, this.webOrigin});

  final InviteSender send;
  final DateTime? now;

  /// Para pruebas: el origen del sitio que arma el enlace.
  final String? webOrigin;

  @override
  State<InviteSheet> createState() => _InviteSheetState();
}

class _InviteSheetState extends State<InviteSheet> {
  final _email = TextEditingController();
  String? _area;
  String _permission = 'MEMBER';
  int _days = 7;
  String? _emailError;
  String? _error;
  bool _sending = false;
  String? _token;
  String? _sentTo;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  /// Se subió a administración sólo porque eligió «Sólo administra».
  bool _forcedAdmin = false;

  void _setArea(String id) => setState(() {
    _area = id;
    if (id == 'NONE') {
      // Quien sólo administra necesita permisos de administración.
      _forcedAdmin = _permission != 'ADMIN';
      _permission = 'ADMIN';
    } else if (_forcedAdmin) {
      _forcedAdmin = false;
      _permission = 'MEMBER';
    }
  });

  Future<void> _pickDays() async {
    final days = await showUiSheet<int>(
      context: context,
      isScrollControlled: true,
      builder: (context) => UiSheet(
        title: 'El enlace vence en',
        child: UiOptionGroup([
          for (final d in _expiryDays)
            UiOption(
              _daysLabel(d),
              selected: d == _days,
              onTap: () => Navigator.of(context).pop(d),
            ),
        ]),
      ),
    );
    if (days != null && mounted) setState(() => _days = days);
  }

  Future<void> _send() async {
    final error = inviteEmailError(_email.text);
    setState(() => _emailError = error);
    if (error != null || _area == null) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    final email = _email.text.trim();
    final result = await widget.send(
      email: email,
      governanceRole: _permission,
      operationalRole: _area!,
      expiresInDays: _days,
    );
    if (!mounted) return;
    setState(() {
      _sending = false;
      switch (result) {
        case Success(value: final token):
          _token = token;
          _sentTo = email;
        case FailureResult(failure: final f):
          _error = f.message;
      }
    });
  }

  void _again() => setState(() {
    _token = null;
    _sentTo = null;
    _email.clear();
    _area = null;
    _permission = 'MEMBER';
    _days = 7;
  });

  @override
  Widget build(BuildContext context) => _token == null ? _form(context) : _sent(context);

  Widget _form(BuildContext context) {
    final noneSelected = _area == null;
    return UiSheet(
      title: 'Invitar al equipo',
      subtitle: 'Le llega un correo con un enlace para unirse a la clínica.',
      actionFlex: const [2, 3],
      actions: [
        UiButton(
          label: 'Cancelar',
          variant: UiButtonVariant.secondary,
          onPressed: _sending ? null : () => Navigator.of(context).pop(),
        ),
        UiButton(
          label: _sending ? 'Enviando…' : 'Enviar invitación',
          icon: Icons.mark_email_read_outlined,
          loading: _sending,
          expand: true,
          reason: noneSelected ? 'Elige qué hará' : null,
          onPressed: _sending || noneSelected ? null : _send,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[
            UiNotice(
              tone: UiTone.error,
              icon: Icons.error_outline_rounded,
              title: 'No se envió la invitación',
              body: _error,
            ),
            const SizedBox(height: 14),
          ],
          UiField(
            label: 'Correo',
            controller: _email,
            hint: 'nombre@correo.com',
            keyboardType: TextInputType.emailAddress,
            error: _emailError,
            inputFormatters: [LengthLimitingTextInputFormatter(254)],
            onChanged: (_) {
              if (_emailError != null) setState(() => _emailError = null);
            },
          ),
          _Group('¿Qué hará en la clínica?', TeamAreaOptions(value: _area, onChanged: _setArea)),
          _Group(
            'Permisos',
            TeamPermissionPicker(
              value: _permission,
              onChanged: _area == 'NONE' ? null : (v) => setState(() => _permission = v),
            ),
          ),
          const SizedBox(height: 18),
          UiSelectField(
            label: 'El enlace vence en',
            value: _daysLabel(_days),
            help: 'Si vence, envíale otra invitación.',
            onTap: _pickDays,
          ),
        ],
      ),
    );
  }

  Widget _sent(BuildContext context) {
    final ui = context.ui;
    final link = invitationLink(_token!, webOrigin: widget.webOrigin);
    final due = (widget.now ?? DateTime.now()).add(Duration(days: _days));
    return UiSheet(
      title: 'Invitación enviada',
      actionFlex: const [3, 2],
      actions: [
        UiButton(
          label: 'Otra invitación',
          icon: Icons.person_add_alt_rounded,
          variant: UiButtonVariant.secondary,
          onPressed: _again,
        ),
        UiButton(label: 'Listo', expand: true, onPressed: () => Navigator.of(context).pop(true)),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const UiIconBox(icon: Icons.check_rounded, tone: UiTone.success, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        text: 'Le escribimos para unirse como ',
                        children: [
                          TextSpan(
                            text: teamAreaLabel(_area!),
                            style: TextStyle(color: ui.colors.text, fontWeight: FontWeight.w800),
                          ),
                          const TextSpan(text: ':'),
                        ],
                      ),
                      style: context.ui.text.body.copyWith(color: uiBodyText(context.ui.colors)),
                    ),
                    Text(
                      _sentTo!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ui.text.item.copyWith(fontSize: 14.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (link != null) ...[const SizedBox(height: 18), _LinkCard(link: link)],
          const SizedBox(height: 12),
          Text(
            'Vence ${inviteDueDate(due)}. Debe entrar con ese correo para aceptarla.',
            style: ui.text.meta,
          ),
          const SizedBox(height: 16),
          const UiNotice(
            icon: Icons.arrow_forward_rounded,
            body: 'Cuando acepte, aparece en tu equipo con la etiqueta «Nueva».',
          ),
        ],
      ),
    );
  }
}

class _LinkCard extends StatelessWidget {
  const _LinkCard({required this.link});

  final String link;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: c.surfaceAlt, borderRadius: BorderRadius.circular(18)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.link_rounded, size: 16, color: c.textSecondary),
              const SizedBox(width: 6),
              Text('Enlace de la invitación', style: ui.text.meta.copyWith(color: c.textSecondary)),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            link.replaceFirst(RegExp(r'^https?://'), ''),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: ui.text.meta.copyWith(fontFamily: 'monospace', fontSize: 12.5),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              UiButton(
                label: 'Copiar enlace',
                icon: Icons.copy_rounded,
                variant: UiButtonVariant.soft,
                size: UiButtonSize.sm,
                onPressed: () async {
                  await Clipboard.setData(ClipboardData(text: link));
                  if (context.mounted) {
                    showUiToast(context, 'Copiamos el enlace', icon: Icons.check_rounded);
                  }
                },
              ),
              if (!kIsWeb)
                UiButton(
                  label: 'Compartir',
                  icon: Icons.share_outlined,
                  variant: UiButtonVariant.soft,
                  size: UiButtonSize.sm,
                  onPressed: () => SharePlus.instance.share(
                    ShareParams(text: 'Te invito a unirte a la clínica en MediOps: $link'),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/* ───────────── gestionar ───────────── */

/// Qué pasó en la hoja de una integrante, para avisarlo en la lista.
enum MemberChange { saved, suspended, reactivated }

typedef MemberRolesSaver =
    Future<String?> Function({String? governanceRole, String? operationalRole, String? reason});
typedef MemberStatusSaver = Future<String?> Function(String status, String? reason);

/// Hoja de una integrante: qué hace, permisos y, aparte, suspender o reactivar.
class MemberSheet extends StatefulWidget {
  const MemberSheet({
    super.key,
    required this.member,
    required this.saveRoles,
    required this.saveStatus,
    this.isSelf = false,
    this.actorIsOwner = false,
    this.soleOwner = false,
  });

  final Membership member;
  final MemberRolesSaver saveRoles;
  final MemberStatusSaver saveStatus;
  final bool isSelf;

  /// Sólo una titular puede nombrar titulares o cambiar a otra titular.
  final bool actorIsOwner;

  /// La persona es la única titular: no puede dejar de serlo.
  final bool soleOwner;

  @override
  State<MemberSheet> createState() => _MemberSheetState();
}

class _MemberSheetState extends State<MemberSheet> {
  final _reason = TextEditingController();
  late String _area = widget.member.operationalRole;
  late String _permission = widget.member.governanceRole;
  bool _saving = false;
  String? _error;

  Membership get _m => widget.member;
  bool get _protected => _m.governanceRole == 'OWNER' && !widget.actorIsOwner;
  bool get _changed => _area != _m.operationalRole || _permission != _m.governanceRole;
  String get _firstName => _m.fullName.split(' ').first;

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  String? get _reasonText => _reason.text.trim().isEmpty ? null : _reason.text.trim();

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await widget.saveRoles(
      governanceRole: _permission != _m.governanceRole ? _permission : null,
      operationalRole: _area != _m.operationalRole ? _area : null,
      reason: _reasonText,
    );
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop(MemberChange.saved);
    } else {
      setState(() {
        _saving = false;
        _error = error;
      });
    }
  }

  Future<void> _setStatus(String status, String? reason) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    final error = await widget.saveStatus(status, reason);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(
        context,
      ).pop(status == 'ACTIVE' ? MemberChange.reactivated : MemberChange.suspended);
    } else {
      setState(() {
        _saving = false;
        _error = error;
      });
    }
  }

  Future<void> _suspend() async {
    final reason = await confirmSuspend(context, _m.fullName);
    if (reason == null || !mounted) return;
    await _setStatus('SUSPENDED', reason.isEmpty ? null : reason);
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final suspended = _m.status == 'SUSPENDED';
    final lockedPermission = _protected || widget.soleOwner;
    return UiSheet(
      title: _m.fullName,
      subtitle: '${_m.email} · en el equipo desde el ${teamDate(_m.joinedAt)}',
      actionFlex: const [2, 3],
      actions: [
        UiButton(
          label: 'Cancelar',
          variant: UiButtonVariant.secondary,
          onPressed: _saving ? null : () => Navigator.of(context).pop(),
        ),
        UiButton(
          label: 'Guardar cambios',
          expand: true,
          loading: _saving && _changed,
          reason: _changed ? null : 'Sin cambios',
          onPressed: _changed && !_saving && !_protected ? _save : null,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null) ...[
            UiNotice(
              tone: UiTone.error,
              icon: Icons.error_outline_rounded,
              title: 'No se guardó',
              body: _error,
            ),
            const SizedBox(height: 14),
          ],
          if (suspended) ...[
            UiNotice(
              tone: UiTone.error,
              icon: Icons.person_off_outlined,
              title: 'Acceso suspendido',
              body: 'No puede entrar a la clínica. Su historial se conserva.',
              action: _protected
                  ? null
                  : UiButton(
                      label: 'Reactivar acceso',
                      icon: Icons.how_to_reg_outlined,
                      size: UiButtonSize.sm,
                      onPressed: _saving ? null : () => _setStatus('ACTIVE', null),
                    ),
            ),
            const SizedBox(height: 4),
          ],
          if (_protected) ...[
            const UiNotice(
              icon: Icons.shield_outlined,
              body: 'Sólo otra persona titular puede cambiar a una titular.',
            ),
            const SizedBox(height: 4),
          ],
          _Group(
            'Qué hace',
            TeamAreaOptions(
              value: _area,
              onChanged: _protected || _saving ? null : (v) => setState(() => _area = v),
            ),
            top: suspended || _protected ? 18 : 4,
          ),
          _Group(
            'Permisos',
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TeamPermissionPicker(
                  value: _permission,
                  withOwner: widget.actorIsOwner || _m.governanceRole == 'OWNER',
                  onChanged: lockedPermission || _saving
                      ? null
                      : (v) => setState(() => _permission = v),
                ),
                if (widget.soleOwner) ...[
                  const SizedBox(height: 12),
                  UiNotice(
                    icon: Icons.verified_user_outlined,
                    body: widget.isSelf
                        ? 'Eres la única titular. Para cambiar tus permisos, primero haz titular a alguien más.'
                        : 'Es la única titular. Para cambiar sus permisos, primero haz titular a alguien más.',
                  ),
                ],
              ],
            ),
          ),
          if (_changed) ...[
            const SizedBox(height: 18),
            UiField(
              label: 'Motivo del cambio (opcional)',
              controller: _reason,
              help: 'Queda en la auditoría de la clínica.',
              inputFormatters: [LengthLimitingTextInputFormatter(300)],
            ),
          ],
          if (!widget.isSelf && !suspended && !_protected && !widget.soleOwner) ...[
            const SizedBox(height: 26),
            Container(height: 1, color: uiSubtleBorder(c)),
            const SizedBox(height: 16),
            Text('Suspender acceso', style: ui.text.item.copyWith(fontSize: 14)),
            const SizedBox(height: 2),
            Text(
              'Deja de entrar a la clínica hasta que la reactives. No se borra nada.',
              style: ui.text.meta,
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerLeft,
              child: UiPressable(
                onTap: _saving ? null : _suspend,
                semanticLabel: 'Suspender a ${_m.fullName}',
                focusRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.person_off_outlined, size: 18, color: c.danger),
                      const SizedBox(width: 6),
                      Text(
                        'Suspender a $_firstName',
                        style: ui.text.item.copyWith(fontSize: 14, color: c.danger),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Confirma la suspensión. Devuelve el motivo ('' si no se escribió) o null si se mantuvo.
Future<String?> confirmSuspend(BuildContext context, String name) => showUiDialog<String>(
  context: context,
  builder: (_) => _SuspendDialog(name: name),
);

class _SuspendDialog extends StatefulWidget {
  const _SuspendDialog({required this.name});

  final String name;

  @override
  State<_SuspendDialog> createState() => _SuspendDialogState();
}

class _SuspendDialogState extends State<_SuspendDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return UiConfirmDialog(
      title: '¿Suspender a ${widget.name}?',
      body:
          'Deja de entrar a la clínica desde ahora. No se borra nada y puedes reactivarla cuando quieras.',
      content: UiField(
        label: 'Motivo (opcional)',
        controller: _reason,
        hint: 'Queda en la auditoría',
        inputFormatters: [LengthLimitingTextInputFormatter(300)],
      ),
      icon: Icons.person_off_outlined,
      danger: true,
      confirmLabel: 'Suspender acceso',
      keepLabel: 'Mantener acceso',
      onConfirm: () => Navigator.of(context).pop(_reason.text.trim()),
      onKeep: () => Navigator.of(context).pop(),
    );
  }
}
