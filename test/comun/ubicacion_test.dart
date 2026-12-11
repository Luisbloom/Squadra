import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/comun/ubicacion.dart';
import 'package:squadra/temporadas/servicio_secciones.dart';

void main() {
  const id = 'd0000000-0000-4000-8000-000000000001';

  test('la ruta de la URL ida y vuelta', () {
    for (final seccion in [null, ...SeccionTemporada.values]) {
      final ruta = UbicacionWeb.ruta(id, seccion);
      expect(UbicacionWeb.leer(ruta), (temporada: id, seccion: seccion));
    }
    expect(UbicacionWeb.ruta(null), '/temporadas');
  });

  test('las secciones van con su nombre visible y entienden el antiguo', () {
    expect(
      UbicacionWeb.ruta(id, SeccionTemporada.balance),
      '/temporada/$id/tesoreria',
    );
    expect(
      UbicacionWeb.ruta(id, SeccionTemporada.miembros),
      '/temporada/$id/plantilla',
    );
    expect(UbicacionWeb.leer('/temporada/$id/balance'), (
      temporada: id,
      seccion: SeccionTemporada.balance,
    ));
  });

  test('rutas ajenas o rotas no abren nada', () {
    expect(UbicacionWeb.leer('/'), isNull);
    expect(UbicacionWeb.leer('/temporada/no-es-un-id'), isNull);
    expect(UbicacionWeb.leer('/access_token=abc&type=recovery'), isNull);
    expect(UbicacionWeb.leer('/temporada/$id/gastos/extra'), isNull);
    // Sección desconocida: abre la portada.
    expect(UbicacionWeb.leer('/temporada/$id/inventada'), (
      temporada: id,
      seccion: null,
    ));
  });

  test('el enlace de invitación trae el código', () {
    expect(UbicacionWeb.leerInvitacion('/unirse/K7QM-2XPA'), 'K7QM-2XPA');
    expect(UbicacionWeb.leerInvitacion('/unirse/'), isNull);
    expect(UbicacionWeb.leerInvitacion('/unirse/a/b'), isNull);
    expect(UbicacionWeb.leerInvitacion('/temporada/x'), isNull);
  });
}
