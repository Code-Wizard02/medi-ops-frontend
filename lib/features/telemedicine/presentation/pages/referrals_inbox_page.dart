import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../organizations/presentation/cubits/organizations_cubit.dart';
import '../../../organizations/presentation/cubits/organizations_state.dart';
import '../../../patients/presentation/components/patient_dialogs.dart'
    show activeOrganizationId, toast;
import '../../domain/telemedicine_models.dart';
import '../../infrastructure/telemedicine_repository.dart';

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

/// «4 dic».
String _day(DateTime? d) => d == null ? '' : '${d.day} ${_months[d.month - 1]}';

String _two(int n) => n.toString().padLeft(2, '0');

/// «hoy, 15:31», «ayer, 18:05», «25 nov, 10:12».
String _asked(DateTime? d, DateTime now) {
  if (d == null) return '';
  final at = '${_two(d.hour)}:${_two(d.minute)}';
  if (DateUtils.isSameDay(d, now)) return 'hoy, $at';
  if (DateUtils.isSameDay(d, now.subtract(const Duration(days: 1)))) return 'ayer, $at';
  return '${_day(d)}, $at';
}

/// Qué deja ver cada alcance y qué no.
(String, String) _scope(String scope) => switch (scope) {
  'COMPLETO' => ('Expediente completo', 'Notas, signos vitales y recetas'),
  'SIGNOS_VITALES' => ('Signos vitales', 'Sin notas ni recetas'),
  _ => ('Notas clínicas', 'Sin signos ni recetas'),
};

String _first(String name) => name.trim().split(' ').first;

String _patient(Referral r) => r.patientName.isNotEmpty ? r.patientName : r.patientId;

/// Bandeja de interconsultas del médico receptor en la organización activa (HU-037, AP-85).
///
/// «Por responder» y «En curso». Hasta aceptar no ve el expediente; después, sólo lo lee
/// hasta que cierre con su conclusión o la interconsulta venza. En ventana ancha el detalle
/// va a la derecha; en el teléfono, en su propia pantalla.
class ReferralsInboxPage extends StatelessWidget {
  const ReferralsInboxPage({super.key, this.repository});

  final TelemedicineRepository? repository;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<OrganizationsCubit, OrganizationsState>(
      builder: (context, _) {
        final org = activeOrganizationId(context);
        if (org == null) return const Center(child: CircularProgressIndicator());
        return _Inbox(
          key: ValueKey(org),
          org: org,
          repo: repository ?? serviceLocator<TelemedicineRepository>(),
        );
      },
    );
  }
}

class _Inbox extends StatefulWidget {
  const _Inbox({super.key, required this.org, required this.repo});

  final String org;
  final TelemedicineRepository repo;

  @override
  State<_Inbox> createState() => _InboxState();
}

