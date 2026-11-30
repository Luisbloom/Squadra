import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/cuenta/que_es_squadra.dart';

Widget _app(Widget hijo) => MaterialApp(
  home: Scaffold(body: SingleChildScrollView(child: hijo)),
);

void main() {
  testWidgets('en portátil explica la app y cómo unirse con un código', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const QueEsSquadra()));
    for (final seccion in [
      'Agenda y convocatorias',
      'Plantilla y alineación',
      'Tesorería clara',
      'Documentos del equipo',
    ]) {
      expect(find.text(seccion), findsOneWidget);
    }
    expect(
      find.textContaining('¿Te han invitado?', findRichText: true),
      findsOneWidget,
    );
  });

  testWidgets('en móvil empieza abierta y se pliega al pulsarla', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const QueEsSquadra(plegable: true)));
    expect(find.text('Agenda y convocatorias'), findsOneWidget);
    await tester.tap(find.text('¿Qué es Squadra?'));
    await tester.pumpAndSettle();
    expect(find.text('Agenda y convocatorias'), findsNothing);
  });
}
