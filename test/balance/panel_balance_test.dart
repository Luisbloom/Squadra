import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/balance/panel_balance.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/gastos/gasto.dart';
import 'package:squadra/gastos/servicio_gastos.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';

/// Tesorería en memoria con las mismas reglas que la base de datos: quien paga
/// deja el pago pendiente, quien cobra (o el responsable, en la caja) lo deja
/// confirmado, y cada jugador ve solo sus cuotas y sus pagos a la caja.
class _Gastos implements ServicioGastos {
  final listaPagos = <Pago>[];
  final avisos = <(String, String)>[];
  final listaCuotas = <Cuota>[];

  @override
  Future<List<Cuota>> cuotas(String cuenta, String temporada) async => [
    for (final c in listaCuotas.reversed)
      if (cuenta == 'lucia' || c.cargos.any((x) => x.usuarioId == cuenta))
        (
          id: c.id,
          concepto: c.concepto,
          creada: c.creada,
          fechaLimite: c.fechaLimite,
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
    required List<int> importes,
    DateTime? fechaLimite,
  }) async {
    if (listaCuotas.any((c) => c.id == id)) return;
    listaCuotas.add((
      id: id,
      concepto: concepto,
      creada: DateTime(2026, 12, 1),
      fechaLimite: fechaLimite,
      cargos: [
        for (final (i, u) in usuarios.indexed)
          (usuarioId: u, importe: importes[i]),
      ],
    ));
  }

  Pago _nuevo(
    String cuenta,
    String id,
    String de,
    String? a,
    String? cuota,
    int importe,
    MetodoPago metodo,
    EstadoPago estado,
  ) => (
    id: id,
    de: de,
    a: a,
    cuota: cuota,
    importe: importe,
    metodo: metodo,
    estado: estado,
    registradoPor: cuenta,
    fecha: DateTime(2026, 12, 2),
  );

  @override
  Future<EstadoPago> pagarCuota(
    String cuenta,
    String temporada, {
    required String id,
    required String cuota,
    required String usuario,
    required MetodoPago metodo,
  }) async {
    final cargo = listaCuotas
        .firstWhere((c) => c.id == cuota)
        .cargos
        .firstWhere((c) => c.usuarioId == usuario);
    final estado = cuenta == 'lucia'
        ? EstadoPago.confirmado
        : EstadoPago.pendiente;
    listaPagos.add(
      _nuevo(cuenta, id, usuario, null, cuota, cargo.importe, metodo, estado),
    );
    return estado;
  }

  @override
  Future<EstadoPago> registrarPago(
    String cuenta,
    String temporada, {
    required String id,
    required String de,
    required String a,
    required int importe,
    required MetodoPago metodo,
  }) async {
    final estado = cuenta == a ? EstadoPago.confirmado : EstadoPago.pendiente;
    listaPagos.add(_nuevo(cuenta, id, de, a, null, importe, metodo, estado));
    return estado;
  }

  @override
  Future<void> resolverPago(
    String cuenta,
    String temporada,
    String id,
    String accion,
  ) async {
    final i = listaPagos.indexWhere((p) => p.id == id);
    final p = listaPagos[i];
    listaPagos[i] = (
      id: p.id,
      de: p.de,
      a: p.a,
      cuota: p.cuota,
      importe: p.importe,
      metodo: p.metodo,
      estado: switch (accion) {
        'confirmar' => EstadoPago.confirmado,
        'rechazar' => EstadoPago.rechazado,
        'cancelar' => EstadoPago.cancelado,
        _ => EstadoPago.anulado,
      },
      registradoPor: p.registradoPor,
      fecha: p.fecha,
    );
  }

  @override
  Future<List<Pago>> pagos(String cuenta, String temporada) async => [
    for (final p in listaPagos)
      if (p.a != null || p.de == cuenta || cuenta == 'lucia') p,
  ];

  @override
  Future<EstadoCaja> caja(String cuenta, String temporada) async {
    final cobrado = [
      for (final p in listaPagos)
        if (p.a == null && p.estado == EstadoPago.confirmado) p.importe,
    ].fold(0, (s, i) => s + i);
    final total = [
      for (final c in listaCuotas)
        for (final x in c.cargos) x.importe,
    ].fold(0, (s, i) => s + i);
    final gastado = [
      for (final x in listaSalidas)
        if (!x.anulada) x.importe,
    ].fold(0, (s, i) => s + i);
    return (ingresos: cobrado, salidas: gastado, porCobrar: total - cobrado);
  }

  final listaSalidas = <SalidaCaja>[];

  @override
  Future<List<SalidaCaja>> salidas(String cuenta, String temporada) async => [
    ...listaSalidas.reversed,
  ];

