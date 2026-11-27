import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/agenda/actividad.dart';
import 'package:squadra/agenda/tira_jornada.dart';
import 'package:squadra/tema/tema_squadra.dart';

void main() {
  testWidgets('la temporada cabe en la tarjeta también con texto al 200 %', (
    tester,
  ) async {
    for (final escala in [1.0, 2.0]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: TemaSquadra.tema,
          home: Scaffold(
            body: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(escala)),
              child: Column(
                children: [
                  TiraJornada(
                    citas: [
                      (
                        id: 'liga',
                        temporada: 'Liga de invierno',
                        actividad: Actividad(
                          id: 'salida',
                          autorId: 'ana',
                          titulo: 'Salida en coches a Getafe',
                          fecha: DateTime(2026, 11, 28),
                          inicio: '09:30',
                          categoria: CategoriaActividad.desplazamiento,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      final tarjeta = tester.getRect(find.byType(InkWell));
      final temporada = tester.getRect(find.text('Liga de invierno'));
      expect(temporada.bottom, lessThan(tarjeta.bottom));
    }
  });
}
