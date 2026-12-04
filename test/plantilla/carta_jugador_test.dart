import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/plantilla/carta_jugador.dart';
import 'package:squadra/tema/tema_squadra.dart';

DatosCarta _datos(String nombre, {int? dorsal}) =>
    DatosCarta(nombre: nombre, posicion: 'PIV', dorsal: dorsal);

void main() {
  test('la plantilla transmite el propietario y la revisión de la foto', () {
    final carta = cartasDelEquipo([
      (
        usuarioId: 'ana',
        nombre: 'Ana',
        posicion: 'pivot',
        dorsal: 10,
        puesto: null,
        eliminado: false,
        cargo: 'capitan',
        fotoRevision: 'retrato-2',
      ),
    ]).single.$2;
    expect((carta.usuarioId, carta.fotoRevision), ('ana', 'retrato-2'));
  });

  testWidgets('el retrato cuadrado deja sitio al dorsal y al nombre', (
    tester,
  ) async {
    const foto = AssetImage('recursos/imagenes/pabellon.jpg');
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: CartaJugador(_datos('Ana', dorsal: 10), foto: foto),
        ),
      ),
    );
    final retrato = find.byType(Image);
    expect(tester.widget<Image>(retrato).fit, BoxFit.cover);
    final limites = tester.getRect(retrato);
    expect(limites.width, limites.height);
    expect(limites.overlaps(tester.getRect(find.text('10'))), isFalse);
    expect(limites.bottom, lessThan(tester.getRect(find.text('ANA')).top));
    expect(tester.takeException(), isNull);
  });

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

  testWidgets(
    'la carta evoluciona: cifras de temporada, oro y distintivo MVP',
    (tester) async {
      tester.view.physicalSize = const Size(900, 600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      const plata = DatosCarta(
        nombre: 'Lucía',
        posicion: 'ALA',
        estadisticas: (
          partidos: 3,
          goles: 2,
          asistencias: 4,
          mvps: 0,
          mvpUltimo: false,
        ),
      );
      const oro = DatosCarta(
        nombre: 'Maximiliano Fernández',
        posicion: 'PIV',
        dorsal: 9,
        estadisticas: (
          partidos: 12,
          goles: 15,
          asistencias: 3,
          mvps: 2,
          mvpUltimo: true,
        ),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: TemaSquadra.tema,
          home: MediaQuery(
            // Texto al 200 %: la carta escala entera y no debe desbordar.
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Scaffold(
              body: Wrap(
                children: [
                  CartaJugador(_datos('Ana', dorsal: 10)),
                  const CartaJugador(plata),
                  const CartaJugador(oro),
                  const CartaJugador(oro, ancho: 90),
                ],
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      expect(find.text('PJ'), findsNWidgets(3));
      expect(find.text('15'), findsNWidgets(2));
      expect(find.text('MVP'), findsNWidgets(2));
      expect(
        find.bySemanticsLabel('Lucía, Ala, 3 partidos, 2 goles, 4 asistencias'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsLabel(RegExp(r'MVP 2 veces, MVP del último partido$')),
        findsNWidgets(2),
      );
      // Sin partidos jugados la carta queda como estaba.
      expect(find.bySemanticsLabel('Ana, Pívot, dorsal 10'), findsOneWidget);
    },
  );
}
