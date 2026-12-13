import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../clinical/presentation/components/clinical_dialogs.dart'
    show RadioCard, momentLabel, openSignedUrl;
import '../../../organizations/presentation/cubits/organizations_cubit.dart';
import '../../../organizations/presentation/cubits/organizations_state.dart';
import '../../../patients/presentation/components/patient_dialogs.dart' show activeOrganizationId;
import '../../../scheduling/domain/scheduling_models.dart' show formatDay, isoDay;
import '../../domain/prescription_models.dart';
import '../../infrastructure/prescriptions_repository.dart';
import '../components/prescription_widgets.dart' show medicationName;

/// Recetas que firmó el médico en la organización activa (HU-040, AP-92).
///
/// El periodo va junto al título como un solo control y el estado en segmentos; la lista
/// se agrupa por día y cada receta lleva al paciente como título. No abre expedientes: el
/// nombre es el que quedó en la receta.
class IssuedPrescriptionsPage extends StatelessWidget {
  const IssuedPrescriptionsPage({super.key, this.now});

  /// Para pruebas: la hora «actual».
  final DateTime Function()? now;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<OrganizationsCubit, OrganizationsState>(
      builder: (context, _) {
        final org = activeOrganizationId(context);
        if (org == null) return const Center(child: CircularProgressIndicator());
        return _IssuedView(key: ValueKey(org), organizationId: org, now: now);
      },
    );
  }
}

/// Días, como se lee en el botón ancho, en el angosto y dentro de una frase.
const _periods = [
  (30, 'Últimos 30 días', '30 días', 'los últimos 30 días'),
  (90, 'Últimos 90 días', '90 días', 'los últimos 90 días'),
  (365, 'Último año', '1 año', 'el último año'),
];

enum _Status { all, emitted, cancelled }

const _statusParam = {
  _Status.all: null,
  _Status.emitted: 'EMITTED',
  _Status.cancelled: 'CANCELLED',
};

class _IssuedView extends StatefulWidget {
  const _IssuedView({super.key, required this.organizationId, this.now});

  final String organizationId;
  final DateTime Function()? now;

  @override
  State<_IssuedView> createState() => _IssuedViewState();
}

class _IssuedViewState extends State<_IssuedView> {
  final _repo = serviceLocator<PrescriptionsRepository>();
  int _days = 30;
  _Status _status = _Status.all;
  List<Prescription> _items = const [];
  String? _next;
  String? _error;
  bool _loading = true;
  bool _loadingMore = false;

  /// Sube con cada filtro, para descartar respuestas de un filtro anterior.
  int _req = 0;

