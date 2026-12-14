import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../memberships/domain/entities/membership.dart';
import '../../../memberships/domain/repositories/memberships_repository.dart';
import '../../../memberships/presentation/components/team_labels.dart' show memberSummary;
import '../../../memberships/presentation/components/team_sheets.dart' show inviteEmailError;
import '../../../patients/presentation/components/patient_dialogs.dart' show activeOrganizationId;
import '../../infrastructure/panic_repository.dart';

/// Máximos del servidor (AP-160).
const kPanicMaxMembers = 10;
const kPanicMaxEmails = 5;

/// Quién más recibe un aviso cuando un paciente pide ayuda (AP-136, AP-160). Sólo quien
/// administra la clínica; se abre desde Alertas.
class PanicRecipientsPage extends StatefulWidget {
  const PanicRecipientsPage({super.key, this.organizationId});

  /// Para pruebas; si no, la clínica activa.
  final String? organizationId;

  @override
  State<PanicRecipientsPage> createState() => _PanicRecipientsPageState();
}

class _PanicRecipientsPageState extends State<PanicRecipientsPage> {
  final _repo = serviceLocator<PanicRepository>();
  final _email = TextEditingController();
  String? _org;
  bool _loading = true;
  String? _error;
  String? _emailError;
  bool _saving = false;

  List<Membership> _team = const [];

