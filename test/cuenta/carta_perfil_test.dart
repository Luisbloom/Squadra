import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/admin/servicio_admin.dart';
import 'package:squadra/cuenta/pantalla_mi_cuenta.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/cuenta/servicio_foto.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/plantilla/carta_jugador.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';

Temporada _temporada(String id, String nombre, {bool archivada = false}) =>
    Temporada(
      id: id,
      cargo: 'jugador',
      archivada: archivada,
      datos: DatosTemporada(
        nombre: nombre,
        equipo: 'Club',
        sede: 'Pabellón',
        inicio: DateTime(2026, 9),
        fin: DateTime(2027, 6),
      ),
    );

class _Cuenta extends Fake implements ServicioCuenta, ServicioTemporadas {
  @override
  Future<String> leerNombre(String id) async => 'Ana';

  @override
  Future<List<Temporada>> listar(String id) async => [
    _temporada('t1', 'Liga de otoño'),
    _temporada('t0', 'Liga 2025', archivada: true),
  ];
}

class _Equipo extends Fake implements ServicioEquipo {
  // Un dorsal distinto en cada temporada para ver que la carta cambia.
  @override
  Future<List<MiembroEquipo>> miembros(String cuenta, String temporada) async =>
      [
        (
          usuarioId: 'ana',
          nombre: 'Ana',
          fotoRevision: null,
          cargo: 'jugador',
          posicion: 'ala',
          dorsal: temporada == 't1' ? 7 : 10,
          puesto: null,
          eliminado: false,
        ),
      ];

  @override
  Future<Map<String, EstadisticasCarta>> estadisticas(
    String cuenta,
    String temporada,
  ) async => {};
}

class _Fotos extends Fake implements ServicioFoto {
  @override
  Future<String?> revision(String cuenta) async => null;
}

class _Admin extends Fake implements ServicioAdmin {
  @override
  Future<bool> soySuperadmin() async => false;
  @override
  Future<EstadoVerificacion> estadoVerificacion() async =>
      const SinVerificacion();
  @override
  Future<bool> correoActivo() async => false;
}

void main() {
  testWidgets('la carta cambia de temporada y la verificación tiene su '
      'pantalla', (tester) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final cuenta = _Cuenta();
    await tester.pumpWidget(
      MaterialApp(
        theme: TemaSquadra.tema,
        home: PantallaMiCuenta(
          sesion: const SesionCuenta('ana', 'ana@example.test'),
          servicio: cuenta,
          servicioTemporadas: cuenta,
          servicioEquipo: _Equipo(),
          servicioFoto: _Fotos(),
          servicioAdmin: _Admin(),
          alCaducar: () => fail('La sesión sigue activa'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    int? dorsal() =>
        tester.widget<CartaJugador>(find.byType(CartaJugador)).datos.dorsal;

    expect(dorsal(), 7);
    expect(find.byType(DropdownButton<String>), findsOneWidget);
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Liga 2025 (archivada)').last);
    await tester.pumpAndSettle();
    expect(dorsal(), 10);

    expect(find.text('Notificaciones'), findsOneWidget);
    final boton = find.text('Verificación en dos pasos');
    await tester.ensureVisible(boton);
    await tester.tap(boton);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget); // ventana, no página
    expect(find.text('App de verificación'), findsOneWidget);
    expect(find.text('Código por correo'), findsOneWidget);
    expect(find.textContaining('¿Has perdido el móvil?'), findsOneWidget);
    await tester.tap(find.byTooltip('Cerrar'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsNothing);
    expect(find.text('Tu carta'), findsOneWidget); // sigue en Mi perfil
  });
}
