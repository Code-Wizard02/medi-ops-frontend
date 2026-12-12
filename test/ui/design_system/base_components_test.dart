import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medi_ops_frontend/ui/design_system/design_system.dart';

import 'helpers.dart';

const _phone = Size(412, 915);
const _wide = Size(1440, 900);

Widget _page() {
  var tab = 'a';
  var scope = 'mine';
  return StatefulBuilder(
    builder: (context, setState) => SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          UiScreenHeader(
            title: 'Pacientes de la clínica con un nombre bastante largo',
            subtitle: 'Hoy',
            onBack: () {},
            actions: [UiRoundButton(icon: Icons.notifications_none, badge: 120, onPressed: () {})],
          ),
          UiTabs<String>(
            tabs: const [
              UiTabItem(id: 'a', label: 'Resumen'),
              UiTabItem(id: 'b', label: 'Citas', count: 4),
              UiTabItem(id: 'c', label: 'Notas clínicas'),
              UiTabItem(id: 'd', label: 'Documentos'),
            ],
            active: tab,
            onChanged: (v) => setState(() => tab = v),
          ),
          const SizedBox(height: 12),
          UiFilterBar<String>(
            scope: const [
              UiSegment(value: 'mine', label: 'Mis citas'),
              UiSegment(value: 'all', label: 'Todas'),
            ],
            scopeValue: scope,
            onScopeChanged: (v) => setState(() => scope = v),
            onOpenFilters: () {},
            activeFilters: const ['Hoy', 'Confirmada'],
            onRemoveFilter: (_) {},
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Wrap(
                  spacing: 8,
                  children: [
                    UiStatusChip('Activa', tone: UiTone.success, dot: true),
                    UiStatusChip('Pendiente', tone: UiTone.warning),
                    UiAvatar(name: 'Ana Expediente QA-MANUAL'),
                    UiIconBox(icon: Icons.event),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    UiButton(label: 'Guardar', onPressed: () {}, icon: Icons.check),
                    UiButton(
                      label: 'Cancelar',
                      onPressed: () {},
                      variant: UiButtonVariant.secondary,
                    ),
                    UiButton(
                      label: 'Suave',
                      onPressed: () {},
                      variant: UiButtonVariant.soft,
                      size: UiButtonSize.sm,
                    ),
                    UiButton(label: 'Eliminar', onPressed: () {}, variant: UiButtonVariant.danger),
                    UiButton(label: 'Ver más', onPressed: () {}, variant: UiButtonVariant.text),
                  ],
                ),
                const SizedBox(height: 12),
                const UiButton(
                  label: 'Confirmar cita',
                  onPressed: null,
                  expand: true,
                  reason: 'Elige un horario para continuar',
                ),
                const SizedBox(height: 16),
                const UiNotice(
                  tone: UiTone.warning,
                  icon: Icons.warning_amber_rounded,
                  title: 'Pago pendiente',
                  body: 'La cita se confirma cuando se registre el pago del paciente.',
                  action: UiButton(label: 'Cobrar', onPressed: null, size: UiButtonSize.sm),
                ),
                const SizedBox(height: 16),
                UiSection(
                  title: 'Datos',
                  action: UiButton(
                    label: 'Editar',
                    onPressed: () {},
                    variant: UiButtonVariant.text,
                    size: UiButtonSize.sm,
                  ),
                  child: const Padding(
                    padding: EdgeInsets.all(16),
                    child: UiDataGrid(
                      children: [
                        UiDatum(label: 'Teléfono', value: '555 123 4567'),
                        UiDatum(label: 'Correo', value: null),
                        UiDatum(
                          label: 'Dirección',
                          value:
                              'Calle muy larga sin espacios intermedios 1234567890 Colonia Centro',
                          wide: true,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                UiItemList(
                  children: [
                    UiListItem(
                      leading: const UiAvatar(name: 'Ana Pérez'),
                      title: 'Ana Pérez con un nombre extremadamente largo para probar el recorte',
                      detail: 'Consulta general · 10:30',
                      meta: 'Registrada por Recepción',
                      trailing: UiStatusChip.fromLabel(appointmentStatusInfo['CONFIRMED']!),
                      footer: [
                        UiButton(label: 'Iniciar', onPressed: () {}, size: UiButtonSize.sm),
                        UiButton(
                          label: 'Reprogramar',
                          onPressed: () {},
                          size: UiButtonSize.sm,
                          variant: UiButtonVariant.secondary,
                        ),
                      ],
                      onTap: () {},
                      chevron: true,
                    ),
                    const UiListItem(title: 'Sin extras'),
                  ],
                ),
                const SizedBox(height: 16),
                UiSegmentedToggle<String>.raised(
                  segments: const [
                    UiSegment(value: 'a', label: 'Uno'),
                    UiSegment(value: 'b', label: 'Dos'),
                  ],
                  value: 'a',
                  onChanged: (_) {},
                ),
                const SizedBox(height: 16),
                const UiField(
                  label: 'Nombre',
                  required: true,
                  hint: 'Nombre completo',
                  prefixIcon: Icons.person_outline,
                ),
                const SizedBox(height: 12),
                const UiField(label: 'Peso', unit: 'kg', help: 'Con un decimal'),
                const SizedBox(height: 12),
                const UiField(label: 'Notas', lines: 4, error: 'Campo obligatorio'),
                const UiEmptyState(
                  icon: Icons.inbox_outlined,
                  title: 'Sin citas',
                  body: 'Cuando agendes una aparecerá aquí.',
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

Widget _opener(void Function(BuildContext) open) => Builder(
  builder: (context) => TextButton(onPressed: () => open(context), child: const Text('open')),
);

void main() {
  group('base components', () {
    for (final (name, size) in [('phone', _phone), ('wide', _wide)]) {
      testWidgets('render without overflow on $name', (tester) async {
        await pumpUi(tester, _page(), size: size, center: false);
        expect(tester.takeException(), isNull);
        expect(find.text('Guardar'), findsOneWidget);
        expect(find.text('99+'), findsOneWidget);
        expect(find.text('Elige un horario para continuar'), findsOneWidget);
        expect(find.text('Sin registrar'), findsOneWidget);
        expect(find.text('AE'), findsOneWidget);
        await tester.tap(find.text('Citas'));
        await tester.pump();
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('render in dark theme', (tester) async {
      await pumpUi(tester, _page(), size: _phone, center: false, ui: UiTheme.dark);
      expect(tester.takeException(), isNull);
    });

    testWidgets('UiButton sizes and disabled state', (tester) async {
      await pumpUi(
        tester,
        Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            UiButton(label: 'md', onPressed: () {}),
            UiButton(label: 'sm', onPressed: () {}, size: UiButtonSize.sm),
            const UiButton(label: 'off', onPressed: null),
          ],
        ),
      );
      expect(tester.getSize(find.widgetWithText(Container, 'md').first).height, 48);
      expect(tester.getSize(find.widgetWithText(Container, 'sm').first).height, 36);
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: buildUiTheme(UiTheme.light),
          home: Scaffold(
            body: UiButton(label: 'x', onPressed: () => tapped = true, loading: true),
          ),
        ),
      );
      await tester.tap(find.byType(UiButton));
      expect(tapped, isFalse);
    });

    testWidgets('page padding is 20 on phones and 32 on wide windows', (tester) async {
      late BuildContext ctx;
      Widget probe() => Builder(
        builder: (c) {
          ctx = c;
          return const SizedBox();
        },
      );
      await pumpUi(tester, probe(), size: _phone);
      expect(ctx.uiPagePad, 20);
      await pumpUi(tester, probe(), size: _wide);
      expect(ctx.uiPagePad, 32);
    });
  });

  group('overlays', () {
    testWidgets('UiSheet phone: bottom sheet with actions sharing the width', (tester) async {
      await pumpUi(
        tester,
        _opener(
          (c) => showUiSheet<void>(
            context: c,
            isScrollControlled: true,
            desktopPlacement: UiSheetPlacement.side,
            builder: (_) => UiSheet(
              title: 'Nueva nota',
              subtitle: 'Se guarda en el expediente',
              actions: [
                UiButton(
                  label: 'Cancelar',
                  onPressed: () {},
                  variant: UiButtonVariant.secondary,
                  expand: true,
                ),
                UiButton(label: 'Guardar', onPressed: () {}, expand: true),
              ],
              child: const UiField(label: 'Nota', lines: 3),
            ),
          ),
        ),
        size: _phone,
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(BottomSheet), findsOneWidget);
      expect(find.text('Nueva nota'), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Nueva nota'), findsNothing);
    });

    testWidgets('UiSheet wide: 480 side panel with right-aligned actions', (tester) async {
      await pumpUi(
        tester,
        _opener(
          (c) => showUiSheet<void>(
            context: c,
            isScrollControlled: true,
            desktopPlacement: UiSheetPlacement.side,
            builder: (_) => UiSheet(
              title: 'Nueva nota',
              actions: [
                UiButton(label: 'Cancelar', onPressed: () {}, variant: UiButtonVariant.secondary),
                UiButton(label: 'Guardar', onPressed: () {}),
              ],
              child: const UiField(label: 'Nota', lines: 3),
            ),
          ),
        ),
        size: _wide,
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(BottomSheet), findsNothing);
      final panel = tester.getRect(
        find.ancestor(of: find.text('Nueva nota'), matching: find.byType(Material)).first,
      );
      expect(panel.width, 480);
      expect(panel.right, closeTo(1440 - 12, 1));
      expect(panel.height, closeTo(900 - 24, 1));
      final save = tester.getRect(find.text('Guardar'));
      expect(save.right, lessThan(panel.right));
      expect(save.right, greaterThan(panel.right - 60));
    });

    testWidgets('showUiSheet keeps the centered panel by default on wide windows', (tester) async {
      await pumpUi(
        tester,
        _opener(
          (c) => showUiSheet<void>(
            context: c,
            builder: (_) => const SizedBox(height: 100, child: Text('x')),
          ),
        ),
        size: _wide,
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      final panel = tester.getRect(
        find.ancestor(of: find.text('x'), matching: find.byType(Material)).first,
      );
      expect(panel.center.dx, closeTo(720, 1));
    });

    testWidgets('showUiConfirm: dialog max 440 wide, confirm first', (tester) async {
      bool? result;
      await pumpUi(
        tester,
        _opener((c) async {
          result = await showUiConfirm(
            c,
            title: 'Cancelar receta',
            body: 'La receta dejará de ser válida.',
            confirmLabel: 'Cancelar receta',
            cancelLabel: 'Mantener receta',
            danger: true,
            icon: Icons.warning_amber_rounded,
          );
        }),
        size: _wide,
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final dialog = tester.getRect(
        find
            .ancestor(
              of: find.text('La receta dejará de ser válida.'),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(dialog.width, 440);
      final confirm = tester.getRect(find.text('Cancelar receta').last);
      final keep = tester.getRect(find.text('Mantener receta'));
      expect(confirm.top, lessThan(keep.top));
      await tester.tap(find.text('Mantener receta'));
      await tester.pumpAndSettle();
      expect(result, isFalse);
    });

    testWidgets('showUiToast: full width on phones, top right 400 wide on wide windows', (
      tester,
    ) async {
      await pumpUi(
        tester,
        _opener((c) => showUiToast(c, 'Guardado', tone: UiTone.success)),
        size: _phone,
      );
      await tester.tap(find.text('open'));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      final phone = tester.getRect(
        find.ancestor(of: find.text('Guardado'), matching: find.byType(DecoratedBox)).first,
      );
      expect(phone.width, closeTo(412 - 32, 1));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      await pumpUi(tester, _opener((c) => showUiToast(c, 'Guardado')), size: _wide);
      await tester.tap(find.text('open'));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump(const Duration(milliseconds: 600));
      final wide = tester.getRect(
        find.ancestor(of: find.text('Guardado'), matching: find.byType(DecoratedBox)).first,
      );
      expect(wide.width, closeTo(400, 1));
      expect(wide.right, closeTo(1440 - 24, 1));
      expect(wide.top, closeTo(20, 1));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });
  });

  group('labels', () {
    test('rolLegible', () {
      expect(rolLegible('ADMIN', 'DOCTOR'), 'Administración · Medicina');
      expect(rolLegible('MEMBER', 'NURSE'), 'Enfermería');
      expect(rolLegible('MEMBER', null), 'Integrante');
      expect(rolLegible(null, null), 'Integrante');
      expect(rolLegible('OWNER', null), 'Titular');
      expect(rolLegible('XYZ', 'ABC'), 'Integrante');
    });

    test('iniciales', () {
      expect(iniciales('Ana Expediente QA-MANUAL'), 'AE');
      expect(iniciales('  ñandú  perez '), 'ÑP');
      expect(iniciales('123 Carlos'), 'C');
      expect(iniciales(''), '');
    });

    test('status labels carry tones', () {
      expect(appointmentStatusInfo['NO_SHOW'], ('No asistió', UiTone.error));
      expect(paymentStatusInfo['SUCCEEDED']!.$1, 'Pagado');
    });
  });
}