class _InboxState extends State<_Inbox> {
  List<Referral> _items = const [];
  String? _error;
  bool _loaded = false;
  String? _selected;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final result = await widget.repo.inbox(widget.org);
    if (!mounted) return;
    setState(() {
      switch (result) {
        case Success(value: final page):
          _items = page.items.where((r) => r.isPending || r.isAccepted).toList();
          _error = null;
          _loaded = true;
        case FailureResult(failure: final f):
          _error = f.message;
      }
    });
  }

  void _open(Referral r) {
    if (context.uiWide) {
      setState(() => _selected = r.referralId);
      return;
    }
    context.push<bool>('/interconsultas/${r.referralId}', extra: r).then((_) {
      if (mounted) _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final wide = context.uiWide;
    final pad = context.uiPagePad;
    final now = DateTime.now();
    final pending = _items.where((r) => r.isPending).toList();
    final ongoing = _items.where((r) => r.isAccepted).toList();
    final selected = _items.where((r) => r.referralId == _selected).firstOrNull;

    Widget section(String title, List<Referral> items) => UiSection(
      title: '$title · ${items.length}',
      bare: true,
      child: UiItemList(
        children: [
          for (final r in items)
            _ReferralRow(
              referral: r,
              now: now,
              selected: wide && r.referralId == _selected,
              onTap: () => _open(r),
            ),
        ],
      ),
    );

    final List<Widget> body;
    if (!_loaded && _error == null) {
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
          title: 'No pudimos abrir tus interconsultas',
          body: _error!,
          action: UiButton(
            label: 'Reintentar',
            icon: Icons.refresh_rounded,
            variant: UiButtonVariant.secondary,
            onPressed: () {
              setState(() => _error = null);
              _load();
            },
          ),
        ),
      ];
    } else if (_items.isEmpty) {
      body = const [
        UiCard(
          child: UiEmptyState(
            icon: Icons.forum_outlined,
            title: 'No tienes interconsultas por responder',
            body: 'Cuando otro médico de la clínica te pida una segunda opinión, aparecerá aquí.',
          ),
        ),
      ];
    } else {
      body = [
        if (pending.isNotEmpty) section('Por responder', pending),
        if (pending.isNotEmpty && ongoing.isNotEmpty) const SizedBox(height: 24),
        if (ongoing.isNotEmpty) section('En curso', ongoing),
        const SizedBox(height: 16),
        Text(
          'Las que cierras o rechazas salen de aquí; la conclusión queda en el expediente del '
          'paciente.',
          style: ui.text.meta,
        ),
      ];
    }

    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Interconsultas', style: ui.text.screen.copyWith(fontSize: wide ? 28 : 24)),
        const SizedBox(height: 4),
        Text(
          pending.isEmpty
              ? 'Te las piden otros médicos de la clínica'
              : '${pending.length} por responder · te las piden otros médicos de la clínica',
          style: ui.text.support,
        ),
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
                        ? (_items.isEmpty
                              ? const SizedBox.shrink()
                              : const UiCard(
                                  child: Padding(
                                    padding: EdgeInsets.symmetric(vertical: 24),
                                    child: UiEmptyState(
                                      icon: Icons.forum_outlined,
                                      title: 'Elige una interconsulta',
                                      body:
                                          'Aquí verás lo que te piden, qué podrás ver y hasta '
                                          'cuándo.',
                                    ),
                                  ),
                                ))
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      _patient(selected),
                                      style: ui.text.section.copyWith(fontSize: 22),
                                    ),
                                  ),
                                  UiPressable(
                                    onTap: () => setState(() => _selected = null),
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
                              ReferralDetail(
                                key: ValueKey('${selected.referralId}#${selected.status}'),
                                org: widget.org,
                                referral: selected,
                                repo: widget.repo,
                                now: now,
                                onChanged: (updated) {
                                  if (!updated.isPending && !updated.isAccepted) {
                                    setState(() => _selected = null);
                                  }
                                  _load();
                                },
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

class _ReferralRow extends StatelessWidget {
  const _ReferralRow({
    required this.referral,
    required this.now,
    required this.onTap,
    this.selected = false,
  });

  final Referral referral;
  final DateTime now;
  final VoidCallback onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final r = referral;
    final row = UiListItem(
      leading: UiAvatar(
        name: _patient(r),
        size: 40,
        tone: r.isPending ? UiTone.warning : UiTone.brand,
      ),
      title: _patient(r),
      body: Text(
        r.reason,
        style: ui.text.support.copyWith(color: uiBodyText(ui.colors), fontWeight: FontWeight.w500),
      ),
      meta: r.isPending
          ? 'De ${r.requesterLabel} · ${_asked(r.createdAt, now)} · '
                '${_scope(r.scope).$1.toLowerCase()}'
          : 'De ${r.requesterLabel} · la lees hasta el ${_day(r.expiresAt)}',
      chevron: true,
      onTap: onTap,
    );
    if (!selected) return row;
    return Stack(
      children: [
        Positioned.fill(child: ColoredBox(color: ui.colors.surfaceAlt)),
        row,
        Positioned(
          left: 0,
          top: 0,
          bottom: 0,
          child: Container(width: 3, color: ui.colors.primary),
        ),
      ],
    );
  }
}

/// Lo que te pide la interconsulta, qué podrás ver y hasta cuándo, con aceptar, rechazar y
/// cerrar. Igual en la subpantalla del teléfono y en el panel de la ventana ancha.
class ReferralDetail extends StatefulWidget {
  const ReferralDetail({
    super.key,
    required this.org,
    required this.referral,
    required this.repo,
    required this.now,
    required this.onChanged,
  });

  final String org;
  final Referral referral;
  final TelemedicineRepository repo;
  final DateTime now;
  final ValueChanged<Referral> onChanged;

  @override
  State<ReferralDetail> createState() => _ReferralDetailState();
}

class _ReferralDetailState extends State<ReferralDetail> {
  String? _busy;

  Referral get _r => widget.referral;

  Future<void> _run(String what, Future<AppResult<Referral>> request, String ok) async {
    setState(() => _busy = what);
    final result = await request;
    if (!mounted) return;
    setState(() => _busy = null);
    switch (result) {
      case Success(value: final updated):
        toast(context, ok);
        widget.onChanged(updated);
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
  }

  Future<void> _accept() => _run(
    'accept',
    widget.repo.accept(widget.org, _r.patientId, _r.referralId),
    'Aceptaste. Puedes leer las notas de ${_first(_patient(_r))} hasta el ${_day(_r.expiresAt)}.',
  );

  Future<void> _reject() async {
    final reason = await showUiSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _TextSheet(
        title: 'Rechazar la interconsulta',
        subtitle: '${_patient(_r)} · de ${_r.requesterLabel}',
        label: 'Por qué la rechazas',
        hint: 'Por ejemplo, no es de mi especialidad',
        help: '${_r.requesterLabel} lo leerá. 5 letras o más.',
        minimum: 5,
        keepLabel: 'Volver',
        confirmLabel: 'Rechazar',
        danger: true,
      ),
    );
    if (reason == null || !mounted) return;
    await _run(
      'reject',
      widget.repo.reject(widget.org, _r.patientId, _r.referralId, reason),
      'Rechazaste la interconsulta. ${_r.requesterLabel} verá tu motivo.',
    );
  }

  Future<void> _close() async {
    final conclusion = await showUiSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _TextSheet(
        title: 'Cerrar con conclusión',
        subtitle: _patient(_r),
        label: 'Tu conclusión',
        hint: 'Qué recomiendas y por qué',
        help: 'La leen ${_r.requesterLabel} y quien vea el expediente. 10 letras o más.',
        minimum: 10,
        lines: 4,
        keepLabel: 'Seguir revisando',
        confirmLabel: 'Cerrar',
        notice:
            'Queda en el expediente de ${_first(_patient(_r))} y ya no se puede editar. Al '
            'cerrar dejas de ver su expediente.',
      ),
    );
    if (conclusion == null || !mounted) return;
    await _run(
      'close',
      widget.repo.close(widget.org, _r.patientId, _r.referralId, conclusion),
      'Listo: tu conclusión quedó en el expediente de ${_first(_patient(_r))}.',
    );
  }

  Future<void> _whatsapp(Uri uri) async {
    final ok = await launchUrl(
      uri,
      mode: LaunchMode.externalApplication,
      webOnlyWindowName: '_blank',
    );
    if (!ok && mounted) toast(context, 'No se pudo abrir WhatsApp.', error: true);
  }

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final r = _r;
    final pending = r.isPending;
    final (scope, scopeDetail) = _scope(r.scope);
    final until = _day(r.expiresAt);
    final whatsapp = r.whatsappRoutingUri;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            UiStatusChip(
              pending ? 'Por responder' : 'En curso',
              tone: pending ? UiTone.warning : UiTone.info,
              dot: true,
            ),
            Text(
              'De ${r.requesterLabel} · ${_asked(r.createdAt, widget.now)}',
              style: ui.text.support,
            ),
          ],
        ),
        const SizedBox(height: 18),
        if (!pending) ...[
          UiNotice(
            tone: UiTone.info,
            icon: Icons.lock_outline_rounded,
            title: 'Puedes leer su expediente hasta el ${until.replaceAll(' ', ' ')}',
            body:
                'Sólo para leer: no puedes agregar notas ni emitir recetas. Al cerrar, dejas '
                'de verlo.',
            action: UiButton(
              label: 'Ver expediente',
              icon: Icons.folder_open_outlined,
              size: UiButtonSize.sm,
              onPressed: () => context.push('/patients/${r.patientId}'),
            ),
          ),
          const SizedBox(height: 18),
        ],
        UiCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Lo que te pide', style: ui.text.meta),
              const SizedBox(height: 4),
              Text(
                r.reason,
                style: ui.text.body.copyWith(color: ui.colors.text, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 16),
              UiDataGrid(
                children: [
                  UiDatum(
                    label: pending ? 'Podrás ver' : 'Puedes ver',
                    value: scope,
                    wide: !pending,
                  ),
                  if (pending) UiDatum(label: 'Hasta el', value: until),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '$scopeDetail · ${r.days} ${r.days == 1 ? 'día' : 'días'} desde que la pidió',
                style: ui.text.meta,
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        if (pending) ...[
          Text(
            'Hasta que aceptes no ves su expediente; después, sólo lo lees. Si no respondes '
            'antes del $until, vence sola.',
            style: ui.text.meta,
          ),
          const SizedBox(height: 14),
          Row(
            spacing: 10,
            children: [
              Expanded(
                child: UiButton(
                  label: 'Rechazar',
                  icon: Icons.cancel_outlined,
                  variant: UiButtonVariant.secondary,
                  expand: true,
                  loading: _busy == 'reject',
                  onPressed: _busy == null ? _reject : null,
                ),
              ),
              Expanded(
                child: UiButton(
                  label: 'Aceptar',
                  icon: Icons.check_rounded,
                  expand: true,
                  loading: _busy == 'accept',
                  onPressed: _busy == null ? _accept : null,
                ),
              ),
            ],
          ),
        ] else ...[
          if (whatsapp != null) ...[
            UiItemList(
              children: [
                UiListItem(
                  leading: const UiIconBox(
                    icon: Icons.chat_outlined,
                    tone: UiTone.success,
                    size: 36,
                  ),
                  title: 'Hablar con ${r.requesterLabel} por WhatsApp',
                  detail: 'Fuera de MediOps: no compartas datos sensibles.',
                  chevron: true,
                  onTap: () => _whatsapp(whatsapp),
                ),
              ],
            ),
            const SizedBox(height: 14),
          ],
          UiButton(
            label: 'Cerrar con conclusión',
            icon: Icons.check_circle_outline_rounded,
            expand: true,
            loading: _busy == 'close',
            onPressed: _busy == null ? _close : null,
          ),
        ],
      ],
    );
  }
}

