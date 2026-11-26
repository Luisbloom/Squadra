import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as imagen;
import 'package:squadra/cuenta/pantalla_mi_cuenta.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/cuenta/servicio_foto.dart';
import 'package:squadra/plantilla/carta_jugador.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';

class _Cuenta extends Fake implements ServicioCuenta, ServicioTemporadas {
  @override
  Future<String> leerNombre(String id) async => 'Ana';

  @override
  Future<List<Temporada>> listar(String id) async => [];
}

class _Fotos implements ServicioFoto {
  Uint8List? bytes;
  int intentos = 0;

  @override
  Future<String?> revision(String cuenta) async => bytes == null ? null : 'r1';

  @override
  Future<Uint8List> leer(String usuarioId, String revision) async => bytes!;

  @override
  Future<String> guardar(String cuenta, Uint8List jpeg) async {
    if (++intentos == 1) throw const ErrorCuenta('Sin conexión.');
    bytes = jpeg;
    return 'r1';
  }

  @override
  Future<void> quitar(String cuenta) async => bytes = null;
}

void main() {
  testWidgets('sin temporada puede subir, reintentar y quitar su retrato', (
    tester,
  ) async {
    final cuenta = _Cuenta();
    final fotos = _Fotos();
    final retrato = imagen.encodeJpg(imagen.Image(width: 8, height: 8));
    var elecciones = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: TemaSquadra.tema,
        home: PantallaMiCuenta(
          sesion: const SesionCuenta('ana', 'ana@example.test'),
          servicio: cuenta,
          servicioTemporadas: cuenta,
          servicioFoto: fotos,
          alCaducar: () => fail('La sesión sigue activa'),
          elegirFoto: (_) async {
            elecciones++;
            return retrato;
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    Future<void> pulsar(Finder boton) async {
      await tester.ensureVisible(boton);
      await tester.tap(boton);
      await tester.pumpAndSettle();
    }

    expect(
      tester.widget<CartaJugador>(find.byType(CartaJugador)).datos.nombre,
      'Ana',
    );
    await pulsar(find.text('Elegir foto'));
    await pulsar(find.text('Reintentar subida'));
    expect(elecciones, 1);
    expect(fotos.bytes, retrato);
    expect(
      tester.widget<CartaJugador>(find.byType(CartaJugador)).foto,
      isA<MemoryImage>(),
    );
    await pulsar(find.text('Quitar foto'));
    await pulsar(find.text('Cancelar'));
    expect(fotos.bytes, retrato);
    await pulsar(find.text('Quitar foto'));
    await pulsar(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Quitar foto'),
      ),
    );
    expect(fotos.bytes, isNull);
    expect(tester.widget<CartaJugador>(find.byType(CartaJugador)).foto, isNull);
  });
}
