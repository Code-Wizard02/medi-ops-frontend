import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../../shared/widgets/status_badge.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../organizations/presentation/cubits/organizations_cubit.dart';
import '../../../organizations/presentation/cubits/organizations_state.dart';
import '../../domain/patient_models.dart';
import '../../infrastructure/patients_repository.dart';
import '../components/patient_dialogs.dart';
import '../cubits/patients_list_cubit.dart';

/// Pacientes de la organización activa (HU-008, HU-009, HU-010, HU-010a).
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
  final _exact = TextEditingController();
  String _mode = 'name';
  String _docType = 'CURP';
  Timer? _debounce;
  String? _org;

  static const _modes = {
    'name': 'Nombre',
    'document': 'Documento',
    'phone': 'Teléfono',
    'email': 'Correo',
  };

  @override
  void initState() {
    super.initState();
    _org = activeOrganizationId(context);
    if (_org != null) context.read<PatientsListCubit>().load(_org!);
  }

  @override
  void dispose() {
    _debounce?.cancel();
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

  void _onQuery(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (_org != null) context.read<PatientsListCubit>().load(_org!, query: value.trim());
    });
  }

  void _searchExact() {
    final value = _exact.text.trim();
    if (_org == null || value.isEmpty) return;
    final criteria = switch (_mode) {
      'document' => {'documentType': _docType, 'documentNumber': value},
      'phone' => {'phone': value},
      _ => {'email': value},
    };
    context.read<PatientsListCubit>().searchExact(_org!, criteria);
  }

  Future<void> _register() async {
    final org = _org;
    if (org == null) return;
    final patientId =
        await RegisterPatientDialog.show(context, org, serviceLocator<PatientsRepository>());
    if (patientId != null && mounted) context.go('/patients/$patientId');
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return BlocListener<OrganizationsCubit, OrganizationsState>(
      listenWhen: (a, b) => b is ActiveOrganizationLoaded,
      listener: (context, state) {
        final org = activeOrganizationId(context);
        if (org != null && org != _org) {
          setState(() => _org = org);
          context.read<PatientsListCubit>().load(org, query: '');
          _query.clear();
        }
      },
      child: Padding(
        padding: AppDimensions.paddingPage,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Pacientes', style: AppTypography.heading2(context)),
                      Text('Pacientes asociados a esta organización',
                          style: AppTypography.bodySmall(context)
                              .copyWith(color: colors.textMuted)),
                    ],
                  ),
                ),
                if (_hasEffectiveCapability(PatientCaps.write)) ...[
                  ShadButton.outline(
                    leading: const Icon(LucideIcons.inbox, size: 16),
                    onPressed: () => context.push('/patients/join-requests'),
                    child: const Text('Solicitudes'),
                  ),
                  AppDimensions.hGap8,
                ],
                if (_can(PatientCaps.write))
                  ShadButton(
                    leading: const Icon(LucideIcons.userPlus, size: 16),
                    onPressed: _register,
                    child: const Text('Registrar paciente'),
                  ),
              ],
            ),
            AppDimensions.gap16,
            if (_org == null)
              const Expanded(child: Center(child: Text('Elige una organización activa.')))
            else ...[
              Wrap(
                spacing: AppDimensions.space12,
                runSpacing: AppDimensions.space8,
                crossAxisAlignment: WrapCrossAlignment.end,
                children: [
                  SizedBox(
                    width: 210,
                    child: ShadSelect<String>(
                      initialValue: _mode,
                      options: [
                        for (final e in _modes.entries)
                          ShadOption(value: e.key, child: Text(e.value)),
                      ],
                      selectedOptionBuilder: (context, v) => Text('Buscar por ${_modes[v]}'),
                      onChanged: (v) => setState(() => _mode = v ?? 'name'),
                    ),
                  ),
                  if (_mode == 'name')
                    SizedBox(
                      width: 320,
                      child: ShadInput(
                        controller: _query,
                        placeholder: const Text('Nombre (sin importar acentos)'),
                        leading: const Icon(LucideIcons.search, size: 16),
                        onChanged: _onQuery,
                      ),
                    )
                  else ...[
                    if (_mode == 'document')
                      SizedBox(
                        width: 140,
                        child: ShadSelect<String>(
                          initialValue: _docType,
                          options: [
                            for (final e in documentTypes.entries)
                              ShadOption(value: e.key, child: Text(e.value)),
                          ],
                          selectedOptionBuilder: (context, v) => Text(documentTypes[v] ?? v),
                          onChanged: (v) => setState(() => _docType = v ?? 'CURP'),
                        ),
                      ),
                    SizedBox(
                      width: 260,
                      child: ShadInput(
                        controller: _exact,
                        placeholder: Text(_mode == 'document'
                            ? 'Número exacto'
                            : _mode == 'phone'
                                ? 'Teléfono verificado'
                                : 'Correo verificado'),
                        onSubmitted: (_) => _searchExact(),
                      ),
                    ),
                    ShadButton.outline(onPressed: _searchExact, child: const Text('Buscar')),
                  ],
                  if (_mode == 'name')
                    BlocBuilder<PatientsListCubit, PatientsListState>(
                      buildWhen: (a, b) => a.status != b.status,
                      builder: (context, state) => SizedBox(
                        width: 160,
                        child: ShadSelect<String>(
                          initialValue: state.status,
                          options: const [
                            ShadOption(value: 'ACTIVE', child: Text('Activos')),
                            ShadOption(value: 'INACTIVE', child: Text('Inactivos')),
                          ],
                          selectedOptionBuilder: (context, v) =>
                              Text(v == 'ACTIVE' ? 'Activos' : 'Inactivos'),
                          onChanged: (v) => context
                              .read<PatientsListCubit>()
                              .load(_org!, status: v ?? 'ACTIVE'),
                        ),
                      ),
                    ),
                ],
              ),
              AppDimensions.gap16,
              Expanded(child: _PatientsList(onOpen: (id) => context.go('/patients/$id'))),
            ],
          ],
        ),
      ),
    );
  }
}