/// Hoja con un texto obligatorio de [minimum] letras: el motivo del rechazo o la conclusión.
class _TextSheet extends StatefulWidget {
  const _TextSheet({
    required this.title,
    required this.subtitle,
    required this.label,
    required this.hint,
    required this.help,
    required this.minimum,
    required this.keepLabel,
    required this.confirmLabel,
    this.lines = 3,
    this.notice,
    this.danger = false,
  });

  final String title;
  final String subtitle;
  final String label;
  final String hint;
  final String help;
  final int minimum;
  final int lines;
  final String keepLabel;
  final String confirmLabel;
  final String? notice;
  final bool danger;

  @override
  State<_TextSheet> createState() => _TextSheetState();
}

class _TextSheetState extends State<_TextSheet> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final wide = context.uiWide;
    final length = _text.text.trim().length;
    final left = widget.minimum - length;
    final missing = length == 0
        ? 'Escribe ${widget.label.toLowerCase().startsWith('tu') ? 'tu conclusión' : 'el motivo'}'
        : left > 0
        ? (left == 1 ? 'Falta 1 letra' : 'Faltan $left letras')
        : null;
    return UiSheet(
      title: widget.title,
      subtitle: widget.subtitle,
      actions: [
        UiButton(
          label: widget.keepLabel,
          variant: UiButtonVariant.secondary,
          expand: !wide,
          onPressed: () => Navigator.of(context).pop(),
        ),
        UiButton(
          label: widget.confirmLabel,
          variant: widget.danger ? UiButtonVariant.danger : UiButtonVariant.primary,
          expand: !wide,
          reason: missing,
          onPressed: missing == null ? () => Navigator.of(context).pop(_text.text.trim()) : null,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UiField(
            label: widget.label,
            controller: _text,
            required: true,
            hint: widget.hint,
            help: widget.help,
            error: left > 0 && length > 0
                ? 'Escribe un poco más: ${widget.minimum} letras o más.'
                : null,
            lines: widget.lines,
            autofocus: true,
            onChanged: (_) => setState(() {}),
          ),
          if (widget.notice != null) ...[
            const SizedBox(height: 16),
            UiNotice(tone: UiTone.neutral, icon: Icons.description_outlined, body: widget.notice),
          ],
        ],
      ),
    );
  }
}

