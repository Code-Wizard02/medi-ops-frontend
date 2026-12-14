import 'package:flutter/material.dart';

import '../../../../ui/design_system/design_system.dart';
import '../../domain/entities/membership.dart';
import '../components/team_labels.dart';

/// Personas de la clínica: chips por área, las activas y, aparte, las suspendidas.
/// Si sólo está quien administra, explica cómo invitar.
class TeamPeopleView extends StatefulWidget {
  const TeamPeopleView({
    super.key,
    required this.members,
    required this.selfId,
    required this.onInvite,
    required this.onOpen,
    this.now,
  });

  final List<Membership> members;
  final String selfId;
  final VoidCallback onInvite;
  final ValueChanged<Membership> onOpen;
  final DateTime? now;

  @override
  State<TeamPeopleView> createState() => _TeamPeopleViewState();
}

class _TeamPeopleViewState extends State<TeamPeopleView> {
  /// Área elegida en los chips; null = todas.
  String? _area;

  @override
  Widget build(BuildContext context) {
    final now = widget.now ?? DateTime.now();
    final active = widget.members.where((m) => m.status != 'SUSPENDED').toList()
      // Las nuevas primero, para que se vean al volver.
      ..sort((a, b) {
        final na = isNewMember(a, now), nb = isNewMember(b, now);
        if (na != nb) return na ? -1 : 1;
        return 0;
      });
    final suspended = widget.members.where((m) => m.status == 'SUSPENDED').toList();
    final alone = active.where((m) => m.userId != widget.selfId).isEmpty;
    final counts = {
      for (final a in teamAreaOrder) a: active.where((m) => m.operationalRole == a).length,
    };
    final area = counts[_area] == 0 ? null : _area;
    final shown = area == null ? active : active.where((m) => m.operationalRole == area).toList();

    final list = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (alone) ...[
          UiItemList(children: [for (final m in active) _row(m, now)]),
          const SizedBox(height: 16),
          _Invite(onInvite: widget.onInvite),
        ] else ...[
          _AreaChips(
            total: active.length,
            counts: counts,
            selected: area,
            onSelect: (a) => setState(() => _area = a),
          ),
          const SizedBox(height: 12),
          UiItemList(children: [for (final m in shown) _row(m, now)]),
        ],
        if (suspended.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text(
            'Suspendidas · ${suspended.length}',
            style: context.ui.text.item.copyWith(fontSize: 15),
          ),
          const SizedBox(height: 4),
          Text(
            'No pueden entrar a la clínica. Su historial se conserva.',
            style: context.ui.text.meta,
          ),
          const SizedBox(height: 12),
          UiItemList(children: [for (final m in suspended) _row(m, now)]),
        ],
      ],
    );

    if (!context.uiWide) return list;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: list),
          ),
        ),
        const SizedBox(width: 24),
        const SizedBox(width: 340, child: TeamPermissionsGuide()),
      ],
    );
  }

  Widget _row(Membership m, DateTime now) {
    final c = context.ui.colors;
    final self = m.userId == widget.selfId;
    final suspended = m.status == 'SUSPENDED';
    final fresh = isNewMember(m, now) && !self;
    final item = UiListItem(
      leading: UiAvatar(
        name: m.fullName,
        tone: suspended
            ? UiTone.neutral
            : self
            ? UiTone.brand
            : UiTone.info,
      ),
      title: m.fullName,
      detail: memberSummary(m),
      meta: m.email,
      trailing: suspended
          ? const UiStatusChip('Suspendida', tone: UiTone.error)
          : fresh
          ? const UiStatusChip('Nueva', tone: UiTone.info)
          : self
          ? const UiStatusChip('Tú')
          : null,
      chevron: true,
      onTap: () => widget.onOpen(m),
    );
    if (fresh) return ColoredBox(color: UiTone.brand.container(c), child: item);
    if (suspended) return Opacity(opacity: 0.8, child: item);
    return item;
  }
}

class _AreaChips extends StatelessWidget {
  const _AreaChips({
    required this.total,
    required this.counts,
    required this.selected,
    required this.onSelect,
  });

  final int total;
  final Map<String, int> counts;
  final String? selected;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    final options = <(String?, String, int)>[
      (null, 'Todas', total),
      for (final a in teamAreaOrder)
        if (counts[a]! > 0) (a, teamAreas[a]!.label, counts[a]!),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          for (final (id, label, n) in options) ...[
            if (id != null) const SizedBox(width: 6),
            _Chip(label: label, count: n, on: id == selected, onTap: () => onSelect(id)),
          ],
        ],
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.label, required this.count, required this.on, required this.onTap});

  final String label;
  final int count;
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    return Semantics(
      selected: on,
      button: true,
      label: '$label, $count',
      excludeSemantics: true,
      child: UiPressable(
        onTap: onTap,
        focusRadius: ui.shape.pillRadius,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            color: on ? UiTone.brand.container(c) : c.surface,
            borderRadius: ui.shape.pillRadius,
            border: Border.all(color: on ? c.primary : c.border, width: on ? 1.4 : 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: ui.text.meta.copyWith(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: on ? c.primary : c.text,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '$count',
                style: ui.text.meta.copyWith(
                  fontWeight: FontWeight.w800,
                  color: on ? c.primary : c.textTertiary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Sin nadie más: cómo funciona invitar.
class _Invite extends StatelessWidget {
  const _Invite({required this.onInvite});

  final VoidCallback onInvite;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    const steps = [
      'Escribe su correo y elige qué hará.',
      'Le llega un enlace para unirse; vence en 7 días.',
      'Al aceptar, aparece aquí con la etiqueta «Nueva».',
    ];
    return UiCard(
      padding: EdgeInsets.all(context.uiWide ? 24 : 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const UiIconBox(icon: Icons.group_outlined, size: 44),
          const SizedBox(height: 12),
          Text('Aún no invitas a nadie', style: ui.text.section),
          const SizedBox(height: 4),
          Text(
            'Suma a quien atiende, a enfermería o a recepción. Cada quien entra con su propia cuenta.',
            style: context.ui.text.body.copyWith(color: uiBodyText(context.ui.colors)),
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < steps.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 22,
                    height: 22,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: UiTone.brand.container(c),
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '${i + 1}',
                      style: ui.text.meta.copyWith(color: c.primary, fontWeight: FontWeight.w800),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(steps[i], style: ui.text.meta.copyWith(fontSize: 13.5))),
                ],
              ),
            ),
          const SizedBox(height: 8),
          UiButton(
            label: 'Invitar a alguien',
            icon: Icons.person_add_alt_rounded,
            expand: !context.uiWide,
            onPressed: onInvite,
          ),
        ],
      ),
    );
  }
}

/// Qué permite cada permiso (al lado de la lista en ventanas anchas).
class TeamPermissionsGuide extends StatelessWidget {
  const TeamPermissionsGuide({super.key});

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return UiSection(
      title: 'Quién puede qué',
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final id in teamPermissionOrder) ...[
              Text(teamPermissions[id]!.label, style: ui.text.item.copyWith(fontSize: 14)),
              Text(teamPermissions[id]!.detail, style: ui.text.meta),
              const SizedBox(height: 12),
            ],
            Container(height: 1, color: uiSubtleBorder(ui.colors)),
            const SizedBox(height: 10),
            Text(
              'Los expedientes sólo los ven Medicina y Enfermería, aunque tengas administración.',
              style: ui.text.meta,
            ),
          ],
        ),
      ),
    );
  }
}
