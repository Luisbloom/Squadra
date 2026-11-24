import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/comun/lectura.dart';

Widget _lectura(Future<String> futuro, {Object clave = 'gastos'}) =>
    MaterialApp(
      home: Scaffold(
        body: Lectura<String>(
          clave: clave,
          futuro: futuro,
          cargando: const Text('Cargando'),
          error: (e) => Text('Error: $e'),
          datos: (d) => Text(d),
        ),
      ),
    );

void main() {
  testWidgets('al volver a leer conserva los datos con una barra fina', (
    tester,
  ) async {
    await tester.pumpWidget(_lectura(Future.value('10 €')));
    expect(find.text('Cargando'), findsOneWidget);
    await tester.pump();
    expect(find.text('10 €'), findsOneWidget);

    final siguiente = Completer<String>();
    await tester.pumpWidget(_lectura(siguiente.future));
    // Lo de antes sigue a la vista mientras llega lo nuevo.
    expect(find.text('10 €'), findsOneWidget);
    expect(find.text('Cargando'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    siguiente.complete('20 €');
    await tester.pump();
    expect(find.text('20 €'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('un panel nuevo enseña al momento lo último leído', (
    tester,
  ) async {
    await tester.pumpWidget(_lectura(Future.value('A'), clave: 'docs'));
    await tester.pump();
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      _lectura(Completer<String>().future, clave: 'docs'),
    );
    expect(find.text('A'), findsOneWidget);
    // Otra clave (otra cuenta o temporada) no ve esos datos.
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(
      _lectura(Completer<String>().future, clave: 'otra'),
    );
    expect(find.text('Cargando'), findsOneWidget);
  });

  testWidgets('un error se muestra como error', (tester) async {
    final fallo = Completer<String>();
    await tester.pumpWidget(_lectura(fallo.future, clave: 'x'));
    fallo.completeError('sin red');
    await tester.pump();
    expect(find.text('Error: sin red'), findsOneWidget);
  });
}
