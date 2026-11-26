import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:integration_test/integration_test.dart';
import 'package:squadra/cuenta/encuadrar_foto.dart';
import 'package:squadra/cuenta/pantalla_mi_cuenta.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/cuenta/servicio_foto.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/plantilla/carta_jugador.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('encuadrar, guardar y volver a abrir la foto del perfil', (
    tester,
  ) async {
    const correo = String.fromEnvironment('PERFIL_CORREO_PRUEBA');
    const clave = String.fromEnvironment('PERFIL_CLAVE_PRUEBA');
    final cliente = SupabaseClient(
      const String.fromEnvironment('SUPABASE_URL'),
      const String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY'),
    );
    addTearDown(cliente.dispose);
    final sesion = await cliente.auth.signInWithPassword(
      email: correo,
      password: clave,
    );
    final id = sesion.user!.id;
    final fotos = FotosSupabase(cliente: cliente);
    expect(
      await fotos.revision(id),
      isNull,
      reason: 'Usa una cuenta de pruebas sin retrato.',
    );

    Future<void> abrirPerfil() => tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        theme: TemaSquadra.tema,
        home: PantallaMiCuenta(
          sesion: SesionCuenta(id, correo),
          servicio: CuentaSupabase(cliente: cliente),
          servicioTemporadas: TemporadasSupabase(cliente: cliente),
          servicioEquipo: EquipoSupabase(cliente: cliente),
          servicioFoto: fotos,
          alCaducar: () => fail('La sesión debe seguir activa'),
          elegirFoto: (context) {
            final original = img.Image(width: 1700, height: 900);
            img.fill(original, color: img.ColorRgb8(255, 0, 0));
            img.fillRect(
              original,
              x1: 850,
              y1: 0,
              x2: 1699,
              y2: 899,
              color: img.ColorRgb8(0, 255, 0),
            );
            original.exif.imageIfd.orientation = 6;
            return encuadrarFotoDePerfil(context, img.encodeJpg(original));
          },
        ),
      ),
    );
    Future<void> pulsar(String texto) async {
      final boton = find.text(texto);
      final fin = DateTime.now().add(const Duration(seconds: 25));
      while (boton.evaluate().isEmpty && DateTime.now().isBefore(fin)) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(boton, findsOneWidget);
      await tester.ensureVisible(boton);
      await tester.tap(boton);
      await tester.pumpAndSettle();
    }

    await abrirPerfil();
    await pulsar('Elegir foto');
    await pulsar('Usar foto');
    final fin = DateTime.now().add(const Duration(seconds: 25));
    while (find.text('Foto guardada.').evaluate().isEmpty &&
        DateTime.now().isBefore(fin)) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final revision = await fotos.revision(id);
    expect(revision, isNotNull);
    addTearDown(() async {
      if (await fotos.revision(id) == revision) await fotos.quitar(id);
    });
    expect(find.text('Foto guardada.'), findsOneWidget);
    final jpeg = await fotos.leer(id, revision!);
    expect(jpeg.length, lessThanOrEqualTo(96 * 1024));
    final retrato = img.decodeJpg(jpeg)!;
    expect((retrato.width, retrato.height), (384, 384));
    expect(retrato.getPixel(192, 32).r, greaterThan(235));
    expect(retrato.getPixel(192, 352).g, greaterThan(235));
    await abrirPerfil();
    await pulsar('Quitar foto');
    expect(
      tester.widget<CartaJugador>(find.byType(CartaJugador)).foto,
      isA<MemoryImage>(),
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Quitar foto'));
    await tester.pumpAndSettle();
    final limite = DateTime.now().add(const Duration(seconds: 20));
    while (find.text('Foto eliminada.').evaluate().isEmpty &&
        DateTime.now().isBefore(limite)) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(await fotos.revision(id), isNull);
  });
}
