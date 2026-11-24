import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/balance/panel_balance.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/gastos/gasto.dart';
import 'package:squadra/gastos/servicio_gastos.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';

class _Gastos implements ServicioGastos {
  @override
  Future<List<Gasto>> listar(String cuenta, String temporada) async => [
    Gasto(
      id: 'pista',
      autorId: 'ana',
      pagadorId: 'ana',
      concepto: 'Alquiler de pista',
      importe: 12000,
      fecha: DateTime(2026, 11, 2),
      categoria: CategoriaGasto.alquilerPista,
      personalizado: false,
      partes: const [
        (usuarioId: 'ana', importe: 4000),
        (usuarioId: 'marcos', importe: 4000),
        (usuarioId: 'lucia', importe: 4000),
      ],
    ),
    Gasto(
      id: 'gasolina',
      autorId: 'lucia',
      pagadorId: 'marcos',
      concepto: 'Gasolina',
      importe: 3000,
      fecha: DateTime(2026, 11, 28),
      categoria: CategoriaGasto.transporte,
      personalizado: false,
      partes: const [
        (usuarioId: 'marcos', importe: 1500),
        (usuarioId: 'lucia', importe: 1500),
      ],
    ),
  ];
  @override
  dynamic noSuchMethod(Invocation llamada) => super.noSuchMethod(llamada);
}

class _Equipo implements ServicioEquipo {
  @override
  Future<List<MiembroEquipo>> miembros(String cuenta, String temporada) async =>
      const [
        (
          usuarioId: 'lucia',
          nombre: 'Lucía',
          cargo: 'responsable',
          posicion: null,
          dorsal: null,
          puesto: null,
        ),
        (
          usuarioId: 'ana',
          nombre: 'Ana',
          cargo: 'capitan',
          posicion: null,
          dorsal: null,
          puesto: null,
        ),
        (
          usuarioId: 'marcos',
          nombre: 'Marcos',
          cargo: 'jugador',
          posicion: null,
          dorsal: null,
          puesto: null,
        ),
      ];
  @override
  dynamic noSuchMethod(Invocation llamada) => super.noSuchMethod(llamada);
}

void main() {
  testWidgets('muestra el balance del ejemplo con etiquetas y suma cero', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(420, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: TemaSquadra.tema,
        home: Scaffold(
          body: SingleChildScrollView(
            child: PanelBalance(
              cuenta: 'marcos',
              temporada: Temporada(
                id: 'liga',
                cargo: 'jugador',
                archivada: false,
                datos: DatosTemporada(
                  nombre: 'Liga',
                  equipo: 'Squadra FS',
                  sede: 'Norte',
                  inicio: DateTime(2026, 9, 1),
                  fin: DateTime(2027, 6, 30),
                ),
              ),
              servicio: _Gastos(),
              servicioEquipo: _Equipo(),
              alCaducar: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Debes aportar 25,00 €'), findsOneWidget);
    expect(find.text('+80,00 €'), findsOneWidget);
    expect(find.text('−25,00 €'), findsOneWidget);
    expect(find.text('−55,00 €'), findsOneWidget);
    expect(find.text('Debe recibir '), findsOneWidget);
    expect(find.text('Debe aportar '), findsNWidgets(2));
    expect(find.text('150,00 €'), findsNWidgets(2));
    expect(find.text('cuadra al céntimo'), findsOneWidget);
    expect(find.text('Marcos (tú)'), findsOneWidget);
  });
}
