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
  final listaCuotas = <Cuota>[];

  @override
  Future<List<Cuota>> cuotas(String cuenta, String temporada) async => [
    for (final c in listaCuotas.reversed)
      if (cuenta == 'lucia' || c.cargos.any((x) => x.usuarioId == cuenta))
        (
          id: c.id,
          concepto: c.concepto,
          creada: c.creada,
          cargos: [
            for (final x in c.cargos)
              if (cuenta == 'lucia' || x.usuarioId == cuenta) x,
          ],
        ),
  ];

  @override
  Future<void> crearCuota(
    String cuenta,
    String temporada, {
    required String id,
    required String concepto,
    required List<String> usuarios,
    required int importe,
  }) async {
    if (listaCuotas.any((c) => c.id == id)) return;
    listaCuotas.add((
      id: id,
      concepto: concepto,
      creada: DateTime(2026, 12, 1),
      cargos: [
        for (final u in usuarios)
          (usuarioId: u, importe: importe, pagado: null),
      ],
    ));
  }

  @override
  Future<void> marcarCuota(
    String cuenta,
    String temporada,
    String cuota,
    String usuario, {
    required bool pagado,
  }) async {
    final i = listaCuotas.indexWhere((c) => c.id == cuota);
    final c = listaCuotas[i];
    listaCuotas[i] = (
      id: c.id,
      concepto: c.concepto,
      creada: c.creada,
      cargos: [
        for (final x in c.cargos)
          x.usuarioId == usuario
              ? (
                  usuarioId: x.usuarioId,
                  importe: x.importe,
                  pagado: pagado ? DateTime(2026, 12, 2) : null,
                )
              : x,
      ],
    );
  }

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

Widget _panel(
  String cuenta,
  _Gastos gastos, {
  bool archivada = false,
  String cargo = 'jugador',
}) => MaterialApp(
  theme: TemaSquadra.tema,
  home: Scaffold(
    body: SingleChildScrollView(
      child: PanelBalance(
        cuenta: cuenta,
        temporada: Temporada(
          id: 'liga',
          cargo: cargo,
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
  testWidgets('el responsable pide una cuota y marca quién le ha pagado', (
    tester,
  ) async {
    final gastos = _Gastos();
    await _ver(tester, _panel('lucia', gastos, cargo: 'responsable'));
    expect(
      find.text('Aún no hay cuotas. Crea la primera con «Nueva cuota».'),
      findsOneWidget,
    );
    await tester.tap(find.text('Nueva cuota'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Concepto'),
      'Cuota de diciembre',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Importe por persona'),
      '15',
    );
    await tester.pump();
    // Por defecto, todos menos quien la pide.
    expect(find.text('A quién (2): cobrarás 30,00 € en total'), findsOneWidget);
    await tester.tap(find.text('Crear cuota'));
    await tester.pumpAndSettle();
    expect(gastos.listaCuotas.single.cargos.map((c) => c.usuarioId), [
      'ana',
      'marcos',
    ]);
    expect(
      find.text('Cobrado 0,00 € de 30,00 € · 0 de 2 han pagado'),
      findsOneWidget,
    );

    await tester.tap(find.widgetWithText(CheckboxListTile, 'Marcos'));
    await tester.pumpAndSettle();
    expect(
      find.text('Cobrado 15,00 € de 30,00 € · 1 de 2 han pagado'),
      findsOneWidget,
    );
    expect(find.text('15,00 € · pagado el 2 dic 2026'), findsOneWidget);
    // Con un pago marcado ya no se puede borrar la cuota.
    expect(
      find.byTooltip('Eliminar la cuota «Cuota de diciembre»'),
      findsNothing,
    );
  });

  testWidgets('el jugador ve solo su cuota y si la tiene pendiente', (
    tester,
  ) async {
    final gastos = _Gastos()
      ..listaCuotas.add((
        id: 'c1',
        concepto: 'Cuota de diciembre',
        creada: DateTime(2026, 12, 1),
        cargos: const [
          (usuarioId: 'marcos', importe: 1500, pagado: null),
          (usuarioId: 'ana', importe: 1000, pagado: null),
        ],
      ));
    await _ver(tester, _panel('marcos', gastos));
    expect(find.text('Tus cuotas'), findsOneWidget);
    expect(find.text('Pendiente'), findsOneWidget);
    expect(find.text('15,00 €'), findsOneWidget);
    expect(find.text('10,00 €'), findsNothing);
    expect(find.text('Nueva cuota'), findsNothing);
    expect(find.byType(CheckboxListTile), findsNothing);
  });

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