  DateTime get _now => widget.now?.call() ?? DateTime.now();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool more = false}) async {
    final req = more ? _req : ++_req;
    setState(() {
      if (more) {
        _loadingMore = true;
      } else {
        _loading = true;
        _error = null;
      }
    });
    final now = _now;
    final result = await _repo.issued(
      widget.organizationId,
      from: now.subtract(Duration(days: _days)),
      to: now,
      status: _statusParam[_status],
      nextToken: more ? _next : null,
    );
    if (!mounted || req != _req) return;
    setState(() {
      _loading = false;
      _loadingMore = false;
      switch (result) {
        case Success(value: final page):
          _items = more ? [..._items, ...page.items] : page.items;
          _next = page.nextToken;
        case FailureResult(failure: final f):
          if (more) {
            showUiToast(context, f.message, tone: UiTone.error, icon: Icons.error_outline_rounded);
          } else {
            _error = f.message;
            _items = const [];
            _next = null;
          }
      }
    });
  }

  void _setDays(int days) {
    if (days == _days) return;
    _days = days;
    _load();
  }

  Future<void> _pickPeriod() async {
    final days = await showUiSheet<int>(
      context: context,
      builder: (context) => UiSheet(
        title: 'Periodo',
        subtitle: 'Recetas que emitiste en…',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, (d, label, _, _)) in _periods.indexed) ...[
              if (i > 0) const SizedBox(height: 8),
              RadioCard(
                title: label,
                selected: d == _days,
                onTap: () => Navigator.of(context).pop(d),
              ),
            ],
          ],
        ),
      ),
    );
    if (days != null && mounted) _setDays(days);
  }

  String? get _organizationName {
    final auth = context.read<AuthCubit>().state;
    if (auth is! Authenticated) return null;
    return auth.profile.memberships
        .where((m) => m.organizationId == widget.organizationId)
        .firstOrNull
        ?.name;
  }

  /// «Hoy · sábado 12 dic», «Ayer · viernes 11 dic» o «Jueves 10 dic».
  String _dayLabel(DateTime d, DateTime now) {
    final day = DateTime(d.year, d.month, d.day);
    final today = DateTime(now.year, now.month, now.day);
    var text = formatDay(isoDay(day));
    if (day.year == now.year) text = text.substring(0, text.lastIndexOf(' '));
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'Hoy · $text';
    if (diff == 1) return 'Ayer · $text';
    return text[0].toUpperCase() + text.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final wide = context.uiWide;
    final pad = context.uiPagePad;
    final now = _now;
    final period = _periods.firstWhere((p) => p.$1 == _days);
    final orgName = _organizationName;
    Widget limit(Widget child) => Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: wide ? 860 : double.infinity),
        child: child,
      ),
    );

    final Widget body;
    if (_loading) {
      body = const Padding(
        padding: EdgeInsets.all(32),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (_error != null) {
      body = UiNotice(
        tone: UiTone.error,
        icon: Icons.error_outline_rounded,
        title: 'No pudimos cargar tus recetas',
        body: _error,
        action: UiButton(
          label: 'Reintentar',
          size: UiButtonSize.sm,
          variant: UiButtonVariant.secondary,
          onPressed: _load,
        ),
      );
    } else if (_items.isEmpty) {
      final wider = _periods.where((p) => p.$1 > _days).firstOrNull;
      body = UiCard(
        child: UiEmptyState(
          icon: Icons.medication_outlined,
          title: switch (_status) {
            _Status.all => 'Sin recetas en ${period.$4}',
            _Status.emitted => 'Sin recetas vigentes en ${period.$4}',
            _Status.cancelled => 'Sin recetas canceladas en ${period.$4}',
          },
          body: 'Las recetas se emiten desde la ficha del paciente, en «Tratamiento».',
          action: wider == null
              ? null
              : UiButton(
                  label: 'Ver ${wider.$4}',
                  icon: Icons.date_range_rounded,
                  variant: UiButtonVariant.secondary,
                  onPressed: () => _setDays(wider.$1),
                ),
        ),
      );
    } else {
      // Agrupadas por día, en el orden en que llegan (de la más reciente a la más antigua).
      final groups = <(DateTime, List<Prescription>)>[];
      for (final rx in _items) {
        final at = (rx.issuedAt ?? now).toLocal();
        final day = DateTime(at.year, at.month, at.day);
        if (groups.isNotEmpty && groups.last.$1 == day) {
          groups.last.$2.add(rx);
        } else {
          groups.add((day, [rx]));
        }
      }
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, (day, list)) in groups.indexed) ...[
            if (i > 0) const SizedBox(height: 24),
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                _dayLabel(day, now).toUpperCase(),
                style: ui.text.meta.copyWith(fontWeight: FontWeight.w700, letterSpacing: 0.3),
              ),
            ),
            UiItemList(
              children: [for (final rx in list) _IssuedItem(rx: rx, repo: _repo, now: now)],
            ),
          ],
          if (_next != null) ...[
            const SizedBox(height: 16),
            Center(
              child: UiButton(
                label: 'Cargar más',
                variant: UiButtonVariant.secondary,
                size: UiButtonSize.sm,
                loading: _loadingMore,
                onPressed: _loadingMore ? null : () => _load(more: true),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Text('Son informativas, sin validez oficial.', style: ui.text.meta),
        ],
      );
    }

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 40),
        children: [
          // El encabezado trae su propio margen: mide lo que la lista más los márgenes.
          Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxWidth: wide ? 860 + 2 * pad : double.infinity),
              child: UiScreenHeader(
                title: 'Recetas emitidas',
                subtitle: orgName == null ? 'Las que firmaste' : 'Las que firmaste en $orgName',
                titleSize: wide ? 28 : 24,
                actions: [_PeriodButton(label: wide ? period.$2 : period.$3, onTap: _pickPeriod)],
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: pad),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: wide ? 480 : double.infinity),
                    child: UiSegmentedToggle<_Status>.raised(
                      segments: const [
                        UiSegment(value: _Status.all, label: 'Todas'),
                        UiSegment(value: _Status.emitted, label: 'Vigentes'),
                        UiSegment(value: _Status.cancelled, label: 'Canceladas'),
                      ],
                      value: _status,
                      onChanged: (s) {
                        if (s == _status) return;
                        _status = s;
                        _load();
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                limit(body),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// «Últimos 30 días ▾»: abre las opciones de periodo.
class _PeriodButton extends StatelessWidget {
  const _PeriodButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    return UiPressable(
      onTap: onTap,
      semanticLabel: 'Periodo: $label',
      focusRadius: BorderRadius.circular(999),
      child: ExcludeSemantics(
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: c.border),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.date_range_rounded, size: 18, color: c.primary),
              const SizedBox(width: 8),
              Text(label, style: ui.typography.strong(14, color: c.text)),
              const SizedBox(width: 6),
              Icon(Icons.expand_more_rounded, size: 18, color: c.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}

/// Una receta emitida: el paciente, los medicamentos, la hora y el código.
class _IssuedItem extends StatelessWidget {
  const _IssuedItem({required this.rx, required this.repo, required this.now});

  final Prescription rx;
  final PrescriptionsRepository repo;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final at = rx.issuedAt?.toLocal();
    final clock = at == null
        ? ''
        : '${at.hour.toString().padLeft(2, '0')}:${at.minute.toString().padLeft(2, '0')} · ';
    final name = rx.patientName.isNotEmpty ? rx.patientName : 'Paciente';
    String? cancelled;
    if (rx.isCancelled) {
      final c = rx.cancelledAt?.toLocal();
      final sameDay =
          c != null && at != null && c.year == at.year && c.month == at.month && c.day == at.day;
      cancelled = [
        c == null
            ? 'Cancelada'
            : sameDay
            ? 'Cancelada a las ${c.hour.toString().padLeft(2, '0')}:${c.minute.toString().padLeft(2, '0')}'
            : 'Cancelada ${momentLabel(c, now)}',
        if ((rx.cancelReason ?? '').isNotEmpty) '«${rx.cancelReason}»',
      ].join(' · ');
    }
    return UiListItem(
      leading: UiAvatar(name: name, size: 40, tone: rx.isCancelled ? UiTone.neutral : UiTone.brand),
      title: name,
      trailing: rx.isCancelled
          ? const UiStatusChip('Cancelada')
          : const UiStatusChip('Vigente', tone: UiTone.success),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 2,
        children: [
          Text(
            rx.medications.map(medicationName).join(', '),
            style: ui.text.support.copyWith(color: ui.colors.text),
          ),
          if (cancelled != null) Text(cancelled, style: ui.text.support),
        ],
      ),
      // El código no se parte en el guion.
      meta: '${clock}Código ${rx.code.replaceAll('-', '‑')}',
      footer: [
        UiButton(
          label: 'Ver PDF',
          icon: Icons.description_outlined,
          variant: UiButtonVariant.secondary,
          size: UiButtonSize.sm,
          onPressed: () =>
              openSignedUrl(context, repo.pdf(rx.organizationId, rx.patientId, rx.prescriptionId)),
        ),
        UiButton(
          label: 'Ver paciente',
          icon: Icons.person_outline_rounded,
          variant: UiButtonVariant.text,
          size: UiButtonSize.sm,
          onPressed: () => context.push('/patients/${rx.patientId}', extra: 'Recetas'),
        ),
      ],
    );
  }
}
