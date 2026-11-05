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
import '../cubits/organizations_cubit.dart';
import '../cubits/organizations_state.dart';

class CreateOrganizationPage extends StatelessWidget {
  const CreateOrganizationPage({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => serviceLocator<OrganizationsCubit>()),
        BlocProvider(create: (_) => serviceLocator<OnboardingCubit>()),
      ],
      child: const _CreateOrganizationView(),
    );
  }
}

class _CreateOrganizationView extends HookWidget {
  const _CreateOrganizationView();

  @override
  Widget build(BuildContext context) {
    final formKey = useMemoized(() => GlobalKey<FormState>());
    final pageController = usePageController();
    final currentPage = useState(0);

    // Form fields
    final nameController = useTextEditingController();
    final typeValue = useState<String>('CLINIC');
    final roleValue = useState<String>('NONE');
    final licenseController = useTextEditingController();
    final specialtyController = useTextEditingController();
    final phoneController = useTextEditingController();
    final bioController = useTextEditingController();

    final colors = AppColors.of(context);

    void nextStep() {
      if (currentPage.value < 2 && formKey.currentState!.validate()) {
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
        if (roleValue.value == 'DOCTOR') {
          if (licenseController.text.trim().isEmpty) {
            ShadToaster.of(context).show(const ShadToast.destructive(
              description: Text('La cédula es requerida si eres médico.'),
            ));
            return;
          }
        }
        context.read<OrganizationsCubit>().createOrganization(
              name: nameController.text.trim(),
              type: typeValue.value,
              operationalRole: roleValue.value,
              timeZone: 'America/Mexico_City', // Default for now
              licenseNumber: licenseController.text.trim(),
              specialty: specialtyController.text.trim(),
              phoneNumber: phoneController.text.trim(),
              bio: bioController.text.trim(),
            );
      }
    }

    return AppScaffold(
      title: 'Crear Organización',
      showBackButton: true,
      onBackPressed: prevStep,
      body: MultiBlocListener(
        listeners: [
          BlocListener<OrganizationsCubit, OrganizationsState>(
            listener: (context, state) {
              if (state is OrganizationsFailureState) {
                ShadToaster.of(context).show(
                  ShadToast.destructive(
                    title: const Text('Error al crear organización'),
                    description: Text(state.message),
                  ),
                );
              } else if (state is OrganizationCreated) {
                context.read<OnboardingCubit>().advanceStep(
                      expectedStep: 'ROUTE_SELECTED',
                      nextStep: 'COMPLETED',
                    );
              } else if (state is ActiveOrganizationLoaded) {
                // Once the organization is successfully activated, finalize auth redirect
                context.read<AuthCubit>().initialize();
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
                  final orgState = context.read<OrganizationsCubit>().state;
                  if (orgState is OrganizationCreated) {
                    // Activate it now that the backend allows it (Onboarding is COMPLETED)
                    context
                        .read<OrganizationsCubit>()
                        .setActiveOrganization(orgState.organization.id);
                  } else {
                    context.read<AuthCubit>().initialize();
                  }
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
                    // STEP 0: Básicos
                    FormPageLayout(
                      icon: LucideIcons.building2,
                      title: 'Datos Generales',
                      subtitle:
                          'Ingresa la información básica de tu organización.',
                      actionButton: ShadButton(
                        width: double.infinity,
                        onPressed: nextStep,
                        child: const Text('Siguiente'),
                      ),
                      children: [
                        ShadInputFormField(
                          controller: nameController,
                          label: const Text('Nombre *'),
                          placeholder: const Text('Ej. Clínica San José'),
                          validator: (value) {
                            if (value.trim().length < 3) {
                              return 'El nombre debe tener al menos 3 caracteres';
                            }
                            return null;
                          },
                        ),
                        AppDimensions.gap16,
                        ShadSelect<String>(
                          initialValue: typeValue.value,
                          onChanged: (v) {
                            if (v != null) typeValue.value = v;
                          },
                          options: const [
                            ShadOption(value: 'CLINIC', child: Text('Clínica')),
                            ShadOption(
                                value: 'MEDICAL_CENTER',
                                child: Text('Centro Médico')),
                          ],
                          selectedOptionBuilder: (context, value) => Text(
                              value == 'CLINIC' ? 'Clínica' : 'Centro Médico'),
                          placeholder: const Text('Tipo de Organización'),
                        ),
                      ],
                    ),
                    // STEP 1: Rol y Contacto
                    FormPageLayout(
                      icon: LucideIcons.userCog,
                      title: 'Tu Rol y Contacto',
                      subtitle: 'Define cómo administrarás la organización.',
                      actionButton: ShadButton(
                        width: double.infinity,
                        onPressed: nextStep,
                        child: const Text('Siguiente'),
                      ),
                      children: [
                        ShadSelect<String>(
                          initialValue: roleValue.value,
                          onChanged: (v) {
                            if (v != null) roleValue.value = v;
                          },
                          options: const [
                            ShadOption(
                                value: 'NONE',
                                child: Text('Solo Administrador')),
                            ShadOption(
                                value: 'DOCTOR',
                                child: Text('Administrador y Médico')),
                          ],
                          selectedOptionBuilder: (context, value) => Text(
                              value == 'NONE'
                                  ? 'Solo Administrador'
                                  : 'Administrador y Médico'),
                          placeholder: const Text('Tu Rol'),
                        ),
                        AppDimensions.gap16,
                        ShadInputFormField(
                          controller: phoneController,
                          label: const Text('Teléfono de Contacto (Opcional)'),
                          placeholder: const Text('Ej. +52 55 1234 5678'),
                        ),
                      ],
                    ),
                    // STEP 2: Perfil Profesional
                    FormPageLayout(
                      icon: LucideIcons.stethoscope,
                      title: 'Perfil Profesional',
                      subtitle: roleValue.value == 'DOCTOR'
                          ? 'Información requerida para tu perfil médico.'
                          : 'Información adicional de la clínica.',
                      actionButton:
                          BlocBuilder<OrganizationsCubit, OrganizationsState>(
                        builder: (context, state) {
                          final isLoading = state is OrganizationsLoading ||
                              context.watch<OnboardingCubit>().state
                                  is OnboardingLoading;
                          return isLoading
                              ? const AppLoading()
                              : ShadButton(
                                  width: double.infinity,
                                  onPressed: submitForm,
                                  child: const Text('Finalizar y Crear'),
                                );
                        },
                      ),
                      children: [
                        if (roleValue.value == 'DOCTOR') ...[
                          ShadInputFormField(
                            controller: licenseController,
                            label: const Text('Cédula Profesional *'),
                            placeholder: const Text('Ej. 1234567'),
                            validator: (v) {
                              final clean =
                                  v.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
                              if (clean.isEmpty) {
                                return 'La cédula es requerida';
                              }
                              if (clean.length < 6 || clean.length > 12) {
                                return 'La cédula debe tener entre 6 y 12 caracteres alfanuméricos';
                              }
                              return null;
                            },
                          ),
                          AppDimensions.gap16,
                          ShadInputFormField(
                            controller: specialtyController,
                            label: const Text('Especialidad *'),
                            placeholder: const Text('Ej. Pediatría'),
                            validator: (v) => v.trim().length < 2
                                ? 'La especialidad es requerida'
                                : null,
                          ),
                          AppDimensions.gap16,
                        ],
                        ShadInputFormField(
                          controller: bioController,
                          label:
                              const Text('Biografía / Descripción (Opcional)'),
                          placeholder: const Text('Cuéntanos más...'),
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
                  children: List.generate(3, (index) {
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