import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../domain/entities/privacy_config.dart';
import '../cubits/privacy_config_cubit.dart';
import '../cubits/privacy_config_state.dart';

const _monthsEs = [
  'ene',
  'feb',
  'mar',
  'abr',
  'may',
  'jun',
  'jul',
  'ago',
  'sep',
  'oct',
  'nov',
  'dic',
];
const _monthsEn = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// «Versión 2026.1 · vigente desde el 1 ene 2026».
String privacyVersionLabel(BuildContext context, PrivacyConfig config) {
  final l10n = AppLocalizations.of(context)!;
  final d = config.vigenteDesde.toUtc();
  final months = l10n.localeName.startsWith('es') ? _monthsEs : _monthsEn;
  return l10n.privacyNoticeVersion(config.version, '${d.day} ${months[d.month - 1]} ${d.year}');
}

Future<void> _open(String url) async {
  final uri = Uri.tryParse(url);
  if (uri != null) await launchUrl(uri, webOnlyWindowName: '_blank');
}

/// El aviso de privacidad vigente, tal como lo publica el servidor: título, versión, el
/// texto (Markdown con la tipografía de la app) y el enlace al documento completo.
class PrivacyNoticeText extends StatelessWidget {
  const PrivacyNoticeText({super.key, required this.config, this.showTitle = true});

  final PrivacyConfig config;

  /// En la hoja el título y la versión van en su encabezado.
  final bool showTitle;

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final c = ui.colors;
    final l10n = AppLocalizations.of(context)!;
    final body = ui.text.body;
    final heading = ui.text.item.copyWith(fontSize: 15);
    final markdown = config.contenidoMarkdown?.trim();
    final url = config.urlDocumento;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showTitle) ...[
          Text(config.titulo, style: ui.text.section.copyWith(fontSize: 18)),
          const SizedBox(height: 4),
          Text(privacyVersionLabel(context, config), style: ui.text.meta),
          const SizedBox(height: 12),
        ],
        if (markdown == null || markdown.isEmpty)
          Text(l10n.privacyContentUnavailable, style: body.copyWith(color: c.textSecondary))
        else
          MarkdownBody(
            data: markdown,
            selectable: true,
            onTapLink: (_, href, _) => href == null ? null : _open(href),
            styleSheet: MarkdownStyleSheet(
              p: body,
              pPadding: const EdgeInsets.only(bottom: 4),
              h1: ui.text.section.copyWith(fontSize: 18),
              h1Padding: const EdgeInsets.only(top: 12, bottom: 2),
              h2: heading,
              h2Padding: const EdgeInsets.only(top: 14, bottom: 2),
              h3: heading,
              h3Padding: const EdgeInsets.only(top: 12),
              strong: body.copyWith(fontWeight: FontWeight.w800, color: c.text),
              em: body.copyWith(fontStyle: FontStyle.italic),
              a: body.copyWith(
                color: c.primary,
                fontWeight: FontWeight.w700,
                decoration: TextDecoration.underline,
              ),
              listBullet: body.copyWith(color: c.textTertiary),
              listIndent: 22,
              blockSpacing: 10,
            ),
          ),
        if (url != null && url.isNotEmpty) ...[
          const SizedBox(height: 16),
          UiPressable(
            onTap: () => _open(url),
            semanticLabel: '${l10n.privacyFullDocument}. ${l10n.privacyFullDocumentHint}',
            focusRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: c.border),
              ),
              child: Row(
                children: [
                  const UiIconBox(icon: Icons.description_outlined, size: 36),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.privacyFullDocument,
                          style: ui.text.item.copyWith(fontSize: 14.5),
                        ),
                        Text(l10n.privacyFullDocumentHint, style: ui.text.meta),
                      ],
                    ),
                  ),
                  Icon(Icons.open_in_new_rounded, size: 18, color: c.textTertiary),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Abre el aviso vigente en una hoja (de lado en ventana ancha). Devuelve true si se tocó
/// «Aceptar el aviso». Usa el [PrivacyConfigCubit] de quien la abre, o [cubit]. Con
/// [canAccept] en false sólo se lee (desde Privacidad, con el aviso ya aceptado).
Future<bool> showPrivacyNoticeSheet(
  BuildContext context, {
  PrivacyConfigCubit? cubit,
  bool canAccept = true,
}) async {
  final source = cubit ?? context.read<PrivacyConfigCubit>();
  final accepted = await showUiSheet<bool>(
    context: context,
    isScrollControlled: true,
    desktopPlacement: UiSheetPlacement.side,
    builder: (_) => BlocProvider.value(
      value: source,
      child: _PrivacyNoticeSheet(canAccept: canAccept),
    ),
  );
  return accepted ?? false;
}

class _PrivacyNoticeSheet extends StatelessWidget {
  const _PrivacyNoticeSheet({required this.canAccept});

  final bool canAccept;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return BlocBuilder<PrivacyConfigCubit, PrivacyConfigState>(
      builder: (context, state) {
        final config = state is PrivacyConfigLoaded ? state.config : null;
        return UiSheet(
          title: config?.titulo ?? l10n.consentTitle,
          subtitle: config == null ? null : privacyVersionLabel(context, config),
          actions: [
            UiButton(
              label: l10n.closeAction,
              variant: UiButtonVariant.secondary,
              expand: true,
              onPressed: () => Navigator.of(context).pop(false),
            ),
            if (config != null && canAccept)
              UiButton(
                label: l10n.privacyAcceptNotice,
                expand: true,
                onPressed: () => Navigator.of(context).pop(true),
              ),
          ],
          child: switch (state) {
            PrivacyConfigLoaded(:final config) => PrivacyNoticeText(
              config: config,
              showTitle: false,
            ),
            PrivacyConfigFailure(:final message) => UiNotice(
              tone: UiTone.warning,
              icon: Icons.warning_amber_rounded,
              title: l10n.privacyLoadErrorTitle,
              body: message,
              action: UiButton(
                label: l10n.retry,
                variant: UiButtonVariant.text,
                size: UiButtonSize.sm,
                onPressed: context.read<PrivacyConfigCubit>().fetchCurrentConfig,
              ),
            ),
            _ => const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator()),
            ),
          },
        );
      },
    );
  }
}
