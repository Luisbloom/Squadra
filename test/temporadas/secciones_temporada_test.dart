import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/temporadas/secciones_temporada.dart';

class _Consulta implements ServicioSecciones {
  final llamadas = <(String, SeccionTemporada, int)>[];
  final pendientes = <Completer<List<FilaSeccion>>>[];

  @override
  Future<List<FilaSeccion>> consultar(
    String temporadaId,
    SeccionTemporada seccion,
    int desde,
  ) {
    llamadas.add((temporadaId, seccion, desde));
    final peticion = Completer<List<FilaSeccion>>();
    pendientes.add(peticion);
    return peticion.future;
  }
}

void main() {
  testWidgets(
    'Cambiar de sección o de temporada descarta respuestas anteriores',
    (tester) async {
      final servicio = _Consulta();
      Widget pagina(String id) => MaterialApp(
        home: Scaffold(
          body: SeccionesTemporada(
            temporadaId: id,
            servicio: servicio,
            alCaducar: () {},
          ),
        ),
      );
      await tester.pumpWidget(pagina('norte'));
      expect(servicio.llamadas.single, ('norte', SeccionTemporada.agenda, 0));
      await tester.tap(find.text('Gastos'));
      await tester.pump();
      servicio.pendientes[1].complete([
        (titulo: 'Alquiler de pista', detalle: '10,00 €'),
      ]);
      servicio.pendientes[0].complete([
        (titulo: 'Partido anterior', detalle: '09:00'),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Alquiler de pista'), findsOneWidget);
      expect(find.text('Partido anterior'), findsNothing);
      await tester.tap(find.text('Plantilla'));
      await tester.pump();
      final respuestaAnterior = servicio.pendientes.last;
      await tester.pumpWidget(pagina('sur'));
      expect(servicio.llamadas.last, ('sur', SeccionTemporada.agenda, 0));
      respuestaAnterior.complete([
        (titulo: 'Miembro de la otra temporada', detalle: 'Jugador'),
      ]);
      servicio.pendientes.last.complete([]);
      await tester.pumpAndSettle();
      expect(find.text('Miembro de la otra temporada'), findsNothing);
      await tester.tap(find.text('Documentos'));
      await tester.pump();
      expect(servicio.llamadas.last, ('sur', SeccionTemporada.documentos, 0));
      servicio.pendientes.last.complete([]);
      await tester.pumpAndSettle();
      expect(find.text(SeccionTemporada.documentos.vacio), findsOneWidget);
    },
  );

  testWidgets(
    'Reintenta paginación sin duplicar filas y reconoce sesión caducada',
    (tester) async {
      final servicio = _Consulta();
      var caducada = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: SeccionesTemporada(
                temporadaId: 'norte',
                servicio: servicio,
                alCaducar: () => caducada = true,
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Plantilla'));
      await tester.pump();
      servicio.pendientes.last.complete(
        List.generate(
          tamanoPaginaSeccion + 1,
          (i) => (titulo: 'Jugador $i', detalle: 'Jugador'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Jugador 25'), findsNothing);
      await tester.ensureVisible(find.text('Ver más'));
      await tester.tap(find.text('Ver más'));
      await tester.pump();
      servicio.pendientes.last.completeError(Exception('sin conexión'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Reintentar'));
      await tester.tap(find.text('Reintentar'));
      await tester.pump();
      expect(servicio.llamadas.map((c) => c.$3), [0, 0, 25, 25]);
      servicio.pendientes.last.complete([
        (titulo: 'Jugador 25', detalle: 'Jugador'),
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Jugador 24'), findsOneWidget);
      expect(find.text('Jugador 25'), findsOneWidget);
      expect(find.text('Ver más'), findsNothing);
      await tester.ensureVisible(find.text('Documentos'));
      await tester.tap(find.text('Documentos'));
      await tester.pump();
      servicio.pendientes.last.completeError(const SesionCaducada());
      await tester.pump();
      expect(caducada, isTrue);
    },
  );
}
