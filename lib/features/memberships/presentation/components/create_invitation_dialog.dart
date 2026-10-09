import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:get_it/get_it.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../../shared/presentation/utils/modal_utils.dart';
import '../../../../shared/theme/app_dimensions.dart';
import '../../../invitations/presentation/cubits/create_invitation_cubit.dart';

class CreateInvitationDialog extends StatefulWidget {
  const CreateInvitationDialog({super.key, required this.organizationId});

  final String organizationId;

  /// Devuelve el enlace público de la invitación creada, o null si se canceló.
  static Future<String?> show(BuildContext context, String organizationId) {
    return AppModalUtils.showResponsiveModal<String>(
      context: context,
      title: 'Invitar Miembro',
      description: 'Genera una invitación para un nuevo colaborador.',
      icon: LucideIcons.userPlus,
      child: BlocProvider(
        create: (_) => GetIt.I<CreateInvitationCubit>(),
        child: CreateInvitationDialog(organizationId: organizationId),
      ),
    );
  }

  @override
  State<CreateInvitationDialog> createState() => _CreateInvitationDialogState();
}

class _CreateInvitationDialogState extends State<CreateInvitationDialog> {
  final _emailController = TextEditingController();
  final _formKey = GlobalKey<ShadFormState>();
  String _selectedGovernance = 'MEMBER';
  String _selectedOperational = 'NONE';
  final int _expiresInDays = 7;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  void _submit() {
    if (_formKey.currentState?.validate() ?? false) {
      context.read<CreateInvitationCubit>().submit(
            organizationId: widget.organizationId,
            email: _emailController.text.trim(),
            governanceRole: _selectedGovernance,
            operationalRole: _selectedOperational,
            expiresInDays: _expiresInDays,
          );
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<CreateInvitationCubit, CreateInvitationState>(
      listener: (context, state) {
        if (state is CreateInvitationSuccess) {
          final link = '${Uri.base.origin}/#/invitaciones/${state.token}';
          Navigator.of(context).pop(link);
        } else if (state is CreateInvitationFailure) {
          ShadToaster.of(context).show(
            ShadToast.destructive(
              title: const Text('Error al enviar invitación'),
              description: Text(state.message),
            ),
          );
        }
      },
      builder: (context, state) {
        final isLoading = state is CreateInvitationLoading;

        return Padding(
          padding: const EdgeInsets.all(AppDimensions.space16),
          child: ShadForm(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                ShadInputFormField(
                  controller: _emailController,
                  label: const Text('Correo electrónico'),
                  placeholder: const Text('usuario@clinica.com'),
                  validator: (v) {
                    if (v.isEmpty) return 'Requerido';
                    if (!RegExp(
                            r'^.+@[a-zA-Z]+\.{1}[a-zA-Z]+(\.{0,1}[a-zA-Z]+)$')
                        .hasMatch(v)) {
                      return 'Correo inválido';
                    }
                    return null;
                  },
                  enabled: !isLoading,
                ),
                AppDimensions.gap16,
                ShadSelectFormField<String>(
                  initialValue: _selectedGovernance,
                  label: const Text('Rol de Gobernanza'),
                  options: const [
                    ShadOption(value: 'MEMBER', child: Text('Miembro regular')),
                    ShadOption(value: 'ADMIN', child: Text('Administrador')),
                  ],
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedGovernance = val);
                  },
                  selectedOptionBuilder: (context, value) {
                    return Text(
                        value == 'ADMIN' ? 'Administrador' : 'Miembro regular');
                  },
                  enabled: !isLoading,
                ),
                AppDimensions.gap16,
                ShadSelectFormField<String>(
                  initialValue: _selectedOperational,
                  label: const Text('Rol Operativo'),
                  options: const [
                    ShadOption(
                        value: 'NONE', child: Text('Ninguno (Sólo gestión)')),
                    ShadOption(
                        value: 'DOCTOR',
                        child: Text('Médico (Atiende pacientes)')),
                    ShadOption(value: 'NURSE', child: Text('Enfermero/a')),
                    ShadOption(
                        value: 'RECEPTIONIST', child: Text('Recepcionista')),
                  ],
                  onChanged: (val) {
                    if (val != null) setState(() => _selectedOperational = val);
                  },
                  selectedOptionBuilder: (context, value) {
                    switch (value) {
                      case 'DOCTOR':
                        return const Text('Médico (Atiende pacientes)');
                      case 'NURSE':
                        return const Text('Enfermero/a');
                      case 'RECEPTIONIST':
                        return const Text('Recepcionista');
                      case 'NONE':
                      default:
                        return const Text('Ninguno (Sólo gestión)');
                    }
                  },
                  enabled: !isLoading,
                ),
                AppDimensions.gap24,
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    ShadButton.ghost(
                      onPressed:
                          isLoading ? null : () => Navigator.of(context).pop(),
                      child: const Text('Cancelar'),
                    ),
                    AppDimensions.hGap8,
                    ShadButton(
                      onPressed: isLoading ? null : _submit,
                      child: isLoading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Enviar Invitación'),
                    ),
                  ],
                ),
                if (MediaQuery.of(context).size.width < 768)
                  AppDimensions.gap16,
              ],
            ),
          ),
        );
      },
    );
  }
}

// El correo puede tardar o no llegar (SES en sandbox): el enlace se muestra para
// copiarlo y compartirlo por otro medio.
void showInvitationLink(BuildContext context, String link) {
  showShadDialog<void>(
    context: context,
    builder: (dialogContext) => ShadDialog(
      title: const Text('Invitación enviada'),
      description: const Text(
          'El invitado recibirá un correo con este enlace. También puedes copiarlo y compartirlo.'),
      actions: [
        ShadButton.outline(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Cerrar'),
        ),
        ShadButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: link));
            if (dialogContext.mounted) Navigator.of(dialogContext).pop();
          },
          child: const Text('Copiar enlace'),
        ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppDimensions.space8),
        child: SelectableText(link),
      ),
    ),
  );
}
