import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/plantilla/carta_jugador.dart';
import 'package:squadra/tema/tema_squadra.dart';

DatosCarta _datos(String nombre, int saldo, {int? dorsal}) => DatosCarta(
  nombre: nombre,
  posicion: 'PIV',
  dorsal: dorsal,
  saldo: saldo,
  pagado: saldo > 0 ? saldo + 5600 : 0,
  asignado: saldo > 0 ? 5600 : -saldo,
  gastosPagados: 1,
  repartos: 3,
);

void main() {
  test('el nivel y la media salen del saldo', () {
    expect(nivelCarta(12400), NivelCarta.oro);
    expect(nivelCarta(0), NivelCarta.plata);
    expect(nivelCarta(-2500), NivelCarta.bronce);
    expect(mediaCarta(12400), '+124');
    expect(mediaCarta(-5934), '−59');
    expect(mediaCarta(-40), '0');
    expect(mediaCarta(0), '0');
  });

  testWidgets('ninguna pieza desborda, ni con cifras ni nombres largos', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(900, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: TemaSquadra.tema,
        home: Scaffold(
          body: Wrap(
            children: [
              CartaJugador(_datos('Ana', 12400, dorsal: 10)),
              CartaJugador(
                _datos('Maximiliano Fernández', -1234567, dorsal: 99),
              ),
              CartaJugador(_datos('Lucía', 0)),
              CartaJugador(_datos('Sergio', -5933, dorsal: 4), ancho: 90),
            ],
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.text('+124'), findsWidgets);
    expect(find.text('ANA'), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        RegExp('Ana, PIV, dorsal 10: debe recibir 124,00 €'),
      ),
      findsOneWidget,
    );
    expect(
      tester.getSize(find.byType(CartaJugador).last),
      const Size(90, 127.2),
    );
  });
}