/// Una interconsulta en su propia pantalla (teléfono, sin barras).
class ReferralDetailPage extends StatefulWidget {
  const ReferralDetailPage({super.key, required this.referralId, this.referral, this.repository});

  final String referralId;
  final Referral? referral;
  final TelemedicineRepository? repository;

  @override
  State<ReferralDetailPage> createState() => _ReferralDetailPageState();
}

class _ReferralDetailPageState extends State<ReferralDetailPage> {
  late final TelemedicineRepository _repo =
      widget.repository ?? serviceLocator<TelemedicineRepository>();
  String? _org;
  Referral? _referral;
  bool _gone = false;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _referral = widget.referral;
  }

  Future<void> _load(String org) async {
    final result = await _repo.inbox(org);
    if (!mounted) return;
    if (result case Success(value: final page)) {
      final found = page.items.where((r) => r.referralId == widget.referralId).firstOrNull;
      setState(() {
        _referral = found ?? _referral;
        _gone = found == null;
      });
    }
  }

  void _back() {
    if (context.canPop()) {
      context.pop(_changed);
    } else {
      context.go('/interconsultas');
    }
  }

  @override
  Widget build(BuildContext context) {
    final org = activeOrganizationId(context);
    if (org == null) return const Center(child: CircularProgressIndicator());
    if (org != _org) {
      _org = org;
      if (_referral == null) WidgetsBinding.instance.addPostFrameCallback((_) => _load(org));
    }
    final r = _referral;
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
              title: r == null ? 'Interconsulta' : _patient(r),
              backLabel: 'Interconsultas',
              onBack: _back,
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: context.uiPagePad),
              child: r == null || (_gone && !r.isPending && !r.isAccepted)
                  ? (_gone || r != null
                        ? const UiEmptyState(
                            icon: Icons.forum_outlined,
                            title: 'Esta interconsulta ya no está en tu bandeja',
                            body: 'Se cerró, se rechazó o venció.',
                          )
                        : const Padding(
                            padding: EdgeInsets.all(32),
                            child: Center(child: CircularProgressIndicator()),
                          ))
                  : ReferralDetail(
                      key: ValueKey('${r.referralId}#${r.status}'),
                      org: org,
                      referral: r,
                      repo: _repo,
                      now: DateTime.now(),
                      onChanged: (updated) {
                        _changed = true;
                        if (updated.isAccepted) {
                          setState(() => _referral = updated);
                        } else {
                          _back();
                        }
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
