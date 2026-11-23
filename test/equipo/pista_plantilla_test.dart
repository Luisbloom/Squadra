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
    final (:pista, :banquillo) = alinear([
      for (final x in plantilla) (x, carta),
    ]);
    expect([for (final p in pista) p.$1.usuarioId], [
      'portera',
      'ala1',
      'ala2',
      'pivot',
    ]);
    expect([for (final b in banquillo) b.$1.usuarioId], ['ala3', 'libre']);
    // Las dos alas no se pisan.
    expect(pista[1].$3, isNot(pista[2].$3));
  });
}
