import 'package:flutter/material.dart';

import '../../../../ui/design_system/design_system.dart';
import '../../../auth/presentation/widgets/sign_in_layout.dart';
import '../../../scheduling/domain/scheduling_models.dart';
import '../../domain/entities/invitation.dart';

/// Nombre de la clínica de la invitación; nunca su id.
String invitationOrganization(Invitation inv) {
  final name = inv.organizationName?.trim();
  return name == null || name.isEmpty ? 'la clínica' : name;
}

/// Rol que ofrece la invitación, traducido («Enfermería», no «NURSE»).
String invitationRole(Invitation inv) =>
    operationalRoleLabels[inv.operationalRole] ??
    governanceRoleLabels[inv.governanceRole] ??
    'Integrante del equipo';

/// «sábado 19 dic»; con el año sólo si no es el actual.
String invitationValidUntil(DateTime at, {DateTime? now}) {
  final local = at.toLocal();
  final text = formatDay(isoDay(local));
  if (local.year != (now ?? DateTime.now()).year) return text;
  return text.substring(0, text.lastIndexOf(' '));
}

/// Saca el código de lo que se pegó: el enlace completo `(…/invitaciones/<código>,` o
/// `…?token=<código>)` o el código solo. `null` si no queda nada.
String? invitationTokenFrom(String input) {
  var text = input.trim();
  if (text.isEmpty) return null;
  final uri = Uri.tryParse(text.replaceFirst('/#/', '/'));
  if (uri != null) {
    final query = uri.queryParameters['token'];
    if (query != null && query.trim().isNotEmpty) return query.trim();
    final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    final i = segments.indexOf('invitaciones');
    if (i >= 0 && i + 1 < segments.length) text = segments[i + 1];
  }
  text = text.replaceAll(RegExp(r'\s'), '');
  return text.isEmpty ? null : text;
}

/// «Te invitaron a `<clínica>»:` qué rol ofrece, para qué correo y hasta cuándo vale, y
/// debajo las acciones (unirse, o ingresar si no hay sesión).
class InvitationOffer extends StatelessWidget {
  const InvitationOffer({
    super.key,
    required this.invitation,
    required this.actions,
    this.verified = false,
    this.notice,
    this.now,
  });

  final Invitation invitation;
  final List<Widget> actions;

  /// El código se pegó a mano y el servidor lo reconoció.
  final bool verified;

  /// Aviso entre la tarjeta y las acciones (p. ej. «Ingresa con … para aceptarla»).
  final Widget? notice;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SignInHeading(
          icon: const UiIconBox(icon: Icons.apartment_rounded, size: 56),
          title: 'Te invitaron a ${invitationOrganization(invitation)}',
          help: const Text('Revisa los datos y únete al equipo.'),
        ),
        if (verified) ...[
          const UiNotice(
            tone: UiTone.success,
            icon: Icons.check_circle_outline_rounded,
            body: 'Código verificado.',
          ),
          const SizedBox(height: 14),
        ],
        InvitationSummary(invitation: invitation, now: now),
        const SizedBox(height: 20),
        if (notice != null) ...[notice!, const SizedBox(height: 10)],
        for (final (i, a) in actions.indexed) ...[if (i > 0) const SizedBox(height: 10), a],
      ],
    );
  }
}

/// Tarjeta con el rol, el correo invitado y la vigencia.
class InvitationSummary extends StatelessWidget {
  const InvitationSummary({super.key, required this.invitation, this.now});

  final Invitation invitation;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final divider = Divider(height: 1, thickness: 1, color: ui.colors.border);
    return UiCard(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Column(
        children: [
          _Row(
            icon: Icons.medical_services_outlined,
            label: 'Tu rol',
            value: invitationRole(invitation),
          ),
          divider,
          _Row(icon: Icons.mail_outline_rounded, label: 'Invitación para', value: invitation.email),
          divider,
          _Row(
            icon: Icons.event_available_outlined,
            label: 'Vale hasta',
            value: invitationValidUntil(invitation.expiresAt, now: now),
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(icon, size: 18, color: ui.colors.textSecondary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: ui.text.meta),
                  Text(
                    value,
                    style: ui.text.support.copyWith(
                      color: ui.colors.text,
                      fontWeight: FontWeight.w600,
                    ),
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

/// La invitación no se pudo abrir: venció, ya se usó o el código no existe.
class InvitationProblem extends StatelessWidget {
  const InvitationProblem({super.key, required this.action, this.detail});

  final Widget action;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SignInHeading(
          icon: const UiIconBox(icon: Icons.link_off_rounded, tone: UiTone.warning, size: 56),
          title: 'Esta invitación ya no sirve',
          help: Text(
            detail ??
                'Puede que haya vencido, que ya se haya usado o que el enlace esté incompleto. '
                    'Pide a la clínica que te la envíe de nuevo.',
          ),
        ),
        action,
      ],
    );
  }
}
