import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../shared/theme/app_colors.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/theme/app_typography.dart';
import '../../../clinical/presentation/components/clinical_dialogs.dart' show openSignedUrl;
import '../../../organizations/presentation/cubits/organizations_cubit.dart';
import '../../../organizations/presentation/cubits/organizations_state.dart';
import '../../../patients/presentation/components/patient_dialogs.dart' show activeOrganizationId;
import '../../domain/prescription_models.dart';
import '../../infrastructure/prescriptions_repository.dart';
import '../components/prescription_widgets.dart';

/// Recetas que firmó el médico en la organización activa, por periodo (HU-040, AP-92).
///
/// No abre expedientes: el nombre del paciente es el que quedó en la receta.
class IssuedPrescriptionsPage extends StatefulWidget {
  const IssuedPrescriptionsPage({super.key});

  @override
  State<IssuedPrescriptionsPage> createState() => _IssuedPrescriptionsPageState();
}

class _IssuedPrescriptionsPageState extends State<IssuedPrescriptionsPage> {
  int _days = 30;
  String? _status;

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    Widget chip(String label, bool selected, VoidCallback onTap) => selected
        ? ShadButton.secondary(size: ShadButtonSize.sm, onPressed: () {}, child: Text(label))
        : ShadButton.ghost(size: ShadButtonSize.sm, onPressed: onTap, child: Text(label));
    return BlocBuilder<OrganizationsCubit, OrganizationsState>(
      builder: (context, _) {
        final org = activeOrganizationId(context);
        if (org == null) return const Center(child: CircularProgressIndicator());
        return SingleChildScrollView(
          padding: AppDimensions.paddingPage,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Recetas emitidas', style: AppTypography.heading2(context)),
              AppDimensions.gap4,
              Text(
                'Las recetas que firmaste en esta organización. Son informativas, sin validez '
                'oficial.',
                style: AppTypography.bodySmall(context).copyWith(color: colors.textMuted),
              ),
              AppDimensions.gap16,
              Wrap(
                spacing: AppDimensions.space8,
                runSpacing: AppDimensions.space8,
                children: [
                  for (final (days, label) in const [
                    (30, 'Últimos 30 días'),
                    (90, 'Últimos 90 días'),
                    (365, 'Último año'),
                  ])
                    chip(label, _days == days, () => setState(() => _days = days)),
                  const SizedBox(width: AppDimensions.space16),
                  for (final (status, label) in const [
                    (null, 'Todas'),
                    ('EMITTED', 'Vigentes'),
                    ('CANCELLED', 'Canceladas'),
                  ])
                    chip(label, _status == status, () => setState(() => _status = status)),
                ],
              ),
              AppDimensions.gap16,
              _IssuedList(
                key: ValueKey('$org/$_days/$_status'),
                org: org,
                days: _days,
                status: _status,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _IssuedList extends StatefulWidget {
  const _IssuedList({super.key, required this.org, required this.days, this.status});

  final String org;
  final int days;
  final String? status;

  @override
  State<_IssuedList> createState() => _IssuedListState();
}

class _IssuedListState extends State<_IssuedList> {
  final _repo = serviceLocator<PrescriptionsRepository>();
  final List<Prescription> _items = [];
  String? _next;
  String? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final now = DateTime.now();
    final result = await _repo.issued(
      widget.org,
      from: now.subtract(Duration(days: widget.days)),
      to: now,
      status: widget.status,
      nextToken: _next,
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      switch (result) {
        case Success(value: final page):
          _items.addAll(page.items);
          _next = page.nextToken;
        case FailureResult(failure: final f):
          _error = f.message;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = AppColors.of(context);
    if (_loading && _items.isEmpty) return const Center(child: CircularProgressIndicator());
    if (_error != null) return Text(_error!);
    if (_items.isEmpty) {
      return Text(
        'No emitiste recetas en este periodo.',
        style: AppTypography.bodyMedium(context).copyWith(color: colors.textMuted),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final rx in _items)
          PrescriptionTile(
            rx: rx,
            showPatient: true,
            actions: [
              ShadButton.ghost(
                size: ShadButtonSize.sm,
                leading: const Icon(LucideIcons.fileDown, size: 14),
                onPressed: () => openSignedUrl(
                  context,
                  _repo.pdf(rx.organizationId, rx.patientId, rx.prescriptionId),
                ),
                child: const Text('PDF'),
              ),
              ShadButton.ghost(
                size: ShadButtonSize.sm,
                onPressed: () => context.go('/patients/${rx.patientId}'),
                child: const Text('Ver paciente'),
              ),
            ],
          ),
        if (_next != null)
          Center(
            child: ShadButton.outline(
              size: ShadButtonSize.sm,
              onPressed: () {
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
