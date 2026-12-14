import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../organizations/presentation/cubits/organizations_cubit.dart';
import '../../../organizations/presentation/cubits/organizations_state.dart';
import '../../domain/patient_models.dart';
import '../../infrastructure/directory_repository.dart';
import '../../infrastructure/patients_repository.dart';
import '../components/patient_dialogs.dart';
import '../components/register_patient_sheet.dart';
import '../cubits/patients_list_cubit.dart';

/// Lo que se escribió en el buscador, ya reconocido.
sealed class PatientQuery {
  const PatientQuery();

  /// Reconoce correo, teléfono, CURP y RFC; un código con dígitos que no es ninguno de esos
  /// es un documento sin tipo; lo demás es un nombre.
  factory PatientQuery.parse(String input) {
    final text = input.trim();
    if (text.isEmpty) return const NameQuery('');
    if (text.contains('@')) {
      return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(text)
          ? ExactQuery('correo', {'email': text.toLowerCase()})
          : const IncompleteQuery('Sigue escribiendo el correo');
    }
    final digits = text.replaceAll(RegExp(r'[\s\-().]'), '');
    if (RegExp(r'^\+?\d+$').hasMatch(digits)) {
      final bare = digits.replaceAll('+', '');
      // Diez dígitos, o con lada de país (+52…). 13 dígitos sin «+» es más bien una INE.
      final phone =
          bare.length == 10 ||
          (digits.startsWith('+') && bare.length >= 11 && bare.length <= 13) ||
          (bare.length == 12 && bare.startsWith('52'));
      if (phone) return ExactQuery('teléfono', {'phone': digits});
      if (bare.length < 5) return const IncompleteQuery('Sigue escribiendo el número');
    }
    final upper = text.toUpperCase().replaceAll(' ', '');
    if (RegExp(r'^[A-Z]{4}\d{6}[HMX][A-Z]{5}[A-Z0-9]\d$').hasMatch(upper)) {
      return ExactQuery('CURP', {'documentType': 'CURP', 'documentNumber': upper});
    }
    if (RegExp(r'^[A-ZÑ&]{3,4}\d{6}[A-Z0-9]{3}$').hasMatch(upper)) {
      return ExactQuery('RFC', {'documentType': 'RFC', 'documentNumber': upper});
    }
    if (!text.contains(' ') && RegExp(r'\d').hasMatch(text) && upper.length >= 5) {
      return DocumentQuery(upper);
    }
    return NameQuery(text);
  }
}

class NameQuery extends PatientQuery {
  const NameQuery(this.text);
  final String text;
}

class ExactQuery extends PatientQuery {
  const ExactQuery(this.kind, this.criteria);

  /// «CURP», «RFC», «teléfono», «correo» o el nombre del documento elegido.
  final String kind;
  final Map<String, String> criteria;
}

/// Un código que puede ser INE, pasaporte u otro: hay que preguntar cuál.
class DocumentQuery extends PatientQuery {
  const DocumentQuery(this.number);
  final String number;
}

class IncompleteQuery extends PatientQuery {
  const IncompleteQuery(this.hint);
  final String hint;
}

/// Pacientes de la organización activa (HU-008, HU-009, HU-010, HU-010a).
///
/// Un solo buscador reconoce lo que se escribe (nombre, CURP, RFC, teléfono o correo) y lo
/// dice debajo; si es un documento que no reconoce, pregunta cuál con chips. Activos e
/// inactivos en segmentos; el estado de cada paciente sólo se muestra si no es el del filtro.
class PatientsPage extends StatelessWidget {
  const PatientsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => serviceLocator<PatientsListCubit>(),
      child: const _PatientsView(),
    );
  }
}

class _PatientsView extends StatefulWidget {
  const _PatientsView();

  @override
  State<_PatientsView> createState() => _PatientsViewState();
}

class _PatientsViewState extends State<_PatientsView> {
  final _query = TextEditingController();
  Timer? _debounce;
  String? _org;
  PatientQuery _parsed = const NameQuery('');

  /// Tipo elegido para un documento que no se reconoció.
  String? _docType;

  /// Solicitudes de alta por revisar (null mientras no se sabe); [_pendingMore] si hay más
  /// de una página.
  int? _pending;
  bool _pendingMore = false;

  static const _otherDocs = {'INE': 'INE', 'PASAPORTE': 'Pasaporte', 'RFC': 'RFC', 'OTRO': 'Otro'};

