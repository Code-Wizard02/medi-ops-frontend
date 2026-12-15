import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../auth/presentation/cubits/auth_cubit.dart';
import '../../../auth/presentation/cubits/auth_state.dart';
import '../../../patients/infrastructure/patients_repository.dart';
import '../../../patients/presentation/components/patient_dialogs.dart' show toast;
import '../../domain/notifications_models.dart';
import '../../infrastructure/notifications_repository.dart';
import 'notification_labels.dart';

/// Quién ve la pantalla de avisos: cambia lo que se le avisa y lo que puede ajustar.
enum NotificationAudience {
  /// Paciente: los avisos de sus citas salen de las preferencias de su expediente.
  patient,

  /// Alguien del equipo: interconsultas y alertas; sin recordatorio de citas.
  staff,

  /// Cuenta sin expediente ni equipo (representa a alguien): lo que le llega de ellos.
  account,

  /// Un representado, visto por su tutor.
  represented,
}

/// Correo y teléfono a los que se avisa (los del expediente si lo hay). Sin [hasRecord]
/// no hay dónde verificar un número de WhatsApp todavía.
class NotificationContact {
  const NotificationContact({
    this.email,
    this.phone,
    this.phoneVerified = false,
    this.hasRecord = false,
  });

  final String? email;
  final String? phone;
  final bool phoneVerified;
  final bool hasRecord;
}

/// Preferencias de avisos (etapa 25, HU-043/044, AP-104): por dónde (correo y WhatsApp,
/// se guardan solos), cuándo llega el recordatorio (hoja de 6 opciones) y qué avisamos.
/// WhatsApp sin verificar o sin número se resuelve en su propia fila.
class NotificationPreferencesSection extends StatefulWidget {
  const NotificationPreferencesSection({
    super.key,
    required this.target,
    required this.audience,
    this.contact,
    this.patientName,
  });

  /// Las del expediente propio: de ahí salen los avisos y el recordatorio de las citas.
  factory NotificationPreferencesSection.patient({Key? key, NotificationContact? contact}) =>
      NotificationPreferencesSection(
        key: key,
        target: const NotificationPreferencesTarget.patient(),
        audience: NotificationAudience.patient,
        contact: contact,
      );

  /// Las de la cuenta: las usa el equipo y quien representa a alguien.
  factory NotificationPreferencesSection.user({
    Key? key,
    bool staff = false,
    NotificationContact? contact,
  }) => NotificationPreferencesSection(
    key: key,
    target: const NotificationPreferencesTarget.user(),
    audience: staff ? NotificationAudience.staff : NotificationAudience.account,
    contact: contact,
  );

  /// Las de un representado (requiere el permiso «Recibir sus notificaciones»).
  factory NotificationPreferencesSection.represented({
    Key? key,
    required String patientId,
    String? patientName,
  }) => NotificationPreferencesSection(
    key: key,
    target: NotificationPreferencesTarget.represented(patientId),
    audience: NotificationAudience.represented,
    patientName: patientName,
  );

  final NotificationPreferencesTarget target;
  final NotificationAudience audience;
  final NotificationContact? contact;

  /// Nombre del representado.
  final String? patientName;

  @override
  State<NotificationPreferencesSection> createState() => _NotificationPreferencesSectionState();
}

/// En qué está WhatsApp para quien lo ve.
enum _Wa {
  active,

  /// Número verificado y aún sin permiso.
  fresh,

  /// Ya dio el permiso y lo apagó.
  off,
  unverified,
  noNumber,

  /// No hay dónde verificar un número (cuenta sin expediente).
  unavailable,
}

class _NotificationPreferencesSectionState extends State<NotificationPreferencesSection> {
  final _repo = serviceLocator<NotificationsRepository>();
  NotificationPreferences? _prefs;
  late NotificationContact? _contact = widget.contact;

  /// Las de la cuenta del tutor (sólo para un representado: qué le llega a él).
  NotificationPreferences? _mine;
  bool _loading = true;
  bool _saving = false;
  NotificationsFailure? _loadError;

