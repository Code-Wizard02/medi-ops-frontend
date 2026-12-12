import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../../memberships/domain/repositories/memberships_repository.dart';
import '../../../organizations/presentation/cubits/organizations_cubit.dart';
import '../../../organizations/presentation/cubits/organizations_state.dart';
import '../../../patients/presentation/components/patient_dialogs.dart'
    show activeOrganizationId, toast;
import '../../domain/administration_models.dart';
import '../../infrastructure/administration_repository.dart';
import '../../infrastructure/download/download.dart';

/// Auditoría de la organización activa (HU-051, HU-052): por día o por persona, con
/// filtros, paginada y exportable a CSV. La exportación queda auditada en el servidor.
///
/// Cada registro trae referencias (qué recurso, quién, cuándo y con qué resultado), nunca
/// el contenido clínico: ver la auditoría no abre el expediente (HU-051).
class AuditTrailPage extends StatefulWidget {
  const AuditTrailPage({super.key});

  @override
  State<AuditTrailPage> createState() => _AuditPageState();
}

enum _Mode { day, actor }

class _AuditPageState extends State<AuditTrailPage> {
  _Mode _mode = _Mode.day;
  DateTime _day = DateTime.now();
  String? _result;
  String _appliedAction = '';
  String? _actorId;
  String _actorLabel = '';
  int _days = 30;

  /// Lo que ve la página sin el filtro de acción: de aquí sale la lista de acciones.
  AuditFilters get _resultOnly => AuditFilters(result: _result);

  Future<AppResult<AuditPage>> _loadDay(
    AdministrationRepository repo,
    String org,
    AuditFilters filters,
    String? token,
  ) => repo.byDay(org, day: _day, filters: filters, nextToken: token);

  Future<AppResult<AuditPage>> _loadActor(
    AdministrationRepository repo,
    String org,
    AuditFilters filters,
    String? token,
  ) {
    final now = DateTime.now();
    return repo.byActor(
      org,
      _actorId!,
      from: now.subtract(Duration(days: _days - 1)),
      to: now,
      filters: filters,
      nextToken: token,
    );
  }

  AuditFilters get _filters => AuditFilters(
    action: _appliedAction.isEmpty ? null : _appliedAction,
    result: _result,
  );

  void _openActor(String actorId, String label) => setState(() {
    _mode = _Mode.actor;
    _actorId = actorId;
    _actorLabel = label;
  });

