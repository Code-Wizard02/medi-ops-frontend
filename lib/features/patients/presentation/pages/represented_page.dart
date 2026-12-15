import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/di/service_locator.dart';
import '../../../../core/result/app_result.dart';
import '../../../../ui/design_system/design_system.dart';
import '../../domain/patient_models.dart';
import '../../infrastructure/patients_repository.dart';
import '../components/represented_widgets.dart';

/// Quienes representas (HU-013): sólo relaciones activas y vigentes. Cada persona con su
/// relación y, en una frase, lo que puedes hacer por ella; tocarla abre su página.
class RepresentedPage extends StatefulWidget {
  const RepresentedPage({super.key});

  @override
  State<RepresentedPage> createState() => _RepresentedPageState();
}

class _RepresentedPageState extends State<RepresentedPage> {
  late Future<AppResult<List<Guardian>>> _future = _load();

  Future<AppResult<List<Guardian>>> _load() => serviceLocator<PatientsRepository>().represented();

  void _back() => context.canPop() ? context.pop() : context.go('/home');

  @override
  Widget build(BuildContext context) {
    final ui = context.ui;
    final pad = context.uiPagePad;
    return FutureBuilder<AppResult<List<Guardian>>>(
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
            title: 'No pudimos cargar a quienes representas',
            body: f.message,
            action: UiButton(
              label: 'Reintentar',
              variant: UiButtonVariant.secondary,
              size: UiButtonSize.sm,
              onPressed: () => setState(() => _future = _load()),
            ),
          ),
          Success(value: final list) when list.isEmpty => const UiCard(
            child: UiEmptyState(
              icon: Icons.people_outline_rounded,
              title: 'Aún no representas a nadie',
              body:
                  'La clínica registra que representas a alguien (por ejemplo, a tu hijo) con tu '
                  'correo y decide qué puedes hacer. Cuando lo haga, aparecerá aquí.',
            ),
          ),
          Success(value: final list) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              UiItemList(
                children: [
                  for (final g in list)
                    UiListItem(
                      leading: UiAvatar(name: representedName(g), size: 44),
                      title: representedName(g),
                      detail: guardianSentence(g),
                      meta: guardianMeta(g),
                      chevron: true,
                      onTap: () => context.push('/profile/represented/${g.patientId}', extra: g),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Si falta alguien o necesitas hacer algo más, pídeselo a su clínica: ella '
                'registra la relación con tu correo.',
                style: ui.text.meta,
              ),
            ],
          ),
        };
        final loaded = result is Success<List<Guardian>> && result.value.isNotEmpty;
        return RefreshIndicator(
          onRefresh: () async {
            final next = _load();
            setState(() => _future = next);
            await next;
          },
          child: ListView(
            padding: const EdgeInsets.only(bottom: 40),
            children: [
              UiSubpageHeader(
                title: 'Quienes representas',
                subtitle: loaded
                    ? 'Lo que puedes hacer por cada persona lo decide su clínica.'
                    : null,
                backLabel: 'Inicio',
                onBack: _back,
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
          ),
        );
      },
    );
  }
}