  /// Elegidos que ya no están activos en el equipo (userId, nombre).
  List<(String, String)> _former = const [];
  Set<String> _members = {};
  List<String> _emails = [];
  Set<String> _savedMembers = {};
  List<String> _savedEmails = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _org = widget.organizationId ?? activeOrganizationId(context);
      if (_org != null) _load();
    });
  }

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final config = await _repo.recipients(_org!);
    final team = await _activeTeam();
    if (!mounted) return;
    setState(() {
      _loading = false;
      switch (config) {
        case Success(value: final c):
          _team = team;
          final active = {for (final m in team) m.userId};
          _former = [
            for (final m in c.members)
              if (!active.contains(m.$1)) m,
          ];
          _savedMembers = {for (final m in c.members) m.$1};
          _savedEmails = [...c.emails];
          _members = {..._savedMembers};
          _emails = [..._savedEmails];
        case FailureResult(failure: final f):
          _error = f.message;
      }
    });
  }

  Future<List<Membership>> _activeTeam() async {
    final repo = serviceLocator<MembershipsRepository>();
    final out = <Membership>[];
    String? next;
    for (var page = 0; page < 10; page++) {
      final r = await repo.getMembers(
        organizationId: _org!,
        status: 'ACTIVE',
        limit: 100,
        nextToken: next,
      );
      if (r case Success(value: final list)) {
        out.addAll(list.items);
        next = list.nextToken;
      } else {
        break;
      }
      if (next == null) break;
    }
    out.sort((a, b) => _name(a).toLowerCase().compareTo(_name(b).toLowerCase()));
    return out;
  }

  static String _name(Membership m) => m.fullName.isEmpty ? m.email : m.fullName;

  bool get _changed =>
      _members.length != _savedMembers.length ||
      !_members.containsAll(_savedMembers) ||
      _emails.length != _savedEmails.length ||
      !_emails.every(_savedEmails.contains);

  void _toggle(String userId) => setState(() {
    if (_members.contains(userId)) {
      _members.remove(userId);
    } else if (_members.length < kPanicMaxMembers) {
      _members.add(userId);
    }
  });

  /// Agrega el correo escrito; devuelve false si no es válido.
  bool _addEmail() {
    final raw = _email.text.trim().toLowerCase();
    final error = raw.isEmpty
        ? 'Escribe un correo.'
        : inviteEmailError(raw) ??
              (_emails.contains(raw) ? 'Ese correo ya está en la lista.' : null);
    setState(() {
      _emailError = error;
      if (error == null) {
        _emails.add(raw);
        _email.clear();
      }
    });
    return error == null;
  }

  Future<void> _save() async {
    // Un correo escrito y sin agregar cuenta: se agrega antes de guardar.
    if (_email.text.trim().isNotEmpty && !_addEmail()) return;
    setState(() => _saving = true);
    final result = await _repo.setRecipients(
      _org!,
      memberUserIds: _members.toList(),
      emails: _emails,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    switch (result) {
      case Success(value: final c):
        setState(() {
          _savedMembers = {for (final m in c.members) m.$1};
          _savedEmails = [...c.emails];
          _members = {..._savedMembers};
          _emails = [..._savedEmails];
        });
        showUiToast(context, 'Guardaste quién recibe los avisos');
      case FailureResult(failure: final f):
        showUiToast(
          context,
          'No se guardaron los avisos',
          subtitle: f.message,
          icon: Icons.error_outline_rounded,
          tone: UiTone.error,
        );
    }
  }

  void _back() => context.canPop() ? context.pop() : context.go('/alertas');

  @override
  Widget build(BuildContext context) {
    final header = UiSubpageHeader(
      title: 'Avisos de alertas',
      subtitle: 'Quién más se entera cuando un paciente pide ayuda.',
      backLabel: 'Alertas',
      onBack: _back,
    );
    final Widget body;
    if (_loading) {
      body = const Column(
        children: [
          SizedBox(height: 80, child: UiShimmer(radius: 16)),
          SizedBox(height: 24),
          SizedBox(height: 300, child: UiShimmer(radius: 20)),
        ],
      );
    } else if (_error != null) {
      body = UiEmptyState(
        icon: Icons.cloud_off_outlined,
        title: 'No pudimos leer los avisos',
        body: _error,
        action: UiButton(label: 'Reintentar', variant: UiButtonVariant.secondary, onPressed: _load),
      );
    } else {
      body = _content(context);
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

  Widget _content(BuildContext context) {
    final ui = context.ui;
    final full = _members.length >= kPanicMaxMembers;
    final emailsFull = _emails.length >= kPanicMaxEmails;
    Widget count(int n, int max) =>
        Text('$n de $max', style: ui.text.meta.copyWith(fontWeight: FontWeight.w700));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const UiIconBox(icon: Icons.notification_important_outlined, tone: UiTone.error),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Les llega un correo o WhatsApp con cada alerta. Los tutores con avisos '
                'activados siempre se enteran. Recibir avisos no da acceso a la bandeja de '
                'alertas.',
                style: ui.text.support,
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        UiSection(
          title: 'Del equipo',
          action: count(_members.length, kPanicMaxMembers),
          bare: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (full) ...[
                const UiNotice(
                  icon: Icons.info_outline_rounded,
                  body: 'Llegaste al máximo de 10. Quita a alguien para elegir a otra persona.',
                ),
                const SizedBox(height: 12),
              ],
              UiItemList(
                children: [
                  for (final m in _team)
                    _PersonRow(
                      name: _name(m),
                      detail: memberSummary(m),
                      selected: _members.contains(m.userId),
                      locked: full && !_members.contains(m.userId),
                      onTap: _saving ? null : () => _toggle(m.userId),
                    ),
                  for (final (id, name) in _former)
                    _PersonRow(
                      name: name.isEmpty ? 'Persona sin nombre' : name,
                      detail: 'Ya no está activa en el equipo',
                      selected: _members.contains(id),
                      locked: full && !_members.contains(id),
                      onTap: _saving ? null : () => _toggle(id),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 28),
        UiSection(
          title: 'Otros correos',
          action: count(_emails.length, kPanicMaxEmails),
          bare: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Por ejemplo, el de guardia o el de la dirección médica.', style: ui.text.meta),
              const SizedBox(height: 10),
              if (_emails.isNotEmpty) ...[
                UiItemList(
                  children: [
                    for (final e in _emails)
                      UiListItem(
                        title: e,
                        trailing: UiPressable(
                          onTap: _saving ? null : () => setState(() => _emails.remove(e)),
                          semanticLabel: 'Quitar $e',
                          focusRadius: BorderRadius.circular(18),
                          child: SizedBox(
                            width: 36,
                            height: 36,
                            child: Icon(
                              Icons.close_rounded,
                              size: 20,
                              color: ui.colors.textSecondary,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: UiField(
                      label: 'Agregar correo',
                      controller: _email,
                      hint: 'nombre@correo.com',
                      enabled: !emailsFull && !_saving,
                      error: _emailError,
                      help: emailsFull
                          ? 'Llegaste al máximo de 5. Quita uno para agregar otro.'
                          : null,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.done,
                      inputFormatters: [LengthLimitingTextInputFormatter(254)],
                      onSubmitted: (_) => _addEmail(),
                      onChanged: (_) => setState(() => _emailError = null),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(top: 27),
                    child: UiButton(
                      label: 'Agregar',
                      icon: Icons.add_rounded,
                      variant: UiButtonVariant.secondary,
                      onPressed: emailsFull || _saving ? null : _addEmail,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 28),
        UiButton(
          label: 'Guardar',
          expand: true,
          loading: _saving,
          reason: _changed || _email.text.trim().isNotEmpty ? null : 'Sin cambios',
          onPressed: (_changed || _email.text.trim().isNotEmpty) && !_saving ? _save : null,
        ),
      ],
    );
  }
}

class _PersonRow extends StatelessWidget {
  const _PersonRow({
    required this.name,
    required this.detail,
    required this.selected,
    required this.locked,
    required this.onTap,
  });

  final String name;
  final String detail;
  final bool selected;

  /// Ya hay 10: no se puede marcar.
  final bool locked;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return Opacity(
      opacity: locked ? 0.55 : 1,
      child: UiPressable(
        onTap: locked ? null : onTap,
        scale: 1,
        checked: selected,
        semanticLabel: '$name. $detail',
        child: ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                UiAvatar(name: name, size: 38, tone: selected ? UiTone.brand : UiTone.neutral),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: ui.text.item),
                      Text(detail, style: ui.text.support),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                UiCheckBox(value: selected, enabled: !locked),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
