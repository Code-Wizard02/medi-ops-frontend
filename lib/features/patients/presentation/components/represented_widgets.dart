import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart' show LucideIcons;

import '../../../../ui/design_system/design_system.dart';
import '../../domain/patient_models.dart';

/// Lo que el tutor puede hacer por un representado, según sus acciones habilitadas.
bool guardianCan(Guardian g, String action) => g.enabledActions.contains(action);

/// «Ana Expediente» → «Ana».
String firstNameOf(String full) {
  final name = full.trim();
  return name.isEmpty ? 'Representado' : name.split(RegExp(r'\s+')).first;
}

String representedName(Guardian g) => g.patientName.isNotEmpty ? g.patientName : 'Representado';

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

/// «mar 2025».
String _monthYear(DateTime d) => '${_months[d.month - 1]} ${d.year}';

/// «31 dic 2026».
String _dayMonthYear(DateTime d) => '${d.day} ${_months[d.month - 1]} ${d.year}';

/// «Lucía y Mario no tienen citas próximas.»; con muchos, sólo cuántos son.
String withoutAppointmentsText(List<String> names) {
  if (names.length > 3) return 'Otras ${names.length} personas no tienen citas próximas.';
  final list = names.length == 1
      ? names.first
      : '${names.sublist(0, names.length - 1).join(', ')} y ${names.last}';
  return '$list ${names.length == 1 ? 'no tiene' : 'no tienen'} citas próximas.';
}

/// Lo que puedes hacer, en una frase: «Puedes ver y agendar sus citas, ver su expediente…».
String guardianSentence(Guardian g) {
  bool can(String a) => guardianCan(g, a);
  final parts = <String>[
    if (can('manageAppointments'))
      'ver y agendar sus citas'
    else if (can('viewAppointments'))
      'ver sus citas',
    if (can('viewHistory') && can('viewPrescriptions'))
      'ver su expediente y recetas'
    else if (can('viewHistory'))
      'ver su expediente'
    else if (can('viewPrescriptions'))
      'ver sus recetas',
    if (can('approveDoctorAccess')) 'decidir qué médicos lo ven',
    if (can('raisePanicAlert'))
      'pedir ayuda'
    else if (can('receiveNotifications'))
      'recibir sus avisos',
  ];
  if (parts.isEmpty) return 'Aún no puedes hacer nada por esta persona.';
  final last = parts.removeLast();
  return 'Puedes ${parts.isEmpty ? last : '${parts.join(', ')} y $last'}.';
}

/// «Padre o madre · desde mar 2025 · hasta el 31 dic 2026».
String guardianMeta(Guardian g) => [
  relationTypeLabels[g.relationType] ?? g.relationType,
  'desde ${_monthYear(g.since.toLocal())}',
  // Es una fecha, no un instante: se dice tal cual, sin pasarla a la hora local.
  if (g.validUntil != null) 'hasta el ${_dayMonthYear(g.validUntil!)}',
].join(' · ');

/// Las acciones en el orden en que se explican, con su frase y su ícono.
List<(String, String, IconData)> _actions(String name) => [
  ('viewAppointments', 'Ver sus citas', Icons.event_outlined),
  ('manageAppointments', 'Agendar, cambiar o cancelar sus citas', Icons.edit_calendar_outlined),
  ('viewHistory', 'Ver sus notas y signos vitales', Icons.assignment_outlined),
  ('recordVitals', 'Registrar sus signos vitales', Icons.monitor_heart_outlined),
  ('viewPrescriptions', 'Ver sus recetas', Icons.medication_outlined),
  ('approveDoctorAccess', 'Decidir qué médicos ven su expediente', Icons.verified_user_outlined),
  ('receiveNotifications', 'Recibir los avisos de sus citas', Icons.mail_outline_rounded),
  ('raisePanicAlert', 'Pedir ayuda por $name', LucideIcons.siren),
];

/// «Qué puedes hacer por Ana»: lo que sí, lo que no y a quién pedirlo.
Future<void> showGuardianPermissions(BuildContext context, Guardian g) => showUiSheet<void>(
  context: context,
  isScrollControlled: true,
  desktopPlacement: UiSheetPlacement.side,
  builder: (_) => GuardianPermissionsSheet(guardian: g),
);

class GuardianPermissionsSheet extends StatelessWidget {
  const GuardianPermissionsSheet({super.key, required this.guardian});

