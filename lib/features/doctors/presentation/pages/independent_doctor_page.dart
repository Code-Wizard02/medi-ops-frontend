import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../../shared/widgets/app_loading.dart';
import '../../../../shared/widgets/app_scaffold.dart';
import '../../../../shared/widgets/form_page_layout.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../onboarding/presentation/cubits/onboarding_cubit.dart';
import '../../../onboarding/presentation/cubits/onboarding_state.dart';
import '../cubits/doctors_cubit.dart';
import '../cubits/doctors_state.dart';

class IndependentDoctorPage extends StatelessWidget {
  const IndependentDoctorPage({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => serviceLocator<DoctorsCubit>()),
        BlocProvider(create: (_) => serviceLocator<OnboardingCubit>()),
      ],
      child: const _IndependentDoctorView(),
    );
  }
}

class _IndependentDoctorView extends HookWidget {
  const _IndependentDoctorView();

  @override
  Widget build(BuildContext context) {
    final formKey = useMemoized(() => GlobalKey<FormState>());

    final licenseController = useTextEditingController();
    final specialtyController = useTextEditingController();
    final phoneController = useTextEditingController();
    final bioController = useTextEditingController();

    void submitForm() {
      if (formKey.currentState!.validate()) {
        context.read<DoctorsCubit>().createIndependentDoctor(
              licenseNumber: licenseController.text.trim(),
              specialty: specialtyController.text.trim(),
              organizationName: null,
              timeZone: 'America/Mexico_City',
              phoneNumber: phoneController.text.trim().isEmpty
                  ? null
                  : phoneController.text.trim(),
              bio: bioController.text.trim().isEmpty
                  ? null
                  : bioController.text.trim(),
            );
      }
    }

    return AppScaffold(
      title: 'Práctica Independiente',
      showBackButton: true,
      onBackPressed: () => context.go('/onboarding/route-selection'),
      body: MultiBlocListener(
        listeners: [
          BlocListener<DoctorsCubit, DoctorsState>(
            listener: (context, state) {
              if (state is DoctorsFailureState) {
                ShadToaster.of(context).show(
                  ShadToast.destructive(
                    title: const Text('Error al configurar perfil'),
                    description: Text(state.message),
                  ),
                );
              } else if (state is IndependentDoctorCreated) {
                context.read<OnboardingCubit>().advanceStep(
                      expectedStep: 'ROUTE_SELECTED',
                      nextStep: 'COMPLETED',
                    );
              }
            },
          ),
          BlocListener<OnboardingCubit, OnboardingState>(
            listener: (context, state) {
              if (state is OnboardingFailureState) {
                ShadToaster.of(context).show(
                  ShadToast.destructive(
                    title: const Text('Error al avanzar onboarding'),
                    description: Text(state.message),
                  ),
                );
              } else if (state is OnboardingLoaded) {
                if (state.status.currentStep == 'COMPLETED') {
                  context.read<AuthCubit>().initialize();
                }
              }
            },
          ),
        ],
        child: Form(
          key: formKey,
          child: FormPageLayout(
            icon: LucideIcons.stethoscope,
            title: 'Perfil Profesional',
            subtitle:
                'Ingresa tus datos médicos para habilitar tu práctica médica independiente.',
            maxWidth: AppDimensions.maxWidthMedium,
            actionButton: BlocBuilder<DoctorsCubit, DoctorsState>(
              builder: (context, state) {
                final isLoading = state is DoctorsLoading ||
                    context.watch<OnboardingCubit>().state is OnboardingLoading;
                return isLoading
                    ? const AppLoading()
                    : ShadButton(
                        onPressed: submitForm,
                        width: double.infinity,
                        child: const Text('Completar Registro'),
                      );
              },
            ),
            children: [
              ShadInputFormField(
                id: 'license',
                label: const Text('Cédula Profesional *'),
                controller: licenseController,
                placeholder: const Text('Ej. 1234567'),
                validator: _validateLicense,
              ),
              AppDimensions.gap16,
              ShadInputFormField(
                id: 'specialty',
                label: const Text('Especialidad Principal *'),
                controller: specialtyController,
                placeholder:
                    const Text('Ej. Pediatría, Medicina General...'),
                validator: (v) =>
                    v.trim().length < 2 ? 'La especialidad es requerida' : null,
              ),
              AppDimensions.gap16,
              ShadInputFormField(
                id: 'phone',
                label: const Text('Teléfono de Contacto (Opcional)'),
                controller: phoneController,
                placeholder: const Text('Ej. +52 55 1234 5678'),
                keyboardType: TextInputType.phone,
              ),
              AppDimensions.gap16,
              ShadInputFormField(
                id: 'bio',
                label: const Text('Biografía (Opcional)'),
                controller: bioController,
                placeholder:
                    const Text('Cuéntales a tus pacientes sobre ti...'),
                maxLines: 3,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// El backend exige entre 6 y 12 caracteres alfanuméricos (HU-003).
String? _validateLicense(String v) {
  final clean = v.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
  if (clean.isEmpty) return 'La cédula es requerida';
  if (clean.length < 6 || clean.length > 12) {
    return 'La cédula debe tener entre 6 y 12 caracteres alfanuméricos';
  }
  return null;
}