  @override
  void initState() {
    super.initState();
    _org = activeOrganizationId(context);
    if (_org != null) context.read<PatientsListCubit>().load(_org!);
    _loadPending();
  }

  /// Cuántas solicitudes de alta esperan respuesta (sólo con `patients.write`).
  Future<void> _loadPending() async {
    final org = _org;
    if (org == null || !_hasEffectiveCapability(PatientCaps.write)) return;
    final result = await serviceLocator<DirectoryRepository>().listOrganizationJoinRequests(org);
    if (!mounted || org != _org) return;
    if (result case Success(value: final page)) {
      setState(() {
        _pending = page.items.where((r) => r.isPending).length;
        _pendingMore = page.nextToken != null;
      });
    }
  }

  Future<void> _openRequests() async {
    await context.push('/patients/join-requests');
    if (!mounted) return;
    _loadPending();
    _search();
  }

  String get _pendingLabel => _pending == null
      ? 'Personas que piden atenderse aquí'
      : _pending == 0
      ? 'Ninguna por revisar'
      : '$_pending${_pendingMore ? '+' : ''} ${_pending == 1 && !_pendingMore ? 'espera' : 'esperan'} respuesta';

  @override
  void dispose() {
    _debounce?.cancel();
    _query.dispose();
    super.dispose();
  }

  bool _can(String capability) {
    final auth = context.read<AuthCubit>().state;
    if (auth is! Authenticated) return false;
    final m = auth.profile.memberships.where((m) => m.organizationId == _org).firstOrNull;
    return m != null && m.status == 'ACTIVE' && m.hasCapability(capability);
  }

  /// Verifica explícitamente `effectiveCapabilities` sin atajo de gobierno (D-03/D-07).
  bool _hasEffectiveCapability(String capability) {
    final auth = context.read<AuthCubit>().state;
    if (auth is! Authenticated || _org == null) return false;
    final m = auth.profile.memberships
        .where((m) => m.organizationId == _org && m.status == 'ACTIVE')
        .firstOrNull;
    return m?.effectiveCapabilities.contains(capability) ?? false;
  }

  String? get _organizationName {
    final auth = context.read<AuthCubit>().state;
    if (auth is! Authenticated) return null;
    return auth.profile.memberships.where((m) => m.organizationId == _org).firstOrNull?.name;
  }

