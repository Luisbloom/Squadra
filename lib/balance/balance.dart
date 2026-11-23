import 'package:squadra/gastos/gasto.dart';

/// Lo que ha pagado, lo que le corresponde y su saldo, en céntimos.
typedef SaldoMiembro = ({
  String usuarioId,
  int pagado,
  int asignado,
  int saldo,
});

/// Saldo de cada miembro: pagado menos asignado. Positivo, debe recibir;
/// negativo, debe aportar. Incluye a los miembros sin gastos, con cero.
/// Ordenado de quien más debe recibir a quien más debe aportar.
List<SaldoMiembro> calcularBalance(
  List<Gasto> gastos,
  Iterable<String> miembros,
) {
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
  final filas = [
    for (final id in pagado.keys)
      (
        usuarioId: id,
        pagado: pagado[id]!,
        asignado: asignado[id]!,
        saldo: pagado[id]! - asignado[id]!,
      ),
  ]..sort((a, b) => b.saldo.compareTo(a.saldo));
  // Cada gasto reparte exactamente su importe, así que los saldos se anulan.
  assert(filas.fold(0, (s, f) => s + f.saldo) == 0);
  return filas;
}

/// Texto del saldo para que se entienda sin depender del color.
String estadoSaldo(int saldo) => saldo > 0
    ? 'Debe recibir'
    : saldo < 0
    ? 'Debe aportar'
    : 'Al día';