  final Guardian guardian;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final g = guardian;
    final name = firstNameOf(g.patientName);
    final all = _actions(name);
    final yes = [
      for (final a in all)
        if (guardianCan(g, a.$1)) a,
    ];
    final no = [
      for (final a in all)
        if (!guardianCan(g, a.$1)) a,
    ];
    Widget list(List<(String, String, IconData)> items, {required bool allowed}) => UiItemList(
      children: [
        for (final (_, text, icon) in items)
          UiListItem(
            leading: UiIconBox(
              icon: allowed ? icon : Icons.close_rounded,
              tone: allowed ? UiTone.brand : UiTone.neutral,
              size: 32,
            ),
            title: text,
          ),
      ],
    );
    return UiSheet(
      title: 'Qué puedes hacer por $name',
      subtitle: guardianMeta(g),
      actions: [UiButton(label: 'Entendido', onPressed: () => Navigator.of(context).pop())],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (yes.isEmpty)
            Text('Aún no puedes hacer nada por $name.', style: ui.text.support)
          else
            UiSection(title: 'Puedes', bare: true, child: list(yes, allowed: true)),
          if (no.isNotEmpty) ...[
            const SizedBox(height: 20),
            UiSection(title: 'No puedes', bare: true, child: list(no, allowed: false)),
          ],
          const SizedBox(height: 16),
          Text(
            'Lo decide la clínica de $name. Si necesitas algo más, pídeselo en recepción.',
            style: ui.text.meta,
          ),
        ],
      ),
    );
  }
}

/// Una persona que se puede elegir en «¿Para quién?»; sin [reason] está disponible.
typedef PersonChoice = ({String? id, String name, String detail, String? reason});

/// Hoja «¿Para quién?»: devuelve el id elegido (null es «para mí») o nada si se cancela.
/// Las personas con [PersonChoice.reason] se muestran apagadas con el motivo.
Future<({String? id})?> pickPerson(
  BuildContext context, {
  required String title,
  required List<PersonChoice> people,
  String? subtitle,
  String? footnote,
  String confirm = 'Seguir',
}) => showUiSheet<({String? id})>(
  context: context,
  isScrollControlled: true,
  desktopPlacement: UiSheetPlacement.side,
  builder: (_) => _PickPersonSheet(
    title: title,
    subtitle: subtitle,
    people: people,
    footnote: footnote,
    confirm: confirm,
  ),
);

class _PickPersonSheet extends StatefulWidget {
  const _PickPersonSheet({
    required this.title,
    required this.people,
    required this.confirm,
    this.subtitle,
    this.footnote,
  });

  final String title;
  final String? subtitle;
  final List<PersonChoice> people;
  final String? footnote;
  final String confirm;

  @override
  State<_PickPersonSheet> createState() => _PickPersonSheetState();
}

class _PickPersonSheetState extends State<_PickPersonSheet> {
  late int? _selected = () {
    final i = widget.people.indexWhere((p) => p.reason == null);
    return i < 0 ? null : i;
  }();

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final chosen = _selected;
    return UiSheet(
      title: widget.title,
      subtitle: widget.subtitle,
      actions: [
        UiButton(
          label: 'Cancelar',
          variant: UiButtonVariant.secondary,
          onPressed: () => Navigator.of(context).pop(),
        ),
        UiButton(
          label: widget.confirm,
          onPressed: chosen == null
              ? null
              : () => Navigator.of(context).pop((id: widget.people[chosen].id)),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, p) in widget.people.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: PersonOption(
                name: p.name,
                detail: p.reason ?? p.detail,
                selected: i == chosen,
                enabled: p.reason == null,
                onTap: () => setState(() => _selected = i),
              ),
            ),
          if (widget.footnote != null) ...[
            const SizedBox(height: 4),
            Text(widget.footnote!, style: ui.text.meta),
          ],
        ],
      ),
    );
  }
}

/// Una opción con avatar, como las de «¿Para quién?».
class PersonOption extends StatelessWidget {
  const PersonOption({
    super.key,
    required this.name,
    required this.detail,
    required this.selected,
    required this.onTap,
    this.enabled = true,
  });

  final String name;
  final String detail;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final border = selected ? c.primary : c.border;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      enabled: enabled,
      child: Opacity(
        opacity: enabled ? 1 : 0.55,
        child: UiPressable(
          onTap: enabled ? onTap : null,
          semanticLabel: '$name. $detail',
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: selected ? UiTone.brand.container(c) : c.surface,
              border: Border.all(color: border, width: 1.5),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              children: [
                Container(
                  width: 20,
                  height: 20,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: border, width: 2),
                  ),
                  child: selected
                      ? Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(shape: BoxShape.circle, color: c.primary),
                        )
                      : null,
                ),
                const SizedBox(width: 12),
                UiAvatar(name: name, size: 32, tone: enabled ? UiTone.brand : UiTone.neutral),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: ui.text.item.copyWith(fontSize: 14.5)),
                      Text(detail, style: ui.text.meta),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