  void _onQuery(String value) {
    final parsed = PatientQuery.parse(value);
    setState(() {
      _parsed = parsed;
      _docType = null;
    });
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), _search);
  }

  void _search() {
    final org = _org;
    if (org == null || !mounted) return;
    final cubit = context.read<PatientsListCubit>();
    switch (_parsed) {
      case NameQuery(:final text):
        cubit.load(org, query: text);
      case ExactQuery(:final criteria):
        cubit.searchExact(org, criteria);
      case DocumentQuery(:final number):
        final type = _docType;
        if (type != null) cubit.searchExact(org, {'documentType': type, 'documentNumber': number});
      case IncompleteQuery():
        break;
    }
  }

  void _pickDocType(String type) {
    setState(() => _docType = type);
    _search();
  }

  void _setStatus(String status) {
    final cubit = context.read<PatientsListCubit>();
    if (_parsed is NameQuery) {
      cubit.load(_org!, status: status, query: (_parsed as NameQuery).text);
    } else {
      // La búsqueda exacta abarca a todos; el filtro se aplica sobre lo encontrado.
      cubit.setStatusFilter(status);
    }
  }

  void _clear() {
    _query.clear();
    _onQuery('');
  }

  Future<void> _register() async {
    final org = _org;
    if (org == null) return;
    final outcome = await RegisterPatientSheet.show(
      context,
      org,
      serviceLocator<PatientsRepository>(),
    );
    if (outcome == null || !mounted) return;
    if (outcome.created) {
      showUiToast(
        context,
        'Registraste a ${outcome.name}',
        subtitle: 'Ya está en Pacientes.',
        icon: Icons.how_to_reg_outlined,
      );
    }
    context.go('/patients/${outcome.patientId}');
  }

  String? get _modeLabel => switch (_parsed) {
    NameQuery(:final text) => text.isEmpty ? null : 'Buscando por nombre, sin importar acentos',
    ExactQuery(:final kind) => 'Buscando por $kind ${kind == 'CURP' ? 'exacta' : 'exacto'}',
    DocumentQuery() =>
      _docType == null ? null : 'Buscando ${_otherDocs[_docType]} con ese número exacto',
    IncompleteQuery(:final hint) => hint,
  };

  @override
  Widget build(BuildContext context) {
    final wide = context.uiWide;
    final pad = context.uiPagePad;
    final org = _organizationName;
    final canWrite = _can(PatientCaps.write);
    final canRequests = _hasEffectiveCapability(PatientCaps.write);

    return BlocListener<OrganizationsCubit, OrganizationsState>(
      listenWhen: (a, b) => b is ActiveOrganizationLoaded,
      listener: (context, state) {
        final next = activeOrganizationId(context);
        if (next != null && next != _org) {
          setState(() {
            _org = next;
            _parsed = const NameQuery('');
            _docType = null;
            _pending = null;
            _pendingMore = false;
          });
          _query.clear();
          context.read<PatientsListCubit>().load(next, query: '');
          _loadPending();
        }
      },
      child: BlocBuilder<PatientsListCubit, PatientsListState>(
        builder: (context, state) {
          final active = state.status == 'ACTIVE';
          final segments = UiSegmentedToggle<String>.raised(
            segments: const [
              UiSegment(value: 'ACTIVE', label: 'Activos'),
              UiSegment(value: 'INACTIVE', label: 'Inactivos'),
            ],
            value: state.status,
            onChanged: _setStatus,
          );
          return RefreshIndicator(
            onRefresh: () async => _search(),
            child: ListView(
              padding: const EdgeInsets.only(bottom: 40),
              children: [
                UiScreenHeader(
                  title: 'Pacientes',
                  subtitle: org == null
                      ? (active ? 'Activos' : 'Inactivos')
                      : '${active ? 'Activos' : 'Inactivos'} en $org',
                  titleSize: wide ? 28 : 24,
                  actions: [
                    if (canRequests && wide)
                      UiButton(
                        label: (_pending ?? 0) > 0
                            ? 'Solicitudes · $_pending${_pendingMore ? '+' : ''}'
                            : 'Solicitudes',
                        icon: Icons.inbox_outlined,
                        variant: UiButtonVariant.secondary,
                        onPressed: _openRequests,
                      ),
                    if (canWrite)
                      UiButton(
                        label: wide ? 'Registrar paciente' : 'Registrar',
                        icon: Icons.person_add_alt_rounded,
                        size: wide ? UiButtonSize.md : UiButtonSize.sm,
                        onPressed: _register,
                      ),
                  ],
                ),
                // En el teléfono las solicitudes van en su fila, con cuántas esperan.
                if (canRequests && !wide && _org != null)
                  Padding(
                    padding: EdgeInsets.fromLTRB(pad, 0, pad, 14),
                    child: UiItemList(
                      children: [
                        UiListItem(
                          leading: UiIconBox(
                            icon: Icons.inbox_outlined,
                            tone: (_pending ?? 0) > 0 ? UiTone.warning : UiTone.neutral,
                            size: 36,
                          ),
                          title: 'Solicitudes de alta',
                          detail: _pendingLabel,
                          chevron: true,
                          onTap: _openRequests,
                        ),
                      ],
                    ),
                  ),
                if (_org == null)
                  const Padding(
                    padding: EdgeInsets.all(32),
                    child: UiEmptyState(
                      icon: Icons.apartment_rounded,
                      title: 'Elige una clínica',
                      body: 'Los pacientes se ven por clínica.',
                    ),
                  )
                else
                  Padding(
                    padding: EdgeInsets.symmetric(horizontal: pad),
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: wide ? 860 : double.infinity),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (wide)
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Expanded(child: _searchBlock()),
                                  const SizedBox(width: 12),
                                  SizedBox(width: 260, child: segments),
                                ],
                              )
                            else ...[
                              _searchBlock(),
                              const SizedBox(height: 12),
                              segments,
                            ],
                            const SizedBox(height: 16),
                            _results(state),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _searchBlock() {
    final ui = context.ui;
    final mode = _modeLabel;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        UiSearchField(
          controller: _query,
          hint: 'Nombre, CURP, teléfono o correo',
          onChanged: _onQuery,
          onSubmitted: (_) {
            _debounce?.cancel();
            _search();
          },
          clearLabel: 'Borrar búsqueda',
        ),
        if (mode != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 0, 0),
            child: Text(mode, style: ui.text.meta),
          ),
        if (_parsed is DocumentQuery)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 0, 0),
            child: Wrap(
              spacing: 6,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Text('¿Qué documento es?', style: ui.text.meta),
                ),
                for (final e in _otherDocs.entries)
                  UiPill(
                    label: e.value,
                    selected: _docType == e.key,
                    onPressed: () => _pickDocType(e.key),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _results(PatientsListState state) {
    final ui = context.ui;
    final active = state.status == 'ACTIVE';
    final filter = active ? 'activos' : 'inactivos';
    final other = active ? 'inactivos' : 'activos';

    if (_parsed is DocumentQuery && _docType == null) {
      return const UiEmptyState(
        icon: Icons.search_off_rounded,
        title: 'Elige qué documento es',
        body: 'Con el tipo de documento buscamos la coincidencia exacta.',
      );
    }
    if (_parsed is IncompleteQuery) return const SizedBox.shrink();
    if (state.loading && state.items.isEmpty) return const PatientsListSkeleton();
    if (state.error != null && state.items.isEmpty) {
      return UiNotice(
        tone: UiTone.error,
        icon: Icons.error_outline_rounded,
        title: 'No pudimos cargar los pacientes',
        body: state.error,
        action: UiButton(
          label: 'Reintentar',
          size: UiButtonSize.sm,
          variant: UiButtonVariant.secondary,
          onPressed: _search,
        ),
      );
    }
    final items = state.exactSearch
        ? state.items.where((p) => p.status == state.status).toList()
        : state.items;
    if (items.isEmpty) {
      final searched = _query.text.trim();
      final hidden = state.exactSearch && state.items.isNotEmpty;
      return UiEmptyState(
        icon: searched.isEmpty ? Icons.people_outline_rounded : Icons.search_off_rounded,
        title: searched.isEmpty
            ? 'Aún no hay pacientes $filter'
            : hidden
            ? 'Está entre los $other'
            : 'Nadie con «$searched» entre los $filter',
        body: searched.isEmpty
            ? null
            : hidden
            ? 'Cambia a «${active ? 'Inactivos' : 'Activos'}» para verlo.'
            : 'Revisa cómo se escribe o busca entre los $other.',
        action: searched.isEmpty || hidden
            ? (hidden
                  ? UiButton(
                      label: 'Ver ${active ? 'inactivos' : 'activos'}',
                      variant: UiButtonVariant.secondary,
                      onPressed: () => _setStatus(active ? 'INACTIVE' : 'ACTIVE'),
                    )
                  : null)
            : UiButton(
                label: 'Borrar búsqueda',
                variant: UiButtonVariant.secondary,
                onPressed: _clear,
              ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        UiItemList(
          children: [
            for (final p in items)
              UiListItem(
                leading: UiAvatar(name: p.fullName, tone: UiTone.neutral),
                title: p.fullName,
                detail: _detail(p),
                trailing: p.status == state.status
                    ? null
                    : UiStatusChip(p.status == 'ACTIVE' ? 'Activo' : 'Inactivo'),
                chevron: true,
                onTap: () => context.go('/patients/${p.patientId}'),
              ),
          ],
        ),
        if (state.nextToken != null && !state.exactSearch) ...[
          const SizedBox(height: 12),
          Center(
            child: UiButton(
              label: 'Cargar más',
              variant: UiButtonVariant.secondary,
              loading: state.loading,
              onPressed: () => context.read<PatientsListCubit>().loadMore(),
            ),
          ),
        ] else if (_query.text.trim().isEmpty) ...[
          const SizedBox(height: 12),
          Text(
            items.length == 1
                ? '1 paciente ${active ? 'activo' : 'inactivo'}'
                : '${items.length} pacientes $filter',
            textAlign: TextAlign.center,
            style: ui.text.meta,
          ),
        ],
      ],
    );
  }

  String _detail(PatientSummary p) =>
      [bornLabel(p.birthDate), if (ageOf(p.birthDate) < 18) 'menor de edad'].join(' · ');
}

/// La lista mientras carga: filas con la forma de las de verdad.
class PatientsListSkeleton extends StatelessWidget {
  const PatientsListSkeleton({super.key, this.rows = 5});

  final int rows;

  @override
  Widget build(BuildContext context) {
    const widths = [0.62, 0.48, 0.7, 0.54, 0.4];
    return Semantics(
      label: 'Cargando pacientes',
      child: UiItemList(
        children: [
          for (var i = 0; i < rows; i++)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Row(
                children: [
                  const SizedBox.square(dimension: 40, child: UiShimmer(radius: 20, repeat: true)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, box) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(
                            height: 13,
                            width: box.maxWidth * widths[i % widths.length],
                            child: const UiShimmer(radius: 7, repeat: true),
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            height: 10,
                            width: box.maxWidth * 0.36,
                            child: const UiShimmer(radius: 5, repeat: true),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
