import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/agenda/actividad.dart';
import 'package:squadra/agenda/proximo_partido.dart';

Actividad _a(String id, DateTime fecha, String inicio, CategoriaActividad c) =>
    Actividad(
      id: id,
      autorId: 'ana',
      titulo: id,
      fecha: fecha,
      inicio: inicio,
      categoria: c,
    );

void main() {
  final ahora = DateTime(2026, 11, 24, 18);
  test('elige el próximo partido aunque antes haya entrenamientos', () {
    final lista = [
      _a('pasado', DateTime(2026, 11, 22), '11:00', CategoriaActividad.partido),
      _a(
        'entreno',
        DateTime(2026, 11, 24),
        '20:30',
        CategoriaActividad.entrenamiento,
      ),
      _a(
        'partido',
        DateTime(2026, 11, 28),
        '11:00',
        CategoriaActividad.partido,
      ),
    ];
    expect(proximaActividad(lista, ahora)?.id, 'partido');
  });

  test('sin partidos pendientes muestra la siguiente actividad o nada', () {
    final lista = [
      _a(
        'entreno',
        DateTime(2026, 11, 24),
        '20:30',
        CategoriaActividad.entrenamiento,
      ),
      _a(
        'hoy antes',
        DateTime(2026, 11, 24),
        '10:00',
        CategoriaActividad.reunion,
      ),
    ];
    expect(proximaActividad(lista, ahora)?.id, 'entreno');
    expect(proximaActividad([], ahora), isNull);
  });

  test('la cuenta atrás habla en días naturales', () {
    expect(cuentaAtras(DateTime(2026, 11, 24), ahora), 'Hoy');
    expect(cuentaAtras(DateTime(2026, 11, 25), ahora), 'Mañana');
    expect(cuentaAtras(DateTime(2026, 11, 28), ahora), 'Faltan 4 días');
  });
}
