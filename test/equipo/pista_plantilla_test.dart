import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/equipo/pista_plantilla.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/plantilla/carta_jugador.dart';

void main() {
  test('un miembro por hueco; sin posición o sin hueco, al banquillo', () {
    MiembroEquipo m(String id, String? posicion) => (
      usuarioId: id,
      nombre: id,
      cargo: 'jugador',
      posicion: posicion,
      dorsal: null,
      puesto: posicion,
    );
    const carta = DatosCarta(
      nombre: 'x',
      posicion: 'JUG',
      saldo: 0,
      pagado: 0,
      asignado: 0,
      gastosPagados: 0,
      repartos: 0,
    );
    final plantilla = [
      m('portera', 'portero'),
      m('ala1', 'ala'),
      m('ala2', 'ala'),
      m('ala3', 'ala'),
      m('libre', null),
      m('pivot', 'pivot'),
    ];
    final (:pista, :banquillo, :libres) = alinear([
      for (final x in plantilla) (x, carta),
    ]);
    expect(
      [for (final p in pista) p.$1.usuarioId],
      ['portera', 'ala1', 'ala2', 'pivot'],
    );
    expect([for (final b in banquillo) b.$1.usuarioId], ['ala3', 'libre']);
    // El único puesto sin nadie se dibuja vacío.
    expect([for (final l in libres) l.$1], ['cierre']);
    // Las dos alas no se pisan.
    expect(pista[1].$3, isNot(pista[2].$3));
  });

  for (final ancho in [300.0, 1100.0]) {
    testWidgets(
      'a $ancho px el quinteto cabe dentro de las líneas sin pisarse',
      (tester) async {
        MiembroEquipo m(String id, String posicion) => (
          usuarioId: id,
          nombre: id,
          cargo: 'jugador',
          posicion: posicion,
          dorsal: null,
          puesto: posicion,
        );
        const carta = DatosCarta(
          nombre: 'x',
          posicion: 'JUG',
          saldo: 0,
          pagado: 0,
          asignado: 0,
          gastosPagados: 0,
          repartos: 0,
        );
        final (:pista, banquillo: _, libres: _) = alinear([
          for (final (id, posicion) in [
            ('portero', 'portero'),
            ('cierre', 'cierre'),
            ('ala1', 'ala'),
            ('ala2', 'ala'),
            ('pivot', 'pivot'),
          ])
            (m(id, posicion), carta),
        ]);
        tester.view.physicalSize = Size(ancho, 1000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: PistaPlantilla(
                  pista: pista,
                  puedeEditar: (_) => false,
                  alPulsar: (_) {},
                ),
              ),
            ),
          ),
        );
        final campo = tester
            .getRect(
              find
                  .descendant(
                    of: find.byType(PistaPlantilla),
                    matching: find.byType(ClipRRect),
                  )
                  .first,
            )
            .deflate(10);
        final cartas = [
          for (final e in find.byType(CartaJugador).evaluate())
            tester.getRect(find.byWidget(e.widget)),
        ];
        expect(cartas, hasLength(5));
        for (final (i, a) in cartas.indexed) {
          expect(campo.expandToInclude(a), campo, reason: 'carta $i fuera');
          for (final b in cartas.skip(i + 1)) {
            expect(a.overlaps(b), isFalse, reason: '$a pisa $b');
          }
        }
      },
    );
  }

  test('la titularidad va por orden de alta, no por el saldo', () {
    MiembroEquipo m(String id) => (
      usuarioId: id,
      nombre: id,
      cargo: 'jugador',
      posicion: 'portero',
      dorsal: null,
      puesto: 'portero',
    );
    DatosCarta carta(int saldo) => DatosCarta(
      nombre: 'x',
      posicion: 'POR',
      saldo: saldo,
      pagado: 0,
      asignado: 0,
      gastosPagados: 0,
      repartos: 0,
    );
    final veterana = m('veterana'), nuevo = m('nuevo');
    // El nuevo tiene mejor saldo y por eso llega primero en las cartas.
    final cartas = porOrdenDeAlta(
      [(nuevo, carta(80)), (veterana, carta(-55))],
      [veterana, nuevo],
    );
    final (:pista, :banquillo, libres: _) = alinear(cartas);
    expect(pista.single.$1.usuarioId, 'veterana');
    expect(banquillo.single.$1.usuarioId, 'nuevo');
  });
}