  /// El servidor dijo que no hay un WhatsApp verificado.
  bool _waRejected = false;

  NotificationAudience get _who => widget.audience;
  bool get _rep => _who == NotificationAudience.represented;
  bool get _staff => _who == NotificationAudience.staff;
  bool get _hasReminder => _who == NotificationAudience.patient || _rep;

  String get _first {
    final name = (widget.patientName ?? '').trim();
    return name.isEmpty ? 'tu representado' : name.split(RegExp(r'\s+')).first;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant NotificationPreferencesSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.target.path != widget.target.path) _load();
  }

  String? _accountEmail() {
    try {
      final auth = context.read<AuthCubit>().state;
      return auth is Authenticated ? auth.profile.email : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _load() async {
    final accountEmail = _accountEmail();
    setState(() {
      _loading = true;
      _loadError = null;
    });
    final results = await Future.wait([
      _repo.getPreferences(widget.target),
      if (_rep) _repo.getPreferences(const NotificationPreferencesTarget.user()),
    ]);
    final contact = _contact ?? (_rep ? null : await _loadContact(accountEmail));
    if (!mounted) return;
    setState(() {
      _contact = contact;
      _loading = false;
      switch (results.first) {
        case Success(value: final env):
          _prefs = env.preferences;
        case FailureResult(failure: final f):
          _loadError = f is NotificationsFailure ? f : NotificationsFailure(f.message);
      }
      if (results.elementAtOrNull(1) case Success(value: final env)) {
        _mine = env.preferences;
      }
    });
  }

  /// Correo y teléfono del expediente propio (o el correo de la cuenta si no lo hay).
  Future<NotificationContact?> _loadContact(String? accountEmail) async {
    try {
      final mine = await serviceLocator<PatientsRepository>().me();
      return switch (mine) {
        Success(value: final m) => NotificationContact(
          email: (m.patient.email ?? '').isEmpty ? accountEmail : m.patient.email,
          phone: m.patient.phone,
          phoneVerified: m.patient.phoneVerified,
          hasRecord: true,
        ),
        FailureResult() => NotificationContact(email: accountEmail),
      };
    } catch (_) {
      return NotificationContact(email: accountEmail);
    }
  }

  _Wa get _wa {
    final p = _prefs!;
    if (p.whatsappEnabled) return _Wa.active;
    final ready = p.hasWhatsappConsent ? _Wa.off : _Wa.fresh;
    if (_rep) return _waRejected ? _Wa.noNumber : ready;
    final contact = _contact;
    if (contact == null) {
      if (_who != NotificationAudience.patient) return _Wa.unavailable;
      return _waRejected ? _Wa.unverified : ready;
    }
    if (!contact.hasRecord) return _Wa.unavailable;
    if ((contact.phone ?? '').isEmpty) return _Wa.noNumber;
    if (!contact.phoneVerified || _waRejected) return _Wa.unverified;
    return ready;
  }

  Future<void> _save({bool? email, bool? whatsapp, int? lead, bool? consent, String? done}) async {
    final before = _prefs;
    if (before == null || _saving) return;
    setState(() {
      _saving = true;
      _prefs = NotificationPreferences(
        emailEnabled: email ?? before.emailEnabled,
        whatsappEnabled: whatsapp ?? before.whatsappEnabled,
        reminderLeadHours: lead ?? before.reminderLeadHours,
        // Al aceptar, la fila ya se ve activa mientras se guarda.
        whatsappConsentAt: switch (consent) {
          true => DateTime.now(),
          false => null,
          null => before.whatsappConsentAt,
        },
        whatsappConsentVersion: before.whatsappConsentVersion,
        updatedAt: before.updatedAt,
      );
    });
    final result = await _repo.updatePreferences(
      widget.target,
      emailEnabled: email ?? before.emailEnabled,
      whatsappEnabled: whatsapp ?? before.whatsappEnabled,
      whatsappConsentAccepted: consent,
      reminderLeadHours: lead ?? before.reminderLeadHours,
    );
    if (!mounted) return;
    switch (result) {
      case Success(value: final env):
        setState(() {
          _saving = false;
          _prefs = env.preferences;
        });
        if (done != null) toast(context, done);
      case FailureResult(failure: final f):
        final notVerified = f is NotificationsFailure && f.isWhatsappNotVerified;
        setState(() {
          _saving = false;
          _prefs = before;
          if (notVerified) _waRejected = true;
        });
        toast(
          context,
          notVerified
              ? (_rep
                    ? 'Su número de WhatsApp aún no está verificado.'
                    : 'Tu número de WhatsApp aún no está verificado.')
              : 'No se guardó el cambio. ${f.message}',
          error: true,
        );
    }
  }

  String get _activated => _rep
      ? 'Listo, le avisaremos también por WhatsApp.'
      : 'Listo, te avisaremos también por WhatsApp.';

  Future<void> _toggleWhatsapp(bool on) async {
    final p = _prefs;
    if (p == null) return;
    if (!on) {
      await _save(whatsapp: false);
      return;
    }
    if (p.hasWhatsappConsent) {
      await _save(whatsapp: true, done: _activated);
      return;
    }
    final accepted = await showUiSheet<bool>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      builder: (_) => _ConsentSheet(audience: _who, number: _contact?.phone),
    );
    if (accepted == true && mounted) await _save(whatsapp: true, consent: true, done: _activated);
  }

  Future<void> _pickLead() async {
    final p = _prefs;
    if (p == null) return;
    final picked = await showUiSheet<int>(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      desktopPlacement: UiSheetPlacement.side,
      builder: (_) => _LeadSheet(current: p.reminderLeadHours, represented: _rep),
    );
    if (picked != null && picked != p.reminderLeadHours && mounted) await _save(lead: picked);
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    final error = _loadError;
    if (error != null || _prefs == null) {
      final denied = error?.isCapabilityDenied ?? false;
      return UiNotice(
        tone: denied ? UiTone.warning : UiTone.error,
        icon: denied ? Icons.lock_outline_rounded : Icons.wifi_off_rounded,
        title: denied
            ? 'No puedes cambiar los avisos de $_first'
            : (_rep ? 'No pudimos cargar sus avisos' : 'No pudimos cargar tus avisos'),
        body: denied
            ? 'Pídele a su clínica el permiso para recibir sus avisos.'
            : 'Revisa tu conexión. Si sigue pasando, inténtalo en unos minutos.',
        action: denied
            ? null
            : UiButton(
                label: 'Volver a intentar',
                icon: Icons.refresh_rounded,
                variant: UiButtonVariant.secondary,
                size: UiButtonSize.sm,
                onPressed: _load,
              ),
      );
    }
    final ui = context.ui;
    final p = _prefs!;
    final wa = _wa;
    final none = !p.emailEnabled && wa != _Wa.active;
    final sections = <Widget>[
      if (none && !_rep)
        UiNotice(
          tone: UiTone.warning,
          icon: Icons.notifications_off_outlined,
          title: 'No te llegará ningún aviso',
          body: switch (_who) {
            NotificationAudience.staff =>
              'Con el correo y WhatsApp apagados no sabrás cuándo te piden o te responden una '
                  'interconsulta.',
            NotificationAudience.account =>
              'Con el correo y WhatsApp apagados no sabrás si la clínica confirma, cambia o '
                  'cancela las citas de quienes representas.',
            _ =>
              'Con el correo y WhatsApp apagados no sabrás si la clínica confirma, cambia o '
                  'cancela tus citas, ni te las recordaremos.',
          },
        ),
      UiSection(
        title: _rep ? 'Por dónde le avisamos' : 'Por dónde te avisamos',
        bare: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            UiItemList(children: [_emailRow(context, p), _whatsappRow(context, p, wa)]),
            const SizedBox(height: 8),
            Text('Los cambios se guardan solos.', style: ui.text.meta),
          ],
        ),
      ),
      if (_hasReminder)
        UiSection(
          title: _rep ? 'Recordatorio de sus citas' : 'Recordatorio de tus citas',
          bare: true,
          child: UiItemList(
            children: [
              UiListItem(
                leading: UiIconBox(
                  icon: Icons.notifications_active_outlined,
                  tone: none ? UiTone.neutral : UiTone.brand,
                ),
                title: none ? 'Apagado' : leadLabel(p.reminderLeadHours),
                detail: none
                    ? 'Activa el correo o WhatsApp para recibirlo.'
                    : _rep
                    ? 'Uno por cita. A ti te llega a la misma hora.'
                    : 'Uno por cita, por cada medio que tengas activo.',
                chevron: !none,
                onTap: none || _saving ? null : _pickLead,
              ),
            ],
          ),
        ),
      UiSection(
        title: _rep ? 'Qué le avisamos' : 'Qué te avisamos',
        bare: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            UiCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [for (final (icon, text) in _what) _What(icon: icon, text: text)],
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Por WhatsApp nunca enviamos notas, diagnósticos ni recetas: sólo el aviso para '
              'que entres a MediOps.',
              style: ui.text.meta,
            ),
          ],
        ),
      ),
      if (_rep)
        UiItemList(
          children: [
            UiListItem(
              leading: const UiIconBox(icon: Icons.forward_rounded, tone: UiTone.neutral),
              title: _forwardTitle,
              detail: 'Cámbialo en tus avisos',
              chevron: true,
              onTap: () => context.push('/notificaciones/preferencias?cuenta=1'),
            ),
          ],
        )
      else if (_who == NotificationAudience.patient)
        Text(
          'Quienes te representan reciben tus avisos según sus propias preferencias.',
          style: ui.text.meta,
        ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, s) in sections.indexed) ...[if (i > 0) const SizedBox(height: 28), s],
      ],
    );
  }

  String get _forwardTitle {
    final m = _mine;
    if (m == null) return 'A ti te llegan sus avisos según tus preferencias';
    final wa = m.whatsappEnabled && m.hasWhatsappConsent;
    return switch ((m.emailEnabled, wa)) {
      (true, true) => 'A ti te llegan sus avisos por correo y WhatsApp',
      (true, false) => 'A ti te llegan sus avisos por correo',
      (false, true) => 'A ti te llegan sus avisos por WhatsApp',
      (false, false) => 'A ti no te llegan sus avisos',
    };
  }

  List<(IconData, String)> get _what => switch (_who) {
    NotificationAudience.staff => const [
      (Icons.forum_outlined, 'Cuando te piden una interconsulta o te responden una que pediste.'),
      (
        Icons.notification_important_outlined,
        'Las alertas de pánico, si la clínica te eligió para recibirlas. Éstas te llegan por '
            'correo aunque lo apagues.',
      ),
    ],
    NotificationAudience.account => const [
      (
        Icons.edit_calendar_outlined,
        'Los avisos y el recordatorio de las citas de quienes representas, si te dieron ese '
            'permiso.',
      ),
      (Icons.medication_outlined, 'Cuando el médico les emite una receta.'),
    ],
    _ => const [
      (Icons.edit_calendar_outlined, 'Cuando se agenda, se confirma, cambia o cancela una cita.'),
      (Icons.notifications_active_outlined, 'El recordatorio antes de cada cita.'),
      (Icons.medication_outlined, 'Cuando el médico emite una receta.'),
    ],
  };

  Widget _emailRow(BuildContext context, NotificationPreferences p) {
    final email = _rep ? null : _contact?.email;
    return UiListItem(
      leading: UiIconBox(
        icon: Icons.mail_outline_rounded,
        tone: p.emailEnabled ? UiTone.brand : UiTone.neutral,
      ),
      title: 'Correo',
      trailing: UiSwitch(
        value: p.emailEnabled,
        semanticLabel: 'Avisos por correo',
        onChanged: _saving ? null : (v) => _save(email: v),
      ),
      detail: _rep ? 'Al correo de su ficha' : (email == null || email.isEmpty ? null : email),
    );
  }

  Widget _whatsappRow(BuildContext context, NotificationPreferences p, _Wa wa) {
    final ui = context.ui;
    final c = ui.colors;
    final number = _rep ? null : _contact?.phone;
    final hasNumber = number != null && number.isNotEmpty;
    final can = const {_Wa.active, _Wa.fresh, _Wa.off}.contains(wa);
    final consentAt = p.whatsappConsentAt;
    final given = consentAt == null
        ? null
        : '${_rep ? 'Diste el permiso' : 'Diste tu permiso'} el ${fullShortDay(consentAt)}';
    final Widget? detail = switch (wa) {
      _Wa.active || _Wa.fresh || _Wa.off =>
        hasNumber
            ? Text(number, style: ui.text.support)
            : (_rep ? Text('Al número de su ficha', style: ui.text.support) : null),
      _Wa.unverified => Text.rich(
        TextSpan(
          children: [
            TextSpan(text: hasNumber ? '$number · ' : 'Tu número · '),
            TextSpan(
              text: 'sin verificar',
              style: TextStyle(color: c.warning, fontWeight: FontWeight.w800),
            ),
          ],
        ),
        style: ui.text.support,
      ),
      _Wa.noNumber => Text(
        _rep
            ? 'Su ficha no tiene un número de WhatsApp verificado'
            : 'No tienes un número en tus datos',
        style: ui.text.support,
      ),
      _Wa.unavailable => Text(
        _staff
            ? 'Aún no se puede verificar un número desde una cuenta del equipo'
            : 'Aún no se puede verificar un número desde tu cuenta',
        style: ui.text.support,
      ),
    };
    final Widget? meta = switch (wa) {
      _Wa.active when given != null => Text(given, style: ui.text.meta),
      _Wa.off when given != null => Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text('$given · ', style: ui.text.meta),
          UiPressable(
            onTap: _saving
                ? null
                : () => _save(
                    whatsapp: false,
                    consent: false,
                    done: _rep
                        ? 'Retiraste el permiso de WhatsApp.'
                        : 'Retiraste tu permiso de WhatsApp.',
                  ),
            focusRadius: BorderRadius.circular(6),
            child: Text(
              'Retirar permiso',
              style: ui.text.meta.copyWith(color: c.primary, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
      _ => null,
    };
    final own = !_rep && (_contact?.hasRecord ?? _who == NotificationAudience.patient);
    final footer = <Widget>[
      if (wa == _Wa.unverified && own) ...[
        Text(
          'Antes de activarlo, confirma tu número con el código que te enviamos por WhatsApp.',
          style: ui.text.support,
        ),
        UiButton(
          label: 'Verificar mi número',
          icon: Icons.verified_user_outlined,
          variant: UiButtonVariant.soft,
          size: UiButtonSize.sm,
          onPressed: () => context.push('/profile/patient/datos'),
        ),
      ],
      if (wa == _Wa.noNumber && own)
        UiButton(
          label: 'Agregar mi número',
          icon: channelIcon('WHATSAPP'),
          variant: UiButtonVariant.soft,
          size: UiButtonSize.sm,
          onPressed: () => context.push('/profile/patient/datos'),
        ),
    ];
    return UiListItem(
      leading: UiIconBox(
        icon: channelIcon('WHATSAPP'),
        tone: wa == _Wa.active ? UiTone.brand : UiTone.neutral,
      ),
      title: 'WhatsApp',
      trailing: Opacity(
        opacity: can ? 1 : 0.45,
        child: UiSwitch(
          value: wa == _Wa.active,
          semanticLabel: 'Avisos por WhatsApp',
          onChanged: !can || _saving ? null : _toggleWhatsapp,
        ),
      ),
      body: detail == null && meta == null
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ?detail,
                if (meta != null) ...[const SizedBox(height: 4), meta],
              ],
            ),
      footer: footer,
    );
  }
}

