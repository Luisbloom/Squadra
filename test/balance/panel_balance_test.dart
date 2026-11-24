import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/balance/panel_balance.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/gastos/gasto.dart';
import 'package:squadra/gastos/servicio_gastos.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';

class _Gastos implements ServicioGastos {
  final pagos = <Transferencia>[];
  int envios = 0;

  @override
  Future<List<Transferencia>> transferencias(
    String cuenta,
    String temporada,
  ) async => [...pagos];

  @override
  Future<void> registrarTransferencia(
    String cuenta,
    String temporada,
    Transferencia transferencia,
  ) async {
    envios++;
    if (pagos.any((p) => p.id == transferencia.id)) return;
    pagos.add(transferencia);
  }

  @override
  Future<void> deshacerTransferencia(
    String cuenta,
    String temporada,
    String id,
  ) async => pagos.removeWhere((p) => p.id == id);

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

Widget _panel(String cuenta, _Gastos gastos, {bool archivada = false}) =>
    MaterialApp(
      theme: TemaSquadra.tema,
      home: Scaffold(
        body: SingleChildScrollView(
          child: PanelBalance(
            cuenta: cuenta,
            temporada: Temporada(
              id: 'liga',
              cargo: 'jugador',
              archivada: archivada,
              datos: DatosTemporada(
                nombre: 'Liga',
                equipo: 'Squadra FS',
                sede: 'Norte',
                inicio: DateTime(2026, 9, 1),
                fin: DateTime(2027, 6, 30),
              ),
            ),
            servicio: gastos,
            servicioEquipo: _Equipo(),
            alCaducar: () {},
          ),
        ),
      ),
    );

Future<void> _ver(WidgetTester tester, Widget panel) async {
  tester.view.physicalSize = const Size(420, 2000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(panel);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Marcos marca como pagados 25 € a Ana y queda al día', (
    tester,
  ) async {
    final gastos = _Gastos();
    await _ver(tester, _panel('marcos', gastos));
    // Solo ve el botón del pago en el que él es parte (no el de Lucía).
    final marcar = find.text('He pagado 25,00 € a Ana');
    expect(marcar, findsOneWidget);
    expect(find.textContaining('He pagado 55'), findsNothing);
    await tester.tap(marcar);
    await tester.pumpAndSettle();
    expect(gastos.envios, 1);
    expect(gastos.pagos.single, (
      id: gastos.pagos.single.id,
      de: 'marcos',
      a: 'ana',
      importe: 2500,
      fecha: gastos.pagos.single.fecha,
    ));
    expect(find.text('Estás al día'), findsOneWidget);
    expect(find.text('+55,00 €'), findsOneWidget);
    expect(find.text('cuadra al céntimo'), findsOneWidget);
    expect(find.text('Pago de 25,00 € registrado.'), findsOneWidget);
    expect(find.text('Pagos hechos'), findsOneWidget);
    expect(find.textContaining('He pagado'), findsNothing);

    await tester.tap(find.text('Deshacer'));
    await tester.pumpAndSettle();
    expect(gastos.pagos, isEmpty);
    expect(find.text('Debes aportar 25,00 €'), findsOneWidget);
    expect(find.text('He pagado 25,00 € a Ana'), findsOneWidget);
  });

  testWidgets('quien no paga ni cobra no puede marcar ni deshacer', (
    tester,
  ) async {
    final gastos = _Gastos()
      ..pagos.add((
        id: 't1',
        de: 'marcos',
        a: 'ana',
        importe: 2500,
        fecha: DateTime(2026, 11, 30),
      ));
    await _ver(tester, _panel('lucia', gastos));
    // Lucía solo ve su propio pago pendiente a Ana.
    expect(find.textContaining('He pagado'), findsOneWidget);
    expect(find.text('He pagado 55,00 € a Ana'), findsOneWidget);
    expect(find.text('Deshacer'), findsNothing);
  });

  testWidgets('en una temporada archivada los pagos no se tocan', (
    tester,
  ) async {
    await _ver(tester, _panel('marcos', _Gastos(), archivada: true));
    final boton = tester.widget<FilledButton>(
      find.ancestor(
        of: find.text('He pagado 25,00 € a Ana'),
        matching: find.byWidgetPredicate((w) => w is FilledButton),
      ),
    );
    expect(boton.onPressed, isNull);
  });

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
