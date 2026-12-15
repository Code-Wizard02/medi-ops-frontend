import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../../memberships/presentation/components/team_labels.dart' show teamDate;
import '../../../patients/presentation/components/patient_dialogs.dart' show toast;
import '../../../privacy/domain/entities/consent_record.dart';
import '../../../privacy/domain/entities/privacy_config.dart';
import '../../../privacy/domain/repositories/privacy_repository.dart';
import '../../../privacy/presentation/cubits/privacy_config_cubit.dart';
import '../../../privacy/presentation/widgets/privacy_notice_view.dart';

typedef _PrivacyData = ({PrivacyConfig? config, List<ConsentRecord> consents});

/// Privacidad: el aviso vigente (para leerlo de nuevo), si hay una versión nueva por
/// aceptar, y lo que has aceptado, con la fecha. Sin IP ni códigos.
class PrivacyHistoryPage extends StatefulWidget {
  const PrivacyHistoryPage({super.key, this.repository});

  /// Para pruebas; por omisión, el del localizador.
  final PrivacyRepository? repository;

  @override
  State<PrivacyHistoryPage> createState() => _PrivacyHistoryPageState();
}

class _PrivacyHistoryPageState extends State<PrivacyHistoryPage> {
  late final PrivacyRepository _repo = widget.repository ?? serviceLocator<PrivacyRepository>();
  late Future<AppResult<_PrivacyData>> _future = _load();
  bool _accepting = false;

  Future<AppResult<_PrivacyData>> _load() async {
    final (config, consents) = await (
      _repo.getCurrentPrivacyConfig(),
      _repo.getConsentHistory(),
    ).wait;
    return switch (consents) {
      FailureResult(failure: final f) => FailureResult(f),
      Success(value: final list) => Success((
        config: config is Success<PrivacyConfig> ? config.value : null,
        consents: [...list]..sort((a, b) => b.acceptedAt.compareTo(a.acceptedAt)),
      )),
    };
  }

  Future<void> _read({required bool accept, required PrivacyConfig config}) async {
    final cubit = serviceLocator<PrivacyConfigCubit>()..fetchCurrentConfig();
    final accepted = await showPrivacyNoticeSheet(context, cubit: cubit, canAccept: accept);
    await cubit.close();
    if (!accepted || !mounted) return;
    setState(() => _accepting = true);
    final result = await _repo.acceptPrivacyConsent(
      version: config.version,
      mecanismo: 'APP_SCROLL_BUTTON',
    );
    if (!mounted) return;
    setState(() => _accepting = false);
    switch (result) {
      case Success():
        toast(context, 'Listo, aceptaste la versión ${config.version}.');
        setState(() => _future = _load());
      case FailureResult(failure: final f):
        toast(context, f.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pad = context.uiPagePad;
    return FutureBuilder<AppResult<_PrivacyData>>(
      future: _future,
      builder: (context, snapshot) {
        final result = snapshot.data;
        final Widget body = switch (result) {
          null => const Padding(
            padding: EdgeInsets.all(40),
            child: Center(child: CircularProgressIndicator()),
          ),
          FailureResult(failure: final f) => UiNotice(
            tone: UiTone.error,
            icon: Icons.error_outline_rounded,
            title: 'No pudimos cargar lo que has aceptado',
            body: f.message,
            action: UiButton(
              label: 'Reintentar',
              variant: UiButtonVariant.secondary,
              size: UiButtonSize.sm,
              onPressed: () => setState(() => _future = _load()),
            ),
          ),
          Success(value: final data) => _content(data),
        };
        return ListView(
          padding: const EdgeInsets.only(bottom: 40),
          children: [
            UiSubpageHeader(
              title: 'Privacidad',
              backLabel: 'Perfil',
              onBack: () => context.canPop() ? context.pop() : context.go('/profile'),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: pad),
              child: Align(
                alignment: Alignment.topLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: body,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _content(_PrivacyData data) {
    final ui = context.ui;
    final config = data.config;
    final notices = data.consents.where((c) => _isNotice(c.consentType)).toList();
    // `exigeRenovacion` dice que cada versión nueva se vuelve a aceptar, no que falte hacerlo:
    // lo que falta se sabe comparando con la versión aceptada.
    final acceptedCurrent = config != null && notices.any((c) => c.version == config.version);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 24,
      children: [
        if (config != null && !acceptedCurrent)
          UiNotice(
            tone: UiTone.warning,
            icon: Icons.description_outlined,
            title: 'Hay una versión nueva del aviso de privacidad',
            body: '${privacyVersionLabel(context, config)}. Léela y acéptala para seguir.',
            action: UiButton(
              label: 'Leer y aceptar',
              size: UiButtonSize.sm,
              loading: _accepting,
              onPressed: _accepting ? null : () => _read(accept: true, config: config),
            ),
          )
        else if (config != null)
          UiCard(
            padding: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const UiIconBox(icon: Icons.verified_outlined, tone: UiTone.success, size: 44),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Aceptaste el aviso vigente', style: ui.text.section),
                        const SizedBox(height: 4),
                        Text(privacyVersionLabel(context, config), style: ui.text.support),
                        const SizedBox(height: 12),
                        UiButton(
                          label: 'Leer el aviso',
                          variant: UiButtonVariant.secondary,
                          size: UiButtonSize.sm,
                          onPressed: () => _read(accept: false, config: config),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        UiSection(
          title: 'Lo que has aceptado',
          bare: data.consents.isNotEmpty,
          child: data.consents.isEmpty
              ? const UiEmptyState(
                  icon: Icons.description_outlined,
                  title: 'Aún no hay nada registrado',
                )
              : UiItemList(
                  children: [
                    for (final c in data.consents)
                      UiListItem(
                        leading: const UiIconBox(icon: Icons.description_outlined),
                        title: '${_consentName(c.consentType)} · versión ${c.version}',
                        detail: 'Lo aceptaste el ${_when(c.acceptedAt)} en la app',
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

bool _isNotice(String type) => type == 'PRIVACY' || type == 'AVISO_PRIVACIDAD';

String _consentName(String type) => switch (type) {
  'PRIVACY' || 'AVISO_PRIVACIDAD' => 'Aviso de privacidad',
  'TERMINOS' || 'TERMINOS_USO' => 'Términos de uso',
  _ => 'Consentimiento',
};

String _when(DateTime at) {
  final d = at.toLocal();
  final hh = d.hour.toString().padLeft(2, '0');
  final mm = d.minute.toString().padLeft(2, '0');
  return '${teamDate(d)}, $hh:$mm';
}
