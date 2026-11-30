import 'package:flutter/material.dart';
import 'package:squadra/balance/balance.dart';
import 'package:squadra/gastos/gasto.dart';
import 'package:squadra/gastos/reparto.dart';
import 'package:squadra/tema/marco_club.dart';
import 'package:squadra/tema/tema_squadra.dart';

/// Lo primero que se ve en Tesorería: qué te toca a ti, en una frase y con
/// el botón para resolverlo. Lo que debes por los gastos y aún no se ha
/// pedido como cobro se cuenta aparte para no sumarlo dos veces.
class LoTuyo extends StatelessWidget {
  const LoTuyo({
    super.key,
    required this.cuenta,
    required this.cuotas,
    required this.pagos,
    required this.saldo,
    required this.alPagar,
    this.caja,
    this.debajo,
  });

  final String cuenta;
  final List<Cuota> cuotas;
  final List<Pago> pagos;

  /// Tu saldo de gastos (ya con lo pagado al equipo y lo devuelto).
  final int saldo;
  final void Function(Cuota, CargoCuota)? alPagar;

  /// Solo el responsable: el dinero del equipo en una línea.
  final EstadoCaja? caja;

  /// Lo que espera a que hagas algo («Por confirmar»).
  final Widget? debajo;

  @override
  Widget build(BuildContext context) {
    final porPagar = [
      for (final c in cuotas)
        for (final cargo in c.cargos)
          if (cargo.usuarioId == cuenta &&
              pagoDelCargo(pagos, c.id, cuenta) == null)
            (c, cargo),
    ];
    final pedido = cuotas
        .where((c) => c.deSaldo)
        .expand(
          (c) => c.cargos.where(
            (cargo) =>
                cargo.usuarioId == cuenta &&
                pagoDelCargo(pagos, c.id, cuenta)?.estado !=
                    EstadoPago.confirmado,
          ),
        )
        .fold(0, (suma, cargo) => suma + cargo.importe);
    final sinPedir = saldo < 0 ? (-saldo - pedido).clamp(0, -saldo) : 0;
    final total = porPagar.fold(0, (suma, p) => suma + p.$2.importe);
    final (titular, color) = total > 0
        ? ('Tienes que pagar ${euros(total)}', TemaSquadra.negativo)
        : saldo > 0
        ? ('Saldo de gastos a tu favor: ${euros(saldo)}', TemaSquadra.destacado)
        : sinPedir > 0
        ? ('Sin cobros pendientes de pago', TemaSquadra.tinta)
        : ('Estás al día', TemaSquadra.destacado);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: TemaSquadra.superficie,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: TemaSquadra.borde),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Semantics(
            header: true,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                titular,
                style: TextStyle(
                  fontFamily: TemaSquadra.marcador,
                  fontWeight: FontWeight.w600,
                  fontSize: 40,
                  height: 1,
                  color: color,
                  fontFeatures: TemaSquadra.cifras,
                ),
              ),
            ),
          ),
          for (final (c, cargo) in porPagar)
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 6,
              children: [
                Text(
                  c.fechaLimite == null
                      ? c.concepto
                      : '${c.concepto} · antes del '
                            '${c.fechaLimite!.day}/${c.fechaLimite!.month}',
                  style: TextStyle(
                    color: cuotaVencida(c, null, DateTime.now())
                        ? TemaSquadra.negativo
                        : TemaSquadra.tinta,
                  ),
                ),
                Text(
                  euros(cargo.importe),
                  style: const TextStyle(fontFeatures: TemaSquadra.cifras),
                ),
                FilledButton(
                  onPressed: alPagar == null ? null : () => alPagar!(c, cargo),
                  child: const Text('Pagar con tarjeta'),
                ),
              ],
            ),
          if (sinPedir > 0)
            Text(
              'Quedan ${euros(sinPedir)} de gastos compartidos por convertir en cobro.',
              style: const TextStyle(color: TemaSquadra.tenue),
            ),
          if (caja case final caja?)
            Text(
              'Caja del equipo: ${euros(caja.ingresos - caja.salidas)} · '
              'por cobrar ${euros(caja.porCobrar)}',
              style: const TextStyle(color: TemaSquadra.tenue),
            ),
          ?debajo,
        ],
      ),
    );
  }
}

/// El balance de los gastos que pide el enunciado, en una lista corta: cada
/// miembro con su saldo y su etiqueta, y debajo lo que pagó y lo que le
/// corresponde. La caja sale solo si guarda o debe dinero de los saldos.
class TablaSaldos extends StatelessWidget {
  const TablaSaldos({
    super.key,
    required this.cuenta,
    required this.filas,
    required this.nombres,
    required this.total,
  });

  final String cuenta;
  final List<SaldoMiembro> filas;
  final Map<String, String> nombres;

  /// Gasto total registrado, en céntimos.
  final int total;

  @override
  Widget build(BuildContext context) {
    final suma = filas.fold(0, (s, f) => s + f.saldo);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TituloHoja(
          'Saldos de los gastos',
          nota:
              'Gastado: ${euros(total)} · '
              '${suma == 0 ? 'cuadra al céntimo' : 'no cuadra'}',
          tamano: 24,
        ),
        const SizedBox(height: 8),
        for (final f in filas)
          if (f.usuarioId != idCaja || f.saldo != 0)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 8),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: TemaSquadra.borde)),
              ),
              child: Row(
                spacing: 10,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          (nombres[f.usuarioId] ?? 'Antiguo miembro') +
                              (f.usuarioId == cuenta ? ' (tú)' : ''),
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        if (f.usuarioId != idCaja)
                          Text(
                            'Pagó ${euros(f.pagado)} · le corresponden '
                            '${euros(f.asignado)}',
                            style: const TextStyle(
                              fontSize: 13,
                              color: TemaSquadra.tenue,
                            ),
                          ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        euros(f.saldo, signo: true),
                        style: TextStyle(
                          fontFamily: TemaSquadra.marcador,
                          fontWeight: FontWeight.w600,
                          fontSize: 22,
                          height: 1,
                          color: f.saldo < 0
                              ? TemaSquadra.negativo
                              : f.saldo > 0
                              ? TemaSquadra.destacado
                              : TemaSquadra.tinta,
                          fontFeatures: TemaSquadra.cifras,
                        ),
                      ),
                      Text(
                        estadoSaldo(f.saldo),
                        style: const TextStyle(
                          fontSize: 12,
                          color: TemaSquadra.tenue,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
      ],
    );
  }
}