  Future<void> _pickDay() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(now.year - 5),
      lastDate: now,
    );
    if (picked != null && mounted) setState(() => _day = picked);
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) => selected
      ? ShadButton.secondary(
          size: ShadButtonSize.sm,
          onPressed: () {},
          child: Text(label),
        )
      : ShadButton.ghost(
          size: ShadButtonSize.sm,
          onPressed: onTap,
          child: Text(label),
        );

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return BlocBuilder<OrganizationsCubit, OrganizationsState>(
      builder: (context, _) {
        final org = activeOrganizationId(context);
        if (org == null) {
          return const Center(child: CircularProgressIndicator());
        }
        final filtersKey = '$org/$_appliedAction/$_result';
        return SingleChildScrollView(
          padding: AppDimensions.paddingPage,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Auditoría', style: AppTypography.heading2(context)),
              AppDimensions.gap4,
              Text(
                'Quién hizo qué en esta organización, cuándo y con qué resultado. Los '
                'registros no se modifican y no muestran contenido clínico.',
                style: AppTypography.bodySmall(
                  context,
                ).copyWith(color: colors.textMuted),
              ),
              AppDimensions.gap16,
              Wrap(
                spacing: AppDimensions.space8,
                runSpacing: AppDimensions.space8,
                children: [
                  _chip(
                    'Por día',
                    _mode == _Mode.day,
                    () => setState(() => _mode = _Mode.day),
                  ),
                  _chip(
                    'Por persona',
                    _mode == _Mode.actor,
                    () => setState(() => _mode = _Mode.actor),
                  ),
                  const SizedBox(width: AppDimensions.space16),
                  for (final (value, label) in const [
                    (null, 'Todos'),
                    ('PERMITIDO', 'Permitidos'),
                    ('DENEGADO', 'Denegados'),
                  ])
                    _chip(
                      label,
                      _result == value,
                      () => setState(() => _result = value),
                    ),
                ],
              ),
              AppDimensions.gap12,
              // HU-052: sólo las acciones que hay en lo que se está viendo, en español.
              // Elegir una (o «Todas») recarga la lista al momento.
              if (_mode == _Mode.day || _actorId != null)
                _ActionPicker(
                  key: ValueKey(
                    _mode == _Mode.day
                        ? 'day/$org/$_result/${isoDay(_day)}'
                        : 'actor/$org/$_result/$_actorId/$_days',
                  ),
                  load: (repo, token) => _mode == _Mode.day
                      ? _loadDay(repo, org, _resultOnly, token)
                      : _loadActor(repo, org, _resultOnly, token),
                  selected: _appliedAction,
                  onSelected: (a) => setState(() => _appliedAction = a),
                ),
              AppDimensions.gap16,
              if (_mode == _Mode.day) ...[
                Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: AppDimensions.space8,
                  runSpacing: AppDimensions.space8,
                  children: [
                    ShadButton.ghost(
                      size: ShadButtonSize.sm,
                      onPressed: () => setState(
                        () => _day = _day.subtract(const Duration(days: 1)),
                      ),
                      child: const Icon(LucideIcons.chevronLeft, size: 16),
                    ),
                    ShadButton.outline(
                      size: ShadButtonSize.sm,
                      leading: const Icon(LucideIcons.calendar, size: 14),
                      onPressed: _pickDay,
                      child: Text(isoDay(_day)),
                    ),
                    ShadButton.ghost(
                      size: ShadButtonSize.sm,
                      onPressed: isoDay(_day) == isoDay(DateTime.now())
                          ? null
                          : () => setState(
                              () => _day = _day.add(const Duration(days: 1)),
                            ),
                      child: const Icon(LucideIcons.chevronRight, size: 16),
                    ),
                    _ExportButton(org: org, day: _day, filters: _filters),
                  ],
                ),
                AppDimensions.gap4,
                Text(
                  'El día se cuenta en hora UTC.',
                  style: AppTypography.caption(
                    context,
                  ).copyWith(color: colors.textMuted),
                ),
                AppDimensions.gap12,
                _RecordList(
                  key: ValueKey('day/$filtersKey/${isoDay(_day)}'),
                  load: (repo, token) => _loadDay(repo, org, _filters, token),
                  onActor: _openActor,
                ),
              ] else ...[
                _ActorPicker(
                  org: org,
                  selected: _actorId,
                  selectedLabel: _actorLabel,
                  onSelected: _openActor,
                ),
                AppDimensions.gap12,
                Wrap(
                  spacing: AppDimensions.space8,
                  runSpacing: AppDimensions.space8,
                  children: [
                    for (final (days, label) in const [
                      (7, 'Últimos 7 días'),
                      (30, 'Últimos 30 días'),
                      (90, 'Últimos 90 días'),
                      (365, 'Último año'),
                    ])
                      _chip(
                        label,
                        _days == days,
                        () => setState(() => _days = days),
                      ),
                  ],
                ),
                AppDimensions.gap12,
                if (_actorId == null)
                  Text(
                    'Elige a una persona del equipo o toca a quien actuó en la vista por día.',
                    style: AppTypography.bodyMedium(
                      context,
                    ).copyWith(color: colors.textMuted),
                  )
                else
                  _RecordList(
                    key: ValueKey('actor/$filtersKey/$_actorId/$_days'),
                    load: (repo, token) => _loadActor(repo, org, _filters, token),
                    onActor: _openActor,
                  ),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// Exporta el día a CSV (HU-052): 1000 filas por parte; si hay más, ofrece la siguiente.
class _ExportButton extends StatefulWidget {
  const _ExportButton({
    required this.org,
    required this.day,
    required this.filters,
  });

  final String org;
  final DateTime day;
  final AuditFilters filters;

  @override
  State<_ExportButton> createState() => _ExportButtonState();
}

class _ExportButtonState extends State<_ExportButton> {
  final _repo = serviceLocator<AdministrationRepository>();
  bool _busy = false;
  String? _next;
  int _part = 1;

  @override
  void didUpdateWidget(covariant _ExportButton old) {
    super.didUpdateWidget(old);
    if (isoDay(old.day) != isoDay(widget.day) ||
        !mapEquals(old.filters.toQuery(), widget.filters.toQuery())) {
      _next = null;
      _part = 1;
    }
  }

  Future<void> _export() async {
    setState(() => _busy = true);
    final result = await _repo.export(
      widget.org,
      day: widget.day,
      filters: widget.filters,
      nextToken: _next,
    );
    if (!mounted) return;
    setState(() => _busy = false);
    switch (result) {
      case Success(value: final e):
        final name = _part == 1
            ? e.filename
            : e.filename.replaceFirst('.csv', '-parte$_part.csv');
        // Web: descarga. App: menú de compartir del sistema (guardar, Drive, correo…).
        final saved = await saveTextFile(name, e.content, e.contentType);
        if (!mounted) return;
        if (!saved) {
          // Último recurso si el sistema no pudo entregar el archivo.
          await Clipboard.setData(ClipboardData(text: e.content));
          if (mounted) {
            toast(context, 'No se pudo guardar el archivo; el CSV se copió al portapapeles.');
          }
        } else {
          toast(
            context,
            'Exportadas ${e.rows} filas. La exportación quedó registrada.',
          );
        }
        if (!mounted) return;
        setState(() {
          _next = e.nextToken;
          _part = e.nextToken == null ? 1 : _part + 1;
        });
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) => ShadButton.outline(
    size: ShadButtonSize.sm,
    leading: _busy
        ? const SizedBox.square(
            dimension: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(LucideIcons.fileDown, size: 14),
    onPressed: _busy ? null : _export,
    child: Text(_next == null ? 'Exportar CSV' : 'Exportar parte $_part'),
  );
}

/// Personas del equipo para la vista por actor (HU-051). Si la lista no se puede leer,
/// basta con tocar a quien actuó en la vista por día.
class _ActorPicker extends StatefulWidget {
  const _ActorPicker({
    required this.org,
    required this.selected,
    required this.selectedLabel,
    required this.onSelected,
  });

  final String org;
  final String? selected;
  final String selectedLabel;
  final void Function(String actorId, String label) onSelected;

  @override
  State<_ActorPicker> createState() => _ActorPickerState();
}

class _ActorPickerState extends State<_ActorPicker> {
  Map<String, String> _members = const {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final result = await serviceLocator<MembershipsRepository>().getMembers(
      organizationId: widget.org,
      limit: 100,
    );
    if (!mounted) return;
    if (result case Success(value: final page)) {
      setState(() {
        _members = {
          for (final m in page.items)
            m.userId: m.fullName.isNotEmpty
                ? m.fullName
                : (m.email.isNotEmpty ? m.email : m.userId),
        };
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final options = {
      ..._members,
      if (widget.selected != null && !_members.containsKey(widget.selected))
        widget.selected!: widget.selectedLabel.isNotEmpty
            ? widget.selectedLabel
            : widget.selected!,
    };
    if (options.isEmpty) {
      return Text(
        'Toca a quien actuó en la vista por día para ver su actividad.',
        style: AppTypography.bodySmall(
          context,
        ).copyWith(color: AppColors.of(context).textMuted),
      );
    }
    return ShadSelect<String>(
      key: ValueKey(widget.selected),
      initialValue: widget.selected,
      minWidth: 280,
      placeholder: const Text('Persona'),
      options: [
        for (final e in options.entries)
          ShadOption(value: e.key, child: Text(e.value)),
      ],
      selectedOptionBuilder: (context, v) => Text(options[v] ?? v),
      onChanged: (v) {
        if (v != null) widget.onSelected(v, options[v] ?? v);
      },
    );
  }
}

typedef _Loader =
    Future<AppResult<AuditPage>> Function(
      AdministrationRepository repo,
      String? nextToken,
    );

/// Páginas que se recorren como mucho de una vez: para armar la lista de acciones y
/// para no dejar una página vacía cuando el filtro no coincide en las primeras.
const _maxScanPages = 10;

/// Selector de acción (HU-052): recorre lo que se está viendo (sin filtro de acción) y
/// ofrece sólo las acciones que aparecen, con su nombre en español y cuántas hay.
class _ActionPicker extends StatefulWidget {
  const _ActionPicker({
    super.key,
    required this.load,
    required this.selected,
    required this.onSelected,
  });

  final _Loader load;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  State<_ActionPicker> createState() => _ActionPickerState();
}

class _ActionPickerState extends State<_ActionPicker> {
  static const _all = '';
  final _repo = serviceLocator<AdministrationRepository>();
  Map<String, int>? _counts;
  bool _partial = false;

  @override
  void initState() {
    super.initState();
    _scan();
  }

  Future<void> _scan() async {
    final counts = <String, int>{};
    String? token;
    var pages = 0;
    do {
      final result = await widget.load(_repo, token);
      if (!mounted) return;
      if (result case Success(value: final page)) {
        for (final r in page.records) {
          counts[r.action] = (counts[r.action] ?? 0) + 1;
        }
        token = page.nextToken;
      } else {
        token = null;
      }
      pages++;
    } while (token != null && pages < _maxScanPages);
    setState(() {
      _counts = counts;
      _partial = token != null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final muted = AppTypography.bodySmall(
      context,
    ).copyWith(color: AppColors.of(context).textMuted);
    final counts = _counts;
    if (counts == null) {
      return Text('Buscando las acciones de este periodo…', style: muted);
    }
    final actions = counts.keys.toList()
      ..sort((a, b) => auditActionLabel(a).compareTo(auditActionLabel(b)));
    // Lo elegido sigue visible aunque en este periodo no haya registros de esa acción.
    if (widget.selected.isNotEmpty && !counts.containsKey(widget.selected)) {
      actions.insert(0, widget.selected);
    }
    final total = counts.values.fold<int>(0, (a, b) => a + b);
    String label(String a) => a == _all
        ? 'Todas las acciones${_partial ? '' : ' ($total)'}'
        : '${auditActionLabel(a)} (${counts[a] ?? 0}${_partial ? '+' : ''})';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ShadSelect<String>(
          key: ValueKey(widget.selected),
          initialValue: widget.selected,
          minWidth: 280,
          placeholder: const Text('Acción'),
          options: [
            ShadOption(value: _all, child: Text(label(_all))),
            for (final a in actions) ShadOption(value: a, child: Text(label(a))),
          ],
          selectedOptionBuilder: (context, v) => Text(label(v)),
          onChanged: (v) {
            if (v != null && v != widget.selected) widget.onSelected(v);
          },
        ),
        if (actions.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: AppDimensions.space4),
            child: Text('No hay acciones registradas en este periodo.', style: muted),
          )
        else if (_partial)
          Padding(
            padding: const EdgeInsets.only(top: AppDimensions.space4),
            child: Text(
              'Hay muchos registros: la lista sale de los más recientes.',
              style: muted,
            ),
          ),
      ],
    );
  }
}

class _RecordList extends StatefulWidget {
  const _RecordList({super.key, required this.load, required this.onActor});

  final _Loader load;
  final void Function(String actorId, String label) onActor;

  @override
  State<_RecordList> createState() => _RecordListState();
}

class _RecordListState extends State<_RecordList> {
  final _repo = serviceLocator<AdministrationRepository>();
  final List<AuditRecord> _items = [];
  String? _next;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Trae la siguiente página. El servidor filtra página por página, así que si una
  /// llega vacía sigue con la próxima (hasta [_maxScanPages]) en lugar de mostrar
  /// «Ver más» sin resultados.
  Future<void> _load() async {
    var pages = 0;
    final before = _items.length;
    while (true) {
      final result = await widget.load(_repo, _next);
      if (!mounted) return;
      pages++;
      switch (result) {
        case Success(value: final page):
          _items.addAll(page.records);
          _next = page.nextToken;
        case FailureResult(failure: final f):
          _error = f.message;
      }
      if (_error != null || _next == null || _items.length > before || pages >= _maxScanPages) {
        break;
      }
    }
    setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    if (_loading && _items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Text(_error!, style: TextStyle(color: colors.error));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_items.isEmpty)
          Text(
            _next == null
                ? 'No hay registros con estos filtros.'
                : 'Esta página no trajo coincidencias; puede haber más.',
            style: AppTypography.bodyMedium(
              context,
            ).copyWith(color: colors.textMuted),
          ),
        for (final r in _items)
          AuditRecordTile(record: r, onActor: widget.onActor),
        if (_next != null)
          Center(
            child: ShadButton.outline(
              size: ShadButtonSize.sm,
              onPressed: _loading
                  ? null
                  : () {
                      setState(() => _loading = true);
                      _load();
                    },
              child: const Text('Ver más'),
            ),
          ),
      ],
    );
  }
}

/// Un registro: acción, resultado, quién, cuándo, sobre qué recurso y desde dónde.
class AuditRecordTile extends StatelessWidget {
  const AuditRecordTile({super.key, required this.record, this.onActor});

  final AuditRecord record;
  final void Function(String actorId, String label)? onActor;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    final muted = AppTypography.bodySmall(
      context,
    ).copyWith(color: colors.textMuted);
    final r = record;
    final origin = [
      if (r.resource.isNotEmpty) 'Recurso ${r.resource}',
      if (r.ipAddress.isNotEmpty) 'IP ${r.ipAddress}',
      if (r.correlationId.isNotEmpty) 'Correlación ${r.correlationId}',
    ].join(' · ');
    return Container(
      margin: const EdgeInsets.only(bottom: AppDimensions.space8),
      padding: const EdgeInsets.all(AppDimensions.space12),
      decoration: BoxDecoration(
        color: colors.surface,
        border: Border.all(color: colors.border),
        borderRadius: AppDimensions.borderRadiusMd,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  auditActionLabel(r.action),
                  style: AppTypography.labelMedium(context),
                ),
              ),
              StatusBadge(
                label: r.denied ? 'Denegado' : 'Permitido',
                type: r.denied ? StatusType.error : StatusType.success,
                showDot: false,
              ),
            ],
          ),
          AppDimensions.gap4,
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AppDimensions.space4,
            children: [
              Text(formatTimestamp(r.occurredAt), style: muted),
              Text('·', style: muted),
              if (onActor != null && r.actorId.isNotEmpty)
                InkWell(
                  onTap: () => onActor!(r.actorId, r.actorLabel),
                  child: Text(
                    r.actorLabel,
                    style: muted.copyWith(
                      color: colors.primary,
                      decoration: TextDecoration.underline,
                    ),
                  ),
                )
              else
                Text(r.actorLabel, style: muted),
            ],
          ),
          if (origin.isNotEmpty) ...[
            AppDimensions.gap4,
            SelectableText(origin, style: muted),
          ],
          if (r.details.isNotEmpty) ...[
            AppDimensions.gap4,
            Text(
              [
                for (final e in r.details.entries) '${e.key}: ${e.value}',
              ].join(' · '),
              style: muted,
            ),
          ],
        ],
      ),
    );
  }
}
