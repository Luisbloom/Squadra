import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/plantilla/carta_jugador.dart';
import 'package:squadra/plantilla/compartir_carta.dart';
import 'package:squadra/tema/tema_squadra.dart';

void main() {
  testWidgets('comparte el póster como PNG de 1080 × 1350', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Uint8List? enviado;
    await tester.pumpWidget(
      MaterialApp(
        theme: TemaSquadra.tema,
        home: Scaffold(
          body: DialogoCompartirCarta(
            datos: const DatosCarta(
              nombre: 'Ana',
              posicion: 'ALA',
              dorsal: 7,
              estadisticas: (
                partidos: 5,
                goles: 4,
                asistencias: 3,
                mvps: 2,
                mvpUltimo: true,
              ),
            ),
            equipo: 'Sala Sur',
            temporada: 'Liga de invierno 2026-27',
            compartir: (png) async => enviado = png,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('★ MVP'), findsOneWidget);
    expect(find.text('SALA SUR'), findsOneWidget);
    expect(find.text('MVP'), findsWidgets);

    await tester.runAsync(() async {
      await tester.tap(find.text('Compartir imagen'));
      for (var i = 0; i < 50 && enviado == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await tester.pump();
    expect(enviado, isNotNull);
    expect(enviado!.sublist(0, 4), [0x89, 0x50, 0x4E, 0x47]);
    final imagen = await tester.runAsync(() async {
      final codec = await ui.instantiateImageCodec(enviado!);
      return (await codec.getNextFrame()).image;
    });
    expect((imagen!.width, imagen.height), (1080, 1350));
  });
}
