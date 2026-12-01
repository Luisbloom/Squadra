import 'package:squadra/balance/balance.dart';
import 'package:squadra/gastos/gasto.dart';

/// CSV de los gastos (una fila por participante, en el orden del reparto) y el
/// resumen de saldos de esos gastos. Separador «;» y coma decimal para que
/// Excel en español lo abra en columnas; quien lo guarde añade el BOM UTF-8.
String gastosCsv(
  List<Gasto> gastos,
  Map<String, String> nombres, {
  Iterable<String> miembros = const [],
}) {
  String nombre(String id) => nombres[id] ?? 'Antiguo miembro';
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
    ['Resumen de saldos de los gastos'],
    ['Miembro', 'Ha pagado (€)', 'Le corresponde (€)', 'Saldo (€)', 'Estado'],
    for (final s in calcularBalance(gastos, miembros))
      [
        nombre(s.usuarioId),
        _importe(s.pagado),
        _importe(s.asignado),
        _importe(s.saldo),
        estadoSaldo(s.saldo),
      ],
    [
      'Total',
      _importe(gastos.fold(0, (t, g) => t + g.importe)),
      _importe(gastos.fold(0, (t, g) => t + g.importe)),
      _importe(0),
    ],
  ];
  return '${filas.map((f) => f.map(_celda).join(';')).join('\r\n')}\r\n';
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
