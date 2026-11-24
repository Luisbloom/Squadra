import 'package:squadra/gastos/gasto.dart';

/// Lo que ha pagado, lo que le corresponde y su saldo, en céntimos.
typedef SaldoMiembro = ({
  String usuarioId,
  int pagado,
  int asignado,
  int saldo,
});

/// Saldo pendiente de cada miembro: pagado menos asignado, más lo que ya ha
/// transferido y menos lo que ha cobrado. Positivo, debe recibir; negativo,
/// debe aportar. Incluye a los miembros sin gastos, con cero. Ordenado de
/// quien más debe recibir a quien más debe aportar.
List<SaldoMiembro> calcularBalance(
  List<Gasto> gastos,
  Iterable<String> miembros, [
  List<Transferencia> transferencias = const [],
]) {
  final liquidado = <String, int>{};
  for (final t in transferencias) {
    liquidado.update(t.de, (v) => v + t.importe, ifAbsent: () => t.importe);
    liquidado.update(t.a, (v) => v - t.importe, ifAbsent: () => -t.importe);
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