class _PatientsList extends StatelessWidget {
  const _PatientsList({required this.onOpen});

  final ValueChanged<String> onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    return BlocBuilder<PatientsListCubit, PatientsListState>(
      builder: (context, state) {
        if (state.loading && state.items.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }
        if (state.error != null && state.items.isEmpty) {
          return Center(child: Text(state.error!, style: TextStyle(color: colors.error)));
        }
        if (state.items.isEmpty) {
          return Center(
            child: Text(
              state.exactSearch || state.query.isNotEmpty
                  ? 'Ningún paciente coincide en esta organización.'
                  : 'Aún no hay pacientes registrados.',
              style: AppTypography.bodyMedium(context).copyWith(color: colors.textMuted),
            ),
          );
        }
        return ListView.separated(
          itemCount: state.items.length + (state.nextToken != null ? 1 : 0),
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (context, i) {
            if (i == state.items.length) {
              return Padding(
                padding: const EdgeInsets.all(AppDimensions.space16),
                child: Center(
                  child: ShadButton.outline(
                    onPressed: () => context.read<PatientsListCubit>().loadMore(),
                    child: const Text('Cargar más'),
                  ),
                ),
              );
            }
            final p = state.items[i];
            return ListTile(
              onTap: () => onOpen(p.patientId),
              leading: CircleAvatar(
                backgroundColor: colors.primaryContainer,
                child: Text(p.fullName.isNotEmpty ? p.fullName[0].toUpperCase() : '?',
                    style: TextStyle(color: colors.primary)),
              ),
              title: Text(p.fullName),
              subtitle: Text([
                '${formatDate(p.birthDate)} · ${ageOf(p.birthDate)} años',
                if (p.document != null) '${p.document!.type} ${p.document!.number}',
              ].join(' · ')),
              trailing: StatusBadge(
                label: p.status == 'ACTIVE' ? 'Activo' : 'Inactivo',
                type: p.status == 'ACTIVE' ? StatusType.success : StatusType.neutral,
              ),
            );
          },
        );
      },
    );
  }
}
