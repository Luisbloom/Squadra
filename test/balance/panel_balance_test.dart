import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/balance/balance.dart';
import 'package:squadra/balance/panel_balance.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/gastos/gasto.dart';
import 'package:squadra/gastos/servicio_gastos.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';

class _Gastos implements ServicioGastos {
  final eventos = StreamController<EventoTesoreria>.broadcast();
  bool fallaCorreo = false;
  @override
  Stream<EventoTesoreria> cambios(String cuenta, String temporada) =>
      eventos.stream;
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
          deSaldo: c.deSaldo,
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
      deSaldo: false,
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

  final aperturasTarjeta = <(String, String, int)>[];
  final recibosPedidos = <(String, String)>[];

  @override
  Future<Uint8List> recibo(String cuenta, String pago) async {
    recibosPedidos.add((cuenta, pago));
    // Como la función: sin conexión, el panel lo dice y no guarda nada.
    throw const ErrorCuenta('No se ha podido descargar el recibo.');
  }

  @override
  Future<Uri> pagarConTarjeta(
    String cuenta,
    String temporada, {
    required String id,
    required String cuota,
    required int importeEsperado,
  }) async {
    aperturasTarjeta.add((id, cuota, importeEsperado));
    final cargo = listaCuotas
        .firstWhere((c) => c.id == cuota)
        .cargos
        .firstWhere((c) => c.usuarioId == cuenta);
    if (cargo.importe != importeEsperado) {
      throw const ErrorCuenta(
        'El importe de la cuota ha cambiado. Revisa el cobro antes de pagar.',
      );
    }
    throw const ErrorCuenta('La conexión con Stripe se ha interrumpido.');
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

  /// Lo mismo que la base de datos: lo que debe cada uno por los gastos,
  /// menos lo que ya se le pidió y no ha pagado.
  @override
  Future<int> cobrarSaldos(String cuenta, String temporada, String id) async {
    final filas = calcularBalance(
      await listar(cuenta, temporada),
      const ['lucia', 'ana', 'marcos'],
      conElEquipo(listaPagos, {
        for (final c in listaCuotas)
          if (c.deSaldo) c.id,
      }, listaSalidas),
    );
    final cargos = [
      for (final f in filas)
        if (f.usuarioId != idCaja && f.saldo < 0)
          (usuarioId: f.usuarioId, importe: -f.saldo),
    ];
    listaCuotas.add((
      id: id,
      concepto: 'Saldo de gastos',
      creada: DateTime(2026, 12, 2),
      fechaLimite: null,
      cargos: cargos,
      deSaldo: true,
    ));
    return cargos.length;
  }

  @override
  Future<void> devolver(
    String cuenta,
    String temporada, {
    required String id,
    required String usuario,
    required int importe,
  }) async => listaSalidas.add((
    id: id,
    concepto: 'Devolución',
    importe: importe,
    fecha: DateTime(2026, 12, 3),
    categoria: CategoriaGasto.otros,
    anulada: false,
    beneficiario: usuario,
    confirmada: false,
  ));

  @override
  Future<void> responderDevolucion(
    String cuenta,
    String temporada,
    String id, {
    required bool recibida,
  }) async {
    final i = listaSalidas.indexWhere((x) => x.id == id);
    final x = listaSalidas[i];
    listaSalidas[i] = (
      id: x.id,
      concepto: x.concepto,
      importe: x.importe,
      fecha: x.fecha,
      categoria: x.categoria,
      anulada: !recibida,
      beneficiario: x.beneficiario,
      confirmada: recibida,
    );
  }

  @override
  Future<void> editarCargo(
    String cuenta,
    String temporada, {
    required String cuota,
    required String usuario,
    required int importe,
  }) async {
    final i = listaCuotas.indexWhere((c) => c.id == cuota);
    final c = listaCuotas[i];
    listaCuotas[i] = (
      id: c.id,
      concepto: c.concepto,
      creada: c.creada,
      fechaLimite: c.fechaLimite,
      cargos: [
        for (final x in c.cargos)
          x.usuarioId == usuario ? (usuarioId: usuario, importe: importe) : x,
      ],
      deSaldo: c.deSaldo,
    );
  }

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
  _Equipo({this.conEliminado = false});
  final bool conEliminado;

  @override
  Future<List<MiembroEquipo>> miembros(String cuenta, String temporada) async =>
      [
        (
          usuarioId: 'lucia',
          nombre: 'Lucía',
          cargo: 'responsable',
          posicion: null,
          dorsal: null,
          puesto: null,
          eliminado: false,
          fotoRevision: null,
        ),
        (
          usuarioId: 'ana',
          nombre: 'Ana',
          cargo: 'capitan',
          posicion: null,
          dorsal: null,
          puesto: null,
          eliminado: false,
          fotoRevision: null,
        ),
        (
          usuarioId: 'marcos',
          nombre: 'Marcos',
          cargo: 'jugador',
          posicion: null,
          dorsal: null,
          puesto: null,
          eliminado: false,
          fotoRevision: null,
        ),
        if (conEliminado)
          (
            usuarioId: 'leo',
            nombre: 'Usuario eliminado',
            cargo: 'jugador',
            posicion: null,
            dorsal: null,
            puesto: null,
            eliminado: true,
            fotoRevision: null,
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
  bool conEliminado = false,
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
        servicioEquipo: _Equipo(conEliminado: conEliminado),
        alCaducar: () {},
        avisar: (tipo, id) async {
          gastos.avisos.add((tipo, id));
          if (gastos.fallaCorreo) throw StateError('Sin correo');
        },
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

Future<void> _pestana(WidgetTester tester, String nombre) async {
  await tester.tap(find.text(nombre));
  await tester.pumpAndSettle();
}

Cuota _cuota(String id, String concepto, List<CargoCuota> cargos) => (
  id: id,
  concepto: concepto,
  creada: DateTime(2026, 12, 1),
  fechaLimite: null,
  deSaldo: false,
  cargos: cargos,
);

void main() {
  testWidgets('advierte del corte del directo y actualiza al reconectar', (
    tester,
  ) async {
    final gastos = _Gastos();
    await _ver(tester, _panel('marcos', gastos));
    gastos.eventos.add(EventoTesoreria.desconectada);
    await tester.pumpAndSettle();
    expect(find.textContaining('Sin conexión en directo'), findsOneWidget);
    gastos.listaCuotas.add(
      _cuota('c1', 'Pista', const [(usuarioId: 'marcos', importe: 750)]),
    );
    gastos.eventos.add(EventoTesoreria.conectada);
    await tester.pumpAndSettle();
    expect(find.textContaining('Sin conexión en directo'), findsNothing);
    expect(find.text('Tienes que pagar 7,50 €'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    unawaited(gastos.eventos.close());
  });
  testWidgets(
    'el responsable fija el importe de cada miembro y consulta los cobros',
    (tester) async {
      final gastos = _Gastos()..fallaCorreo = true;
      await _ver(tester, _panel('lucia', gastos, cargo: 'responsable'));
      expect(
        find.text('Aún no hay cobros. Crea el primero con «Nuevo cobro».'),
        findsOneWidget,
      );
      await tester.tap(find.text('Nuevo cobro'));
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
      // Por defecto, todos menos quien lo pide.
      expect(
        find.text('A quién (2): cobrarás 30,00 € en total'),
        findsOneWidget,
      );
      await tester.tap(find.text('Un importe distinto para cada uno'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Importe de Ana'),
        '10',
      );
      await tester.pump();
      expect(
        find.text('A quién (2): cobrarás 25,00 € en total'),
        findsOneWidget,
      );
      await tester.tap(find.text('Crear cobro'));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('Envío de los avisos por correo sin confirmar'),
        findsOneWidget,
      );
      expect(
        gastos.listaCuotas.single.cargos.map((c) => (c.usuarioId, c.importe)),
        [('ana', 1000), ('marcos', 1500)],
      );
      // Plegado se ve solo el progreso; al abrirlo, cada persona.
      expect(
        find.text('Cobrado 0,00 € de 25,00 € · 0 de 2 han pagado'),
        findsOneWidget,
      );
      expect(find.text('Cobrado'), findsNothing);
      await tester.tap(find.text('Cuota de diciembre'));
      await tester.pumpAndSettle();

      // Mientras Ana no lo pague, se puede cambiar lo que se le pide.
      await tester.tap(find.byTooltip('Cambiar el importe de Ana'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nuevo importe'),
        '12',
      );
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(gastos.listaCuotas.single.cargos.first.importe, 1200);
      expect(
        find.text('Cobrado 0,00 € de 27,00 € · 0 de 2 han pagado'),
        findsOneWidget,
      );

      expect(find.text('Cobrado'), findsNothing);
      expect(find.text('Pagar con tarjeta'), findsNothing);
      expect(gastos.listaPagos, isEmpty);
      gastos.listaPagos.add(
        gastos._nuevo(
          'marcos',
          'stripe',
          'marcos',
          null,
          gastos.listaCuotas.single.id,
          1500,
          MetodoPago.tarjeta,
          EstadoPago.confirmado,
        ),
      );
      await _ver(tester, _panel('marcos', gastos));
      await _ver(tester, _panel('lucia', gastos, cargo: 'responsable'));
      expect(
        find.text('Cobrado 15,00 € de 27,00 € · 1 de 2 han pagado'),
        findsOneWidget,
      );
      if (find.text('Pagado el 2 dic 2026 · Tarjeta').evaluate().isEmpty) {
        await tester.tap(find.text('Cuota de diciembre'));
        await tester.pumpAndSettle();
      }
      expect(find.text('Pagado el 2 dic 2026 · Tarjeta'), findsOneWidget);
      expect(find.byTooltip('Cambiar el importe de Marcos'), findsNothing);
      expect(find.text('Eliminar «Cuota de diciembre»'), findsNothing);
    },
  );

  testWidgets(
    'un pago cancelado también impide eliminar la cuota, como en el servidor',
    (tester) async {
      final gastos = _Gastos();
      gastos.listaCuotas.add((
        id: 'q-prueba',
        concepto: 'Cuota de prueba',
        creada: DateTime(2026, 12, 1),
        fechaLimite: null,
        deSaldo: false,
        cargos: [(usuarioId: 'marcos', importe: 500)],
      ));
      await _ver(tester, _panel('lucia', gastos, cargo: 'responsable'));
      await tester.tap(find.text('Cuota de prueba'));
      await tester.pumpAndSettle();
      expect(find.text('Eliminar «Cuota de prueba»'), findsOneWidget);

      // Checkout caducado: el pago queda cancelado y sin cobrar nada.
      gastos.listaPagos.add(
        gastos._nuevo(
          'marcos',
          'p-caducado',
          'marcos',
          null,
          'q-prueba',
          500,
          MetodoPago.tarjeta,
          EstadoPago.cancelado,
        ),
      );
      // Cambiar de cuenta y volver obliga al panel a leer otra vez.
      await _ver(tester, _panel('marcos', gastos));
      await _ver(tester, _panel('lucia', gastos, cargo: 'responsable'));
      if (find.text('Marcos · 5,00 €').evaluate().isEmpty) {
        await tester.tap(find.text('Cuota de prueba'));
        await tester.pumpAndSettle();
      }
      expect(find.text('Marcos · 5,00 €'), findsOneWidget);
      expect(find.text('Eliminar «Cuota de prueba»'), findsNothing);
    },
  );

  testWidgets(
    'el jugador inicia exclusivamente su cargo con Stripe y revisa un cambio de importe',
    (tester) async {
      final gastos = _Gastos()
        ..listaCuotas.add(
          _cuota('c1', 'Inscripción', const [
            (usuarioId: 'marcos', importe: 1000),
            (usuarioId: 'ana', importe: 1800),
          ]),
        );
      await _ver(tester, _panel('marcos', gastos));
      expect(find.text('Tienes que pagar 10,00 €'), findsOneWidget);
      expect(find.text('18,00 €'), findsNothing);
      expect(find.text('Nuevo cobro'), findsNothing);
      await gastos.editarCargo(
        'lucia',
        'liga',
        cuota: 'c1',
        usuario: 'marcos',
        importe: 1500,
      );
      await tester.tap(find.text('Pagar con tarjeta').first);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('El importe de la cuota ha cambiado.'),
        findsOneWidget,
      );
      expect(gastos.aperturasTarjeta.single.$3, 1000);
      expect(gastos.listaPagos, isEmpty);
      expect(find.text('Tienes que pagar 15,00 €'), findsOneWidget);
      await tester.tap(find.text('Pagar con tarjeta').first);
      await tester.pumpAndSettle();
      expect(gastos.aperturasTarjeta.last.$2, 'c1');
      expect(gastos.aperturasTarjeta.last.$3, 1500);
      expect(find.text('Bizum'), findsNothing);
      expect(gastos.avisos, isEmpty);
    },
  );

  testWidgets('solo quien pagó ve «Recibo» en sus pagos confirmados', (
    tester,
  ) async {
    final gastos = _Gastos();
    gastos.listaCuotas
      ..add(
        _cuota('c1', 'Inscripción', const [
          (usuarioId: 'marcos', importe: 2000),
          (usuarioId: 'lucia', importe: 2000),
        ]),
      )
      ..add(
        _cuota('c2', 'Equipación', const [
          (usuarioId: 'marcos', importe: 1750),
        ]),
      );
    gastos.listaPagos
      ..add(
        gastos._nuevo(
          'marcos',
          'pago-marcos',
          'marcos',
          null,
          'c1',
          2000,
          MetodoPago.tarjeta,
          EstadoPago.confirmado,
        ),
      )
      ..add(
        gastos._nuevo(
          'marcos',
          'pago-espera',
          'marcos',
          null,
          'c2',
          1750,
          MetodoPago.tarjeta,
          EstadoPago.pendiente,
        ),
      );
    // El responsable no descarga el recibo de otro.
    await _ver(tester, _panel('lucia', gastos, cargo: 'responsable'));
    await tester.tap(find.text('Inscripción').last);
    await tester.pumpAndSettle();
    expect(find.text('Marcos · 20,00 €'), findsOneWidget);
    expect(find.text('Recibo'), findsNothing);

    // El jugador: recibo del pago confirmado, no del que espera a Stripe.
    await _ver(tester, _panel('marcos', gastos));
    expect(find.text('Recibo'), findsOneWidget);
    await tester.tap(find.text('Recibo'));
    await tester.pumpAndSettle();
    expect(gastos.recibosPedidos, [('marcos', 'pago-marcos')]);
    expect(find.text('No se ha podido descargar el recibo.'), findsOneWidget);
  });

  testWidgets('solo el titular retoma la misma reserva de tarjeta', (
    tester,
  ) async {
    final gastos = _Gastos();
    gastos.listaCuotas.add(
      _cuota('c1', 'Inscripción', const [(usuarioId: 'marcos', importe: 1000)]),
    );
    gastos.listaPagos.add(
      gastos._nuevo(
        'marcos',
        'pago-original',
        'marcos',
        null,
        'c1',
        1000,
        MetodoPago.tarjeta,
        EstadoPago.pendiente,
      ),
    );
    await _ver(tester, _panel('lucia', gastos, cargo: 'responsable'));
    expect(find.text('Retomar pago con tarjeta'), findsNothing);
    await _ver(tester, _panel('marcos', gastos));
    expect(find.text('Pagar con tarjeta'), findsNothing);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('Retomar pago con tarjeta'));
      await tester.pumpAndSettle();
      expect(find.text('Bizum'), findsNothing);
      expect(
        find.text('La conexión con Stripe se ha interrumpido.'),
        findsOneWidget,
      );
    }
    expect(gastos.aperturasTarjeta, [
      ('pago-original', 'c1', 1000),
      ('pago-original', 'c1', 1000),
    ]);
    expect(gastos.listaPagos, hasLength(1));
  });

  testWidgets(
    'el responsable puede emitir cuotas por saldos históricos y consultar la caja',
    (tester) async {
      final gastos = _Gastos();
      gastos.listaSalidas.add((
        id: 'salida',
        concepto: 'Árbitro de la jornada 5',
        importe: 1200,
        fecha: DateTime(2026, 12, 2),
        categoria: CategoriaGasto.arbitraje,
        anulada: false,
        beneficiario: null,
        confirmada: false,
      ));
      gastos.listaPagos.add(
        gastos._nuevo(
          'marcos',
          'efectivo-antiguo',
          'marcos',
          null,
          null,
          1500,
          MetodoPago.efectivo,
          EstadoPago.confirmado,
        ),
      );
      await _ver(tester, _panel('lucia', gastos, cargo: 'responsable'));
      await _pestana(tester, 'Gastos y saldos');
      expect(find.text('Devolver'), findsNothing);
      await tester.tap(find.text('Cobrar saldos'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cobrar saldos').last);
      await tester.pumpAndSettle();
      final saldo = gastos.listaCuotas.single;
      expect(saldo.deSaldo, isTrue);
      expect(
        {for (final cargo in saldo.cargos) cargo.usuarioId: cargo.importe},
        {'marcos': 2500, 'lucia': 5500},
      );
      expect(gastos.avisos, [('cuota', saldo.id)]);
      await _pestana(tester, 'Caja');
      expect(find.text('Árbitro de la jornada 5'), findsOneWidget);
      expect(find.textContaining('Efectivo'), findsOneWidget);
      expect(find.text('Pagar con la caja'), findsNothing);
      expect(find.text('Anular'), findsNothing);
      expect(find.text('Confirmar'), findsNothing);
      expect(find.byTooltip('Anular «Árbitro de la jornada 5»'), findsNothing);
    },
  );

  testWidgets(
    'registra un reembolso parcial que solo confirma su beneficiaria',
    (tester) async {
      final gastos = _Gastos();
      gastos.listaPagos.add(
        gastos._nuevo(
          'marcos',
          'pago',
          'marcos',
          null,
          null,
          1500,
          MetodoPago.tarjeta,
          EstadoPago.confirmado,
        ),
      );
      await _ver(tester, _panel('lucia', gastos, cargo: 'responsable'));
      await _pestana(tester, 'Gastos y saldos');
      await tester.tap(find.text('Registrar reembolso a Ana'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField), '20');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('El máximo disponible es 15,00 €.'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField), '12');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(gastos.listaSalidas.single.importe, 1200);
      expect(find.text('Lo he recibido'), findsNothing);
      await _ver(tester, _panel('ana', gastos, cargo: 'capitan'));
      await tester.tap(find.text('Lo he recibido'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmar recepción'));
      await tester.pumpAndSettle();
      expect(gastos.listaSalidas.single.confirmada, isTrue);
      expect(find.text('Saldo de gastos a tu favor: 68,00 €'), findsOneWidget);
      expect(find.text('Lo he recibido'), findsNothing);
    },
  );

  testWidgets('un cobro nuevo no se puede pedir a una cuenta eliminada', (
    tester,
  ) async {
    await _ver(
      tester,
      _panel('lucia', _Gastos(), cargo: 'responsable', conEliminado: true),
    );
    await tester.tap(find.text('Nuevo cobro'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Marcos'), findsWidgets);
    expect(find.textContaining('Usuario eliminado'), findsNothing);
  });

  testWidgets('en una temporada archivada no se puede pagar ni confirmar', (
    tester,
  ) async {
    final gastos = _Gastos()
      ..listaCuotas.add(
        _cuota('c1', 'Cuota de diciembre', const [
          (usuarioId: 'marcos', importe: 1500),
        ]),
      );
    await _ver(tester, _panel('marcos', gastos, archivada: true));
    final pagar = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Pagar con tarjeta').first,
    );
    expect(pagar.onPressed, isNull);
  });

  testWidgets('muestra el balance del ejemplo con etiquetas y suma cero', (
    tester,
  ) async {
    await _ver(tester, _panel('marcos', _Gastos()));
    await _pestana(tester, 'Gastos y saldos');
    expect(find.text('+80,00 €'), findsOneWidget);
    expect(find.text('−25,00 €'), findsOneWidget);
    expect(find.text('−55,00 €'), findsOneWidget);
    expect(find.text('Debe recibir'), findsOneWidget);
    expect(find.text('Debe aportar'), findsNWidgets(2));
    expect(
      find.text('Pagó 120,00 € · le corresponden 40,00 €'),
      findsOneWidget,
    );
    expect(find.text('Gastado: 150,00 € · cuadra al céntimo'), findsOneWidget);
    expect(find.text('Marcos (tú)'), findsOneWidget);
    // La caja no sale mientras no guarde dinero de los saldos.
    expect(find.text('Caja del equipo'), findsNothing);
  });
}