/// Una línea de «Qué te avisamos»: icono y frase.
class _What extends StatelessWidget {
  const _What({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 18, color: ui.colors.textSecondary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(text, style: ui.text.body.copyWith(color: ui.colors.text)),
          ),
        ],
      ),
    );
  }
}

/// «¿Te avisamos también por WhatsApp?»: el permiso, en una hoja, antes de activarlo.
class _ConsentSheet extends StatelessWidget {
  const _ConsentSheet({required this.audience, this.number});

  final NotificationAudience audience;
  final String? number;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final rep = audience == NotificationAudience.represented;
    final known = number != null && number!.isNotEmpty;
    final what = switch (audience) {
      NotificationAudience.staff =>
        'Te llegarán los avisos de interconsultas y, si la clínica te eligió, las alertas de '
            'pánico.',
      NotificationAudience.account => 'Te llegarán los avisos de las citas de quienes representas.',
      NotificationAudience.represented => 'Le llegarán los avisos de sus citas y el recordatorio.',
      NotificationAudience.patient => 'Te llegarán los avisos de tus citas y el recordatorio.',
    };
    return UiSheet(
      title: rep ? '¿Le avisamos también por WhatsApp?' : '¿Te avisamos también por WhatsApp?',
      subtitle: known
          ? 'Al $number, el número que verificaste.'
          : (rep ? 'Al número verificado de su ficha.' : null),
      actions: [
        UiButton(
          label: 'Ahora no',
          variant: UiButtonVariant.secondary,
          onPressed: () => Navigator.of(context).pop(false),
        ),
        UiButton(
          label: 'Acepto',
          icon: channelIcon('WHATSAPP'),
          onPressed: () => Navigator.of(context).pop(true),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _What(icon: Icons.event_available_outlined, text: what),
          const _What(
            icon: Icons.verified_user_outlined,
            text: 'Nunca enviamos notas, diagnósticos ni recetas por WhatsApp.',
          ),
          const _What(
            icon: Icons.notifications_off_outlined,
            text: 'Puedes apagarlo cuando quieras, desde aquí.',
          ),
          const SizedBox(height: 8),
          Text(
            rep
                ? 'Al aceptar, guardamos la fecha en que diste el permiso.'
                : 'Al aceptar, guardamos la fecha en que diste tu permiso.',
            style: ui.text.meta,
          ),
        ],
      ),
    );
  }
}

