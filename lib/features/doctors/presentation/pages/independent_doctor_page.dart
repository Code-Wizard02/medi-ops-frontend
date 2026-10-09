import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../shared/theme/app_colors.dart';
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
    final pageController = usePageController();
    final currentPage = useState(0);

    final licenseController = useTextEditingController();
    final specialtyController = useTextEditingController();
    final orgNameController = useTextEditingController();
    final phoneController = useTextEditingController();
    final bioController = useTextEditingController();

    final colors = AppColors.of(context);

    void nextStep() {
      if (currentPage.value < 1) {
        pageController.nextPage(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOut);
      }
    }

    void prevStep() {
      if (currentPage.value > 0) {
        pageController.previousPage(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeInOut);
      } else {
        context.go('/onboarding/route-selection');
      }
    }

    void submitForm() {
      if (formKey.currentState!.validate()) {
        context.read<DoctorsCubit>().createIndependentDoctor(
              licenseNumber: licenseController.text.trim(),
              specialty: specialtyController.text.trim(),
              organizationName: orgNameController.text.trim().isEmpty
                  ? null
                  : orgNameController.text.trim(),
              timeZone: 'America/Mexico_City',
              phoneNumber: phoneController.text.trim(),
              bio: bioController.text.trim(),
            );
      }
    }

    return AppScaffold(
      title: 'Práctica Independiente',
      showBackButton: true,
      onBackPressed: prevStep,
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
          child: Column(
            children: [
              Expanded(
                child: PageView(
                  controller: pageController,
                  physics: const NeverScrollableScrollPhysics(),
                  onPageChanged: (index) => currentPage.value = index,
                  children: [
                    // STEP 0: Professional Info
                    FormPageLayout(
                      icon: LucideIcons.stethoscope,
                      title: 'Perfil Profesional',
                      subtitle:
                          'Ingresa tus datos médicos para habilitar tus recetas y expediente.',
                      maxWidth: AppDimensions.maxWidthMedium,
                      actionButton: ShadButton(
                        onPressed: nextStep,
                        width: double.infinity,
                        child: const Text('Siguiente'),
                      ),
                      children: [
                        ShadInputFormField(
                          id: 'license',
                          label: const Text('Cédula Profesional *'),
                          controller: licenseController,
                          placeholder: const Text('Ej. 1234567'),
                          validator: (v) {
                            if (v.isEmpty) return 'La cédula es requerida';
                            return null;
                          },
                        ),
                        AppDimensions.gap16,
                        ShadInputFormField(
                          id: 'specialty',
                          label:
                              const Text('Especialidad Principal (Opcional)'),
                          controller: specialtyController,
                          placeholder:
                              const Text('Ej. Pediatría, Medicina General...'),
                        ),
                      ],
                    ),
                    // STEP 1: Practice Info
                    FormPageLayout(
                      icon: LucideIcons.building,
                      title: 'Datos de tu Consultorio',
                      subtitle: 'Información de tu práctica médica privada.',
                      maxWidth: AppDimensions.maxWidthMedium,
                      actionButton: BlocBuilder<DoctorsCubit, DoctorsState>(
                        builder: (context, state) {
                          final isLoading = state is DoctorsLoading ||
                              context.watch<OnboardingCubit>().state
                                  is OnboardingLoading;
                          return isLoading
                              ? const AppLoading()
                              : ShadButton(
                                  onPressed: submitForm,
                                  width: double.infinity,
                                  child: const Text(
                                      'Crear Práctica Independiente'),
                                );
                        },
                      ),
                      children: [
                        ShadInputFormField(
                          id: 'orgName',
                          label:
                              const Text('Nombre del Consultorio (Opcional)'),
                          controller: orgNameController,
                          placeholder: const Text('Ej. Consultorio Dr. Pérez'),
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
                          placeholder: const Text(
                              'Cuéntales a tus pacientes sobre ti...'),
                          maxLines: 3,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              // Dots Indicator
              Padding(
                padding: const EdgeInsets.only(bottom: AppDimensions.space24),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(2, (index) {
                    final isActive = currentPage.value == index;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: isActive ? 12 : 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: isActive ? colors.primary : colors.border,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    );
                  }),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}