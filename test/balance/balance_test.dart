import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/balance/balance.dart';
import 'package:squadra/gastos/gasto.dart';
import 'package:squadra/gastos/reparto.dart';

Gasto _gasto(String pagador, int importe, List<String> personas) => Gasto(
  id: '$pagador$importe',
  autorId: pagador,
  pagadorId: pagador,
  concepto: 'Gasto',
  importe: importe,
  fecha: DateTime(2026, 11, 1),
  categoria: CategoriaGasto.transporte,
  personalizado: false,
  partes: [
    for (final (i, parte) in repartirIgual(importe, personas.length).indexed)
      (usuarioId: personas[i], importe: parte),
  ],
);

Pago _pago(
  String id,
  String de,
  String? a,
  int importe, {
  EstadoPago estado = EstadoPago.confirmado,
  String? cuota,
}) => (
  id: id,
  de: de,
  a: a,
  cuota: cuota,
  importe: importe,
  metodo: MetodoPago.bizum,
  estado: estado,
  registradoPor: de,
  fecha: DateTime(2026, 11, 30),
);

int _suma(List<SaldoMiembro> filas) => filas.fold(0, (s, f) => s + f.saldo);

void main() {
  test('ejemplo del enunciado: 150 € con saldos +80, −25 y −55', () {
    final filas = calcularBalance(
      [
        _gasto('ana', 12000, ['ana', 'marcos', 'lucia']),
        _gasto('marcos', 3000, ['marcos', 'lucia']),
      ],
      ['lucia', 'ana', 'marcos'],
    );
    expect(filas, [
      (usuarioId: 'ana', pagado: 12000, asignado: 4000, saldo: 8000),
      (usuarioId: 'marcos', pagado: 3000, asignado: 5500, saldo: -2500),
      (usuarioId: 'lucia', pagado: 0, asignado: 5500, saldo: -5500),
    ]);
    expect(filas.fold(0, (s, f) => s + f.pagado), 15000);
    expect(filas.fold(0, (s, f) => s + f.asignado), 15000);
    expect(_suma(filas), 0);
    expect(filas.map((f) => euros(f.saldo, signo: true)), [
      '+80,00 €',
      '−25,00 €',
      '−55,00 €',
    ]);
  });

  test('liquidación: Marcos paga 25 € a Ana y queda al día', () {
    final gastos = [
      _gasto('ana', 12000, ['ana', 'marcos', 'lucia']),
      _gasto('marcos', 3000, ['marcos', 'lucia']),
    ];
    final miembros = ['lucia', 'ana', 'marcos'];
    final pago = _pago('t1', 'marcos', 'ana', 2500);
    final filas = calcularBalance(gastos, miembros, [pago]);
    expect(filas, [
      (usuarioId: 'ana', pagado: 12000, asignado: 4000, saldo: 5500),
      (usuarioId: 'marcos', pagado: 3000, asignado: 5500, saldo: 0),
      (usuarioId: 'lucia', pagado: 0, asignado: 5500, saldo: -5500),
    ]);
    expect(_suma(filas), 0);
    // Tras el segundo pago, todo a cero y nada pendiente.
    final todo = calcularBalance(gastos, miembros, [
      pago,
      _pago('t2', 'lucia', 'ana', 5500),
    ]);
    expect(todo.every((f) => f.saldo == 0), isTrue);
    // Sin el pago vuelve el saldo original.
    expect(calcularBalance(gastos, miembros).map((f) => f.saldo), [
      8000,
      -2500,
      -5500,
    ]);
  });

  test('variante 4: el entrenador paga 10 € para tres jugadores', () {
    final filas = calcularBalance(
      [
        _gasto('javi', 1000, ['marcos', 'dani', 'sergio']),
      ],
      ['javi', 'marcos', 'dani', 'sergio', 'lucia'],
    );
    expect(
      {for (final f in filas) f.usuarioId: f.saldo},
      {'javi': 1000, 'marcos': -334, 'dani': -333, 'sergio': -333, 'lucia': 0},
    );
    expect(_suma(filas), 0);
  });

  test('sin gastos todos están al día y la suma sigue siendo cero', () {
    final filas = calcularBalance([], ['a', 'b']);
    expect(filas.every((f) => f.saldo == 0), isTrue);
    expect(filas.map((f) => estadoSaldo(f.saldo)).toSet(), {'Al día'});
  });

  test('los saldos suman cero con muchos repartos desiguales', () {
    final personas = ['a', 'b', 'c', 'd', 'e'];
    final gastos = [
      for (var i = 1; i < 60; i++)
        _gasto(personas[i % 5], i * 37 + 1, personas.sublist(0, 1 + i % 5)),
    ];
    expect(_suma(calcularBalance(gastos, personas)), 0);
  });

  test('las etiquetas no dependen del color', () {
    expect(estadoSaldo(8000), 'Debe recibir');
    expect(estadoSaldo(-2500), 'Debe aportar');
    expect(estadoSaldo(0), 'Al día');
  });

  test('solo cuentan los pagos confirmados entre compañeros', () {
    final gastos = [
      _gasto('ana', 12000, ['ana', 'marcos', 'lucia']),
      _gasto('marcos', 3000, ['marcos', 'lucia']),
    ];
    final miembros = ['lucia', 'ana', 'marcos'];
    final saldos = calcularBalance(gastos, miembros, [
      for (final estado in [
        EstadoPago.pendiente,
        EstadoPago.rechazado,
        EstadoPago.cancelado,
        EstadoPago.anulado,
      ])
        _pago(estado.name, 'marcos', 'ana', 2500, estado: estado),
      // Un pago a la caja no toca los saldos entre compañeros.
      _pago('cuota', 'lucia', null, 1500, cuota: 'c1'),
    ]);
    expect(saldos.map((f) => f.saldo), [8000, -2500, -5500]);
  });

  test(
    'los saldos se arreglan con el equipo y la caja sale como una fila más',
    () {
      final gastos = [
        _gasto('ana', 12000, ['ana', 'marcos', 'lucia']),
        _gasto('marcos', 3000, ['marcos', 'lucia']),
      ];
      final miembros = ['lucia', 'ana', 'marcos'];
      // Marcos paga sus 25 € al equipo (cobro de saldo) y el equipo devuelve
      // 25 € a Ana. Un pago de una cuota normal no cuenta.
      final movimientos = conElEquipo(
        [
          _pago('saldo', 'marcos', null, 2500, cuota: 'saldos'),
          _pago('cuota', 'lucia', null, 1500, cuota: 'diciembre'),
          _pago(
            'pendiente',
            'lucia',
            null,
            5500,
            cuota: 'saldos',
            estado: EstadoPago.pendiente,
          ),
        ],
        {'saldos'},
        [
          (
            id: 'devolucion',
            concepto: 'Devolución a Ana',
            importe: 2500,
            fecha: DateTime(2026, 12, 2),
            categoria: CategoriaGasto.otros,
            anulada: false,
            beneficiario: 'ana',
            confirmada: true,
          ),
          // Sin confirmar todavía: no cuenta.
          (
            id: 'en-camino',
            concepto: 'Devolución a Ana',
            importe: 1000,
            fecha: DateTime(2026, 12, 3),
            categoria: CategoriaGasto.otros,
            anulada: false,
            beneficiario: 'ana',
            confirmada: false,
          ),
        ],
      );
      final filas = calcularBalance(gastos, miembros, movimientos);
      expect(
        {for (final f in filas) f.usuarioId: f.saldo},
        {'ana': 5500, 'marcos': 0, 'lucia': -5500, idCaja: 0},
      );
      expect(_suma(filas), 0);
      // Si el equipo aún no ha devuelto nada, la caja «debe aportar» los 25 €
      // que tiene que devolver.
      final sinDevolver = calcularBalance(
        gastos,
        miembros,
        conElEquipo(
          [_pago('saldo', 'marcos', null, 2500, cuota: 'saldos')],
          {'saldos'},
          const [],
        ),
      );
      expect(sinDevolver.firstWhere((f) => f.usuarioId == idCaja).saldo, -2500);
      expect(_suma(sinDevolver), 0);
    },
  );
}
