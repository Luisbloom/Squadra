import 'dart:math';

import 'package:squadra/gastos/gasto.dart';

/// Lo que ha pagado, lo que le corresponde y su saldo, en céntimos.
typedef SaldoMiembro = ({
  String usuarioId,
  int pagado,
  int asignado,
  int saldo,
});

/// Saldo pendiente de cada miembro: pagado menos asignado, más lo que ya ha
/// pagado a otros compañeros y menos lo que ha cobrado de ellos (solo pagos
/// confirmados; los de la caja no cuentan). Positivo, debe recibir; negativo,
/// debe aportar. Incluye a los miembros sin gastos, con cero. Ordenado de
/// quien más debe recibir a quien más debe aportar.
List<SaldoMiembro> calcularBalance(
  List<Gasto> gastos,
  Iterable<String> miembros, [
  List<Pago> pagos = const [],
]) {
  final liquidado = <String, int>{};
  for (final t in pagos) {
    if (t.estado != EstadoPago.confirmado) continue;
    final a = t.a;
    if (a == null) continue;
    liquidado.update(t.de, (v) => v + t.importe, ifAbsent: () => t.importe);
    liquidado.update(a, (v) => v - t.importe, ifAbsent: () => -t.importe);
  }
  final pagado = {for (final id in miembros) id: 0};
  final asignado = {for (final id in miembros) id: 0};
  for (final gasto in gastos) {
    pagado.update(
      gasto.pagadorId,
      (v) => v + gasto.importe,
      ifAbsent: () => gasto.importe,
    );
    asignado.putIfAbsent(gasto.pagadorId, () => 0);
    for (final parte in gasto.partes) {
      asignado.update(
        parte.usuarioId,
        (v) => v + parte.importe,
        ifAbsent: () => parte.importe,
      );
      pagado.putIfAbsent(parte.usuarioId, () => 0);
    }
  }
  for (final id in liquidado.keys) {
    pagado.putIfAbsent(id, () => 0);
    asignado.putIfAbsent(id, () => 0);
  }
  final filas = [
    for (final id in pagado.keys)
      (
        usuarioId: id,
        pagado: pagado[id]!,
        asignado: asignado[id]!,
        saldo: pagado[id]! - asignado[id]! + (liquidado[id] ?? 0),
      ),
  ]..sort((a, b) => b.saldo.compareTo(a.saldo));
  // Cada gasto reparte su importe y cada transferencia resta lo que suma, así
  // que los saldos se anulan.
  assert(filas.fold(0, (s, f) => s + f.saldo) == 0);
  return filas;
}

/// Texto del saldo para que se entienda sin depender del color.
String estadoSaldo(int saldo) => saldo > 0
    ? 'Debe recibir'
    : saldo < 0
    ? 'Debe aportar'
    : 'Al día';

/// Los saldos contando también los pagos entre compañeros que esperan
/// confirmación, como si ya estuvieran hechos. Así no se propone pagar dos
/// veces lo mismo. Es la misma cuenta que hace la base de datos.
List<SaldoMiembro> saldosEfectivos(List<SaldoMiembro> filas, List<Pago> pagos) {
  final pendiente = <String, int>{};
  for (final p in pagos) {
    final a = p.a;
    if (p.estado != EstadoPago.pendiente || a == null) continue;
    pendiente.update(p.de, (v) => v + p.importe, ifAbsent: () => p.importe);
    pendiente.update(a, (v) => v - p.importe, ifAbsent: () => -p.importe);
  }
  return [
    for (final f in filas)
      (
        usuarioId: f.usuarioId,
        pagado: f.pagado,
        asignado: f.asignado,
        saldo: f.saldo + (pendiente[f.usuarioId] ?? 0),
      ),
  ];
}

/// Un pago que falta para dejar las cuentas a cero: quién paga, a quién y cuánto.
typedef PagoPropuesto = ({String de, String a, int importe});

/// Quién paga a quién para que todos los saldos queden a cero, con como mucho
/// un pago menos que miembros con saldo. Quien más debe paga primero a quien
/// más tiene que recibir. Ningún importe pasa de lo que debe uno ni de lo
/// que tiene que recibir el otro, que es lo que exige la base de datos.
List<PagoPropuesto> liquidar(List<SaldoMiembro> saldos) {
  final orden = [...saldos]..sort((a, b) => b.saldo.compareTo(a.saldo));
  final acreedores = [
    for (final s in orden)
      if (s.saldo > 0) s,
  ];
  final deudores = [
    for (final s in orden.reversed)
      if (s.saldo < 0) s,
  ];
  final pendiente = [for (final s in acreedores) s.saldo];
  final pagos = <PagoPropuesto>[];
  var i = 0;
  for (final deudor in deudores) {
    var debe = -deudor.saldo;
    while (debe > 0 && i < acreedores.length) {
      final cantidad = min(debe, pendiente[i]);
      pagos.add((
        de: deudor.usuarioId,
        a: acreedores[i].usuarioId,
        importe: cantidad,
      ));
      debe -= cantidad;
      pendiente[i] -= cantidad;
      if (pendiente[i] == 0) i++;
    }
  }
  return pagos;
}
