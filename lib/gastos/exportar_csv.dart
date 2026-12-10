import 'package:squadra/balance/balance.dart';
import 'package:squadra/gastos/gasto.dart';

/// CSV de los gastos (una fila por participante, en el orden del reparto) y el
/// resumen de saldos: lo que deja cada uno según los gastos y lo que sigue
/// pendiente tras los cobros de saldo y las devoluciones de la caja
/// ([movimientos], los de `conElEquipo`, igual que Tesorería). Separador «;» y
/// coma decimal para que Excel en español lo abra en columnas; quien lo guarde
/// añade el BOM UTF-8.
String gastosCsv(
  List<Gasto> gastos,
  Map<String, String> nombres, {
  Iterable<String> miembros = const [],
  List<Pago> movimientos = const [],
}) {
  String nombre(String id) =>
      id == idCaja ? 'Caja del equipo' : nombres[id] ?? 'Antiguo miembro';
  final deGastos = {
    for (final s in calcularBalance(gastos, miembros)) s.usuarioId: s.saldo,
  };
  final total = gastos.fold(0, (t, g) => t + g.importe);
  final filas = <List<String>>[
    [
      'Fecha',
      'Concepto',
      'Categoría',
      'Importe (€)',
      'Pagó',
      'Reparto',
      'Participante',
      'Le corresponde (€)',
    ],
    for (final g in gastos)
      for (final p in g.partes)
        [
          _fecha(g.fecha),
          g.concepto,
          g.categoria.etiqueta,
          _importe(g.importe),
          nombre(g.pagadorId),
          g.personalizado ? 'Personalizado' : 'A partes iguales',
          nombre(p.usuarioId),
          _importe(p.importe),
        ],
    [],
    ['Resumen de saldos'],
    [
      'Miembro',
      'Ha pagado (€)',
      'Le corresponde (€)',
      'Saldo de los gastos (€)',
      'Pendiente (€)',
      'Estado',
    ],
    for (final s in calcularBalance(gastos, miembros, movimientos))
      [
        nombre(s.usuarioId),
        _importe(s.pagado),
        _importe(s.asignado),
        _importe(deGastos[s.usuarioId] ?? 0),
        _importe(s.saldo),
        s.usuarioId == idCaja
            ? (s.saldo < 0 ? 'Cobrado, falta devolverlo' : 'Al día')
            : estadoPendiente(deGastos[s.usuarioId] ?? 0, s.saldo),
      ],
    ['Total', _importe(total), _importe(total), _importe(0), _importe(0)],
  ];
  return tablaCsv(filas);
}

/// Cualquier tabla con las mismas reglas: «;», coma decimal y celdas a salvo
/// de fórmulas. [fechaCsv] e [importeCsv] dan el formato de cada celda.
String tablaCsv(List<List<String>> filas) =>
    '${filas.map((f) => f.map(_celda).join(';')).join('\r\n')}\r\n';
String fechaCsv(DateTime f) => _fecha(f);
String importeCsv(int centimos) => _importe(centimos);

/// Si ya se ha pagado lo que tocaba según los gastos o sigue pendiente.
String estadoPendiente(int deGastos, int pendiente) {
  if (pendiente == 0) {
    return deGastos < 0
        ? 'Pagado'
        : deGastos > 0
        ? 'Devuelto'
        : 'Al día';
  }
  final parte = pendiente != deGastos && deGastos != 0
      ? ' (parte saldada)'
      : '';
  return 'Pendiente: ${estadoSaldo(pendiente).toLowerCase()}$parte';
}

String _fecha(DateTime f) =>
    '${f.day.toString().padLeft(2, '0')}/${f.month.toString().padLeft(2, '0')}/${f.year}';

/// «-25,00»: sin símbolo ni miles para que la hoja lo lea como número.
String _importe(int centimos) =>
    '${centimos < 0 ? '-' : ''}${centimos.abs() ~/ 100},'
    '${(centimos.abs() % 100).toString().padLeft(2, '0')}';

/// Entre comillas si lleva separador, comillas o saltos. Un texto que empieza
/// por = + - @ se precede de ' para que la hoja no lo ejecute como fórmula.
String _celda(String texto) {
  var t = texto;
  if (RegExp(r'^[=+\-@\t\r]').hasMatch(t) && !RegExp(r'^-\d').hasMatch(t)) {
    t = "'$t";
  }
  return RegExp(r'[;"\r\n]').hasMatch(t) ? '"${t.replaceAll('"', '""')}"' : t;
}
