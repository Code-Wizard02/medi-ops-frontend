import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../ui/design_system/design_system.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';

const _verification = <String, UiStatusLabel>{
  'VERIFIED': ('Verificada', UiTone.success),
  'UNVERIFIED': ('Sin verificar', UiTone.warning),
  'PENDING': ('En revisión', UiTone.warning),
  'REJECTED': ('Rechazada', UiTone.error),
};

/// Perfil profesional: lo que ven los pacientes en el directorio y al agendar. El
/// servidor aún no permite editarlo, así que sólo se muestra.
class ProfessionalInfoPage extends StatelessWidget {
  const ProfessionalInfoPage({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthCubit>().state;
    final doctor = auth is Authenticated ? auth.profile.doctorProfile : null;
    final ui = context.ui;
    final pad = context.uiPagePad;
    final status = doctor == null
        ? null
        : _verification[doctor.verificationStatus] ?? ('En revisión', UiTone.warning);
    final bio = doctor?.bio;
    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        UiSubpageHeader(
          title: 'Perfil profesional',
          subtitle: doctor == null
              ? null
              : 'Así te ven los pacientes en el directorio y al agendar.',
          backLabel: 'Perfil',
          onBack: () => context.canPop() ? context.pop() : context.go('/profile'),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: pad),
          child: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: doctor == null
                  ? const UiCard(
                      child: UiEmptyState(
                        icon: Icons.medical_services_outlined,
                        title: 'No tienes perfil profesional',
                        body: 'Se crea cuando registras tu consultorio como médico.',
                      ),
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        UiCard(
                          padding: EdgeInsets.zero,
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: UiDataGrid(
                              children: [
                                UiDatum(label: 'Cédula profesional', value: doctor.licenseNumber),
                                UiDatum(
                                  label: 'Estado',
                                  emptyLabel: '',
                                  extra: UiStatusChip(status!.$1, tone: status.$2),
                                ),
                                UiDatum(
                                  label: 'Especialidad',
                                  value: [
                                    doctor.specialty,
                                    ...doctor.subspecialties,
                                  ].where((s) => s.isNotEmpty).join(' · '),
                                ),
                                UiDatum(
                                  label: 'Sobre ti',
                                  value: bio == null || bio.isEmpty ? null : bio,
                                  wide: true,
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text('Por ahora no se puede cambiar desde la app.', style: ui.text.meta),
                      ],
                    ),
            ),
          ),
        ),
      ],
    );
  }
}
