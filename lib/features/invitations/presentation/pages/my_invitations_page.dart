import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../domain/entities/invitation.dart';
import '../components/invitation_widgets.dart';
import '../cubits/invitations_cubit.dart';
import '../cubits/invitations_state.dart';

/// Invitaciones recibidas, disponibles también después del alta (HU-005, HU-007a).
///
/// La lista no trae el token: el enlace del correo lo lleva. Pegar el enlace o el
/// código abre la invitación, que se acepta desde su propia pantalla.
class MyInvitationsPage extends StatelessWidget {
  const MyInvitationsPage({super.key, this.cubit});

  /// Para pruebas; por omisión, uno nuevo del localizador.
  final InvitationsCubit? cubit;

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => (cubit ?? serviceLocator<InvitationsCubit>())..fetchMyInvitations(),
      child: const _MyInvitationsView(),
    );
  }
}

class _MyInvitationsView extends StatefulWidget {
  const _MyInvitationsView();

  @override
  State<_MyInvitationsView> createState() => _MyInvitationsViewState();
}

class _MyInvitationsViewState extends State<_MyInvitationsView> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _open() {
    final token = invitationTokenFrom(_code.text);
    if (token != null) context.push('/invitaciones/$token');
  }

  @override
  Widget build(BuildContext context) {
    final pad = context.uiPagePad;
    return BlocBuilder<InvitationsCubit, InvitationsState>(
      builder: (context, state) {
        final now = DateTime.now();
        final Widget list = switch (state) {
          InvitationsFailureState(:final message) => UiNotice(
            tone: UiTone.error,
            icon: Icons.error_outline_rounded,
            title: 'No pudimos cargar tus invitaciones',
            body: message,
            action: UiButton(
              label: 'Reintentar',
              variant: UiButtonVariant.secondary,
              size: UiButtonSize.sm,
              onPressed: context.read<InvitationsCubit>().fetchMyInvitations,
            ),
          ),
          MyInvitationsLoaded(:final invitations) => _list(
            invitations.where((i) => i.status == 'PENDING' && i.expiresAt.isAfter(now)).toList(),
          ),
          _ => const Padding(
            padding: EdgeInsets.all(40),
            child: Center(child: CircularProgressIndicator()),
          ),
        };
        return ListView(
          padding: const EdgeInsets.only(bottom: 40),
          children: [
            UiSubpageHeader(
              title: 'Invitaciones',
              subtitle: 'Para unirte al equipo de una clínica.',
              backLabel: 'Perfil',
              onBack: () => context.canPop() ? context.pop() : context.go('/profile'),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: Align(
                alignment: Alignment.topLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 24,
                    children: [
                      list,
                      UiSection(
                        title: '¿Te llegó un enlace o un código?',
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              UiField(
                                label: 'Enlace o código de la invitación',
                                controller: _code,
                                hint: 'Pégalo aquí',
                                textInputAction: TextInputAction.go,
                                onChanged: (_) => setState(() {}),
                                onSubmitted: (_) => _open(),
                              ),
                              const SizedBox(height: 12),
                              Align(
                                alignment: Alignment.centerLeft,
                                child: UiButton(
                                  label: 'Ver invitación',
                                  variant: UiButtonVariant.secondary,
                                  reason: invitationTokenFrom(_code.text) == null
                                      ? 'Pega el enlace o el código'
                                      : null,
                                  onPressed: invitationTokenFrom(_code.text) == null ? null : _open,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _list(List<Invitation> invitations) {
    if (invitations.isEmpty) {
      return const UiCard(
        child: UiEmptyState(
          icon: Icons.mail_outline_rounded,
          title: 'No tienes invitaciones pendientes',
          body:
              'Cuando una clínica te invite a su equipo te llegará un correo y aparecerá '
              'aquí.',
        ),
      );
    }
    return UiItemList(
      children: [
        for (final inv in invitations)
          UiListItem(
            leading: UiAvatar(name: invitationOrganization(inv), size: 40),
            title: invitationOrganization(inv),
            detail: 'Te invitan al área de ${invitationRole(inv)}',
            meta:
                'Vale hasta el ${invitationValidUntil(inv.expiresAt)} · abre el enlace del correo '
                'para aceptarla',
          ),
      ],
    );
  }
}
