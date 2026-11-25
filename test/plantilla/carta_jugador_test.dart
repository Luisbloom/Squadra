import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/plantilla/carta_jugador.dart';
import 'package:squadra/tema/tema_squadra.dart';

DatosCarta _datos(String nombre, {int? dorsal}) =>
    DatosCarta(nombre: nombre, posicion: 'PIV', dorsal: dorsal);

void main() {
  test('el puesto se escribe entero', () {
    expect(nombrePosicion('PIV'), 'Pívot');
    expect(nombrePosicion('RES'), 'Responsable');
    expect(nombrePosicion('JUG'), 'Jugador');
  });

  testWidgets('ninguna pieza desborda, ni con nombres largos', (tester) async {
    tester.view.physicalSize = const Size(900, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: TemaSquadra.tema,
        home: Scaffold(
          body: Wrap(
            children: [
              CartaJugador(_datos('Ana', dorsal: 10)),
              CartaJugador(_datos('Maximiliano Fernández', dorsal: 99)),
              CartaJugador(_datos('Lucía')),
              CartaJugador(_datos('Sergio', dorsal: 4), ancho: 90),
            ],
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    // La carta no enseña dinero.
    expect(find.textContaining('€'), findsNothing);
    expect(find.text('PÍVOT'), findsWidgets);
    expect(find.text('ANA'), findsOneWidget);
    expect(
      find.bySemanticsLabel(RegExp(r'^Ana, Pívot, dorsal 10$')),
      findsOneWidget,
    );
    expect(
      tester.getSize(find.byType(CartaJugador).last),
      const Size(90, 127.2),
    );
  });
}
