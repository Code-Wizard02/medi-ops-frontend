import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/notifications/native_notifications.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../patients/infrastructure/patients_repository.dart';
import '../../../patients/presentation/components/patient_dialogs.dart';
import '../components/notification_preferences_section.dart';

/// «Avisos y recordatorios» (`/notificaciones/preferencias`, etapa 25): una sola pantalla
/// según quién la abre.
///
/// - Equipo: las de su cuenta (interconsultas y alertas).
/// - Paciente: las de su expediente, que son las que mandan en los avisos de sus citas.
/// - Quien sólo representa a alguien, o con `?cuenta=1`: las de su cuenta.
class NotificationPreferencesPage extends StatefulWidget {
  const NotificationPreferencesPage({super.key, this.account = false});

  /// Las de la cuenta aunque tenga expediente (lo que le llega de sus representados).
  final bool account;

  @override
  State<NotificationPreferencesPage> createState() => _NotificationPreferencesPageState();
}

class _NotificationPreferencesPageState extends State<NotificationPreferencesPage> {
  NotificationContact? _contact;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  Future<void> _resolve() async {
    final email = switch (context.read<AuthCubit>().state) {
      Authenticated(profile: final p) => p.email,
      _ => null,
    };
    final mine = await serviceLocator<PatientsRepository>().me();
    if (!mounted) return;
    setState(() {
      _ready = true;
      _contact = switch (mine) {
        Success(value: final m) => NotificationContact(
          email: (m.patient.email ?? '').isEmpty ? email : m.patient.email,
          phone: m.patient.phone,
          phoneVerified: m.patient.phoneVerified,
          hasRecord: true,
        ),
        FailureResult() => NotificationContact(email: email),
      };
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthCubit>().state;
    final staff =
        auth is Authenticated && auth.profile.memberships.any((m) => m.status == 'ACTIVE');
    final contact = _contact;
    final Widget body;
    if (!_ready || contact == null) {
      body = const Padding(
        padding: EdgeInsets.only(top: 40),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (staff || widget.account || !contact.hasRecord) {
      // La cuenta no tiene correo propio distinto: se avisa al de la sesión.
      final accountEmail = auth is Authenticated ? auth.profile.email : contact.email;
      body = NotificationPreferencesSection.user(
        staff: staff,
        contact: NotificationContact(
          email: accountEmail,
          phone: contact.phone,
          phoneVerified: contact.phoneVerified,
          hasRecord: contact.hasRecord,
        ),
      );
    } else {
      body = NotificationPreferencesSection.patient(contact: contact);
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 40),
      children: [
        UiSubpageHeader(
          title: 'Avisos y recordatorios',
          subtitle: 'Qué te avisamos y por dónde.',
          backLabel: 'Perfil',
          onBack: () => context.canPop() ? context.pop() : context.go('/profile'),
        ),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: context.uiPagePad),
          child: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  body,
                  if (_ready && NativeNotifications.instance.supported) ...[
                    const SizedBox(height: 24),
                    const _PhoneNoticeTest(),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Prueba: un aviso nativo con el sonido de MediOps. Llega a los 5 segundos para que dé tiempo
/// de salir de la app y verlo como lo verá cuando lo mande el servidor.
class _PhoneNoticeTest extends StatelessWidget {
  const _PhoneNoticeTest();

  Future<void> _send(BuildContext context) async {
    final notices = NativeNotifications.instance;
    final allowed = await notices.requestPermission();
    if (!context.mounted) return;
    if (!allowed) {
      toast(
        context,
        'Activa las notificaciones de MediOps en los ajustes del teléfono.',
        error: true,
      );
      return;
    }
    toast(context, 'Sal de la app: el aviso llega en 5 segundos.');
    await Future<void>.delayed(const Duration(seconds: 5));
    await notices.show(
      title: 'Alerta de Ana López',
      body: '«Me siento mareada y con el pecho apretado». Ábrela para atenderla.',
    );
  }

  @override
  Widget build(BuildContext context) {
    return UiSection(
      title: 'Prueba en este teléfono',
      child: UiListItem(
        leading: const UiIconBox(icon: Icons.notifications_active_outlined),
        title: 'Probar un aviso',
        detail: 'Llega en 5 segundos con el sonido de MediOps, aunque estés fuera de la app.',
        chevron: true,
        onTap: () => _send(context),
      ),
    );
  }
}