  @override
  Future<void> pagarConCaja(
    String cuenta,
    String temporada, {
    required String id,
    required String concepto,
    required int importe,
    required DateTime fecha,
    required CategoriaGasto categoria,
  }) async => listaSalidas.add((
    id: id,
    concepto: concepto,
    importe: importe,
    fecha: fecha,
    categoria: categoria,
    anulada: false,
  ));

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
        // Una clave por cuenta: cambiar de sesión vuelve a leer.
        key: ValueKey(cuenta),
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
        avisar: (tipo, id) async => gastos.avisos.add((tipo, id)),
      ),
    ),
  ),
);

Future<void> _ver(WidgetTester tester, Widget panel) async {
  tester.view.physicalSize = const Size(420, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(panel);
  await tester.pumpAndSettle();
}

Future<void> _elegir(WidgetTester tester, String boton, String metodo) async {
  await tester.tap(find.text(boton).first);
  await tester.pumpAndSettle();
  await tester.tap(find.text(metodo));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('el responsable pide una cuota con importes distintos y apunta '
      'lo que cobra', (tester) async {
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
    await tester.tap(find.text('Un importe distinto para cada uno'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Importe de Ana'),
      '10',
    );
    await tester.pump();
    expect(find.text('A quién (2): cobrarás 25,00 € en total'), findsOneWidget);
    await tester.tap(find.text('Crear cuota'));
    await tester.pumpAndSettle();
    expect(
      gastos.listaCuotas.single.cargos.map((c) => (c.usuarioId, c.importe)),
      [('ana', 1000), ('marcos', 1500)],
    );
    expect(
      find.text('Cobrado 0,00 € de 25,00 € · 0 de 2 han pagado'),
      findsOneWidget,
    );

    // Marcos le da el dinero en mano: el responsable lo apunta y cuenta ya.
    await tester.tap(find.widgetWithText(OutlinedButton, 'Cobrado').last);
    await tester.pumpAndSettle();
    // Lo que cobra el responsable nunca va con tarjeta.
    expect(find.text('Tarjeta (ahora, con Stripe)'), findsNothing);
    await tester.tap(find.text('Efectivo'));
    await tester.pumpAndSettle();
    expect(gastos.listaPagos.single.estado, EstadoPago.confirmado);
    expect(
      find.text('Cobrado 15,00 € de 25,00 € · 1 de 2 han pagado'),
      findsOneWidget,
    );
    expect(find.text('Pagado el 2 dic 2026 · Efectivo'), findsOneWidget);
    // Con un pago ya no se puede borrar la cuota.
    expect(
      find.byTooltip('Eliminar la cuota «Cuota de diciembre»'),
      findsNothing,
    );
  });

  testWidgets('el jugador paga su cuota y no cuenta hasta que el responsable '
      'la confirma', (tester) async {
    final gastos = _Gastos()
      ..listaCuotas.add((
        id: 'c1',
        concepto: 'Cuota de diciembre',
        creada: DateTime(2026, 12, 1),
        fechaLimite: null,
        cargos: const [
          (usuarioId: 'marcos', importe: 1500),
          (usuarioId: 'ana', importe: 1000),
        ],
      ));
    await _ver(tester, _panel('marcos', gastos));
    expect(find.text('Tus cuotas'), findsOneWidget);
    expect(find.text('Debes 15,00 € al equipo.'), findsOneWidget);
    expect(find.text('10,00 €'), findsNothing);
    expect(find.text('Nueva cuota'), findsNothing);

    await tester.tap(find.widgetWithText(FilledButton, 'Pagar').first);
    await tester.pumpAndSettle();
    // Su propia cuota también se puede pagar con tarjeta.
    expect(find.text('Tarjeta (ahora, con Stripe)'), findsOneWidget);
    await tester.tap(find.text('Bizum'));
    await tester.pumpAndSettle();
    expect(gastos.listaPagos.single.estado, EstadoPago.pendiente);
    // Se avisa por correo al responsable de que tiene un pago por confirmar.
    expect(gastos.avisos, [('pago', gastos.listaPagos.single.id)]);
    expect(find.text('Pagado por Bizum, falta confirmarlo'), findsOneWidget);
    expect(find.text('Falta que el responsable lo confirme.'), findsOneWidget);
    expect((await gastos.caja('marcos', 'liga')).ingresos, 0);

    // El responsable lo ve en «Por confirmar» y lo confirma.
    await _ver(tester, _panel('lucia', gastos, cargo: 'responsable'));
    expect(
      find.text('Marcos dice que ha pagado 15,00 € de «Cuota de diciembre»'),
      findsOneWidget,
    );
    await tester.tap(find.text('Confirmar'));
    await tester.pumpAndSettle();
    expect(gastos.listaPagos.single.estado, EstadoPago.confirmado);
    // Y a Marcos le llega el recibo.
    expect(gastos.avisos.last, ('recibo', gastos.listaPagos.single.id));
    expect(find.text('Por confirmar'), findsNothing);
    expect(
      find.text('Cobrado 15,00 € de 25,00 € · 1 de 2 han pagado'),
      findsOneWidget,
    );
  });

  testWidgets('quién paga a quién: el pago cuenta cuando lo confirma quien '
      'lo recibe', (tester) async {
    final gastos = _Gastos();
    await _ver(tester, _panel('marcos', gastos));
    expect(find.text('Debes aportar 25,00 €'), findsOneWidget);
    expect(find.text('Marcos (tú) → Ana'), findsOneWidget);
    expect(find.text('Lucía → Ana'), findsOneWidget);
    // Marcos solo puede pagar lo suyo.
    expect(find.widgetWithText(FilledButton, 'Pagar'), findsOneWidget);

    await _elegir(tester, 'Pagar', 'Bizum');
    final pago = gastos.listaPagos.single;
    expect((pago.de, pago.a, pago.importe), ('marcos', 'ana', 2500));
    expect(pago.estado, EstadoPago.pendiente);
    // Aún no cuenta, pero ya no se propone otra vez: solo queda en el
    // historial.
    expect(find.text('Debes aportar 25,00 €'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Pagar'), findsNothing);
    expect(find.text('Marcos (tú) → Ana'), findsOneWidget);
    expect(find.text('Falta que Ana lo confirme.'), findsOneWidget);

    // Ana no lo ha recibido: lo rechaza y la deuda vuelve a proponerse.
    await _ver(tester, _panel('ana', gastos, cargo: 'capitan'));
    await tester.tap(find.text('No lo he recibido'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rechazar'));
    await tester.pumpAndSettle();
    expect(gastos.listaPagos.single.estado, EstadoPago.rechazado);
    expect(find.text('Por confirmar'), findsNothing);
    expect(
      find.widgetWithText(OutlinedButton, 'Me lo ha dado'),
      findsNWidgets(2),
    );

    // Marcos se lo da en mano y Ana lo apunta: confirmado al momento. (Lucía,
    // que debe más, va primera en la lista.)
    await tester.tap(find.widgetWithText(OutlinedButton, 'Me lo ha dado').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Efectivo'));
    await tester.pumpAndSettle();
    expect(gastos.listaPagos.last.estado, EstadoPago.confirmado);
    await _ver(tester, _panel('marcos', gastos));
    expect(find.text('Estás al día'), findsOneWidget);
    expect(find.text('cuadra al céntimo'), findsOneWidget);
    // En el historial quedan los dos, el rechazado y el bueno.
    expect(find.text('Bizum · 2 dic 2026 · Rechazado'), findsOneWidget);
    expect(find.text('Efectivo · 2 dic 2026 · Confirmado'), findsOneWidget);
    // Marcos no recibió el pago: no puede anularlo.
    expect(find.text('Anular'), findsNothing);
  });

  testWidgets('el responsable paga el árbitro con la caja, sin pasar de lo '
      'que hay', (tester) async {
    final gastos = _Gastos()
      ..listaCuotas.add((
        id: 'c1',
        concepto: 'Cuota de diciembre',
        creada: DateTime(2026, 12, 1),
        fechaLimite: null,
        cargos: const [(usuarioId: 'marcos', importe: 1500)],
      ));
    await gastos.pagarCuota(
      'lucia',
      'liga',
      id: 'p1',
      cuota: 'c1',
      usuario: 'marcos',
      metodo: MetodoPago.bizum,
    );
    await _ver(tester, _panel('lucia', gastos, cargo: 'responsable'));
    await tester.tap(find.text('Pagar con la caja'));
    await tester.pumpAndSettle();
    expect(find.text('Hay 15,00 € en la caja.'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Concepto'),
      'Árbitro de la jornada 5',
    );
    await tester.enterText(find.widgetWithText(TextFormField, 'Importe'), '20');
    await tester.tap(find.widgetWithText(FilledButton, 'Pagar').last);
    await tester.pumpAndSettle();
    // No deja pagar más de lo que hay.
    expect(find.text('No hay tanto dinero en la caja.'), findsOneWidget);
    expect(gastos.listaSalidas, isEmpty);
    await tester.enterText(find.widgetWithText(TextFormField, 'Importe'), '12');
    await tester.tap(find.widgetWithText(FilledButton, 'Pagar').last);
    await tester.pumpAndSettle();
    expect(gastos.listaSalidas.single.categoria, CategoriaGasto.arbitraje);
    expect(find.text('Árbitro de la jornada 5'), findsOneWidget);
    expect(find.text('3,00 €'), findsOneWidget);
  });

  testWidgets('en una temporada archivada no se puede pagar ni confirmar', (
    tester,
  ) async {
    await _ver(tester, _panel('marcos', _Gastos(), archivada: true));
    final pagar = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Pagar'),
    );
    expect(pagar.onPressed, isNull);
  });

  testWidgets('muestra el balance del ejemplo con etiquetas y suma cero', (
    tester,
  ) async {
    await _ver(tester, _panel('marcos', _Gastos()));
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