/// «¿Cuándo te recordamos tus citas?»: una de 6 anticipaciones.
class _LeadSheet extends StatefulWidget {
  const _LeadSheet({required this.current, required this.represented});

  final int current;
  final bool represented;

  @override
  State<_LeadSheet> createState() => _LeadSheetState();
}

class _LeadSheetState extends State<_LeadSheet> {
  late int _value = widget.current;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final rep = widget.represented;
    return UiSheet(
      title: rep ? '¿Cuándo le recordamos sus citas?' : '¿Cuándo te recordamos tus citas?',
      subtitle: rep ? 'Le llega un recordatorio por cita.' : 'Te llega un recordatorio por cita.',
      actions: [
        UiButton(
          label: 'Cancelar',
          variant: UiButtonVariant.secondary,
          onPressed: () => Navigator.of(context).pop(),
        ),
        UiButton(label: 'Guardar', onPressed: () => Navigator.of(context).pop(_value)),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, hours) in reminderLeadPresets.indexed) ...[
            if (i > 0) const SizedBox(height: 8),
            UiChoiceCard(
              title: leadLabel(hours),
              selected: _value == hours,
              onTap: () => setState(() => _value = hours),
            ),
          ],
          const SizedBox(height: 16),
          Text(
            rep
                ? 'Aplica a las citas que se agenden desde ahora. Si se agenda con menos tiempo, '
                      'se lo enviamos enseguida; si falta menos de una hora, no hay recordatorio.'
                : 'Aplica a las citas que agendes desde ahora. Si agendas con menos tiempo, te '
                      'lo enviamos enseguida; si falta menos de una hora, no hay recordatorio.',
            style: ui.text.meta,
          ),
        ],
      ),
    );
  }
}
