import 'package:flutter/material.dart';
import 'package:squadra/balance/balance.dart';
import 'package:squadra/comun/fecha.dart';
import 'package:squadra/gastos/gasto.dart';
import 'package:squadra/gastos/reparto.dart';
import 'package:squadra/tema/marco_club.dart';
import 'package:squadra/tema/tema_squadra.dart';

/// Pregunta cómo se ha pagado. [conTarjeta] añade «Tarjeta», que no se
/// declara: abre el pago de Stripe.
Future<MetodoPago?> elegirMetodo(
  BuildContext context, {
  required String titulo,
  required String explicacion,
  bool conTarjeta = false,
}) => showDialog<MetodoPago>(
  context: context,
  useRootNavigator: false,
  builder: (context) => SimpleDialog(
    title: Text(titulo),
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
        child: Text(explicacion),
      ),
      for (final metodo in MetodoPago.values)
        if (metodo != MetodoPago.tarjeta || conTarjeta)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, metodo),
            child: Row(
              spacing: 12,
              children: [
                Icon(switch (metodo) {
                  MetodoPago.bizum => Icons.phone_iphone,
                  MetodoPago.efectivo => Icons.payments_outlined,
                  MetodoPago.transferencia => Icons.account_balance_outlined,
                  MetodoPago.tarjeta => Icons.credit_card,
                }),
                Flexible(
                  child: Text(
                    metodo == MetodoPago.tarjeta
                        ? 'Tarjeta (ahora, con Stripe)'
                        : metodo.etiqueta,
                  ),
                ),
              ],
            ),
          ),
      SimpleDialogOption(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
    ],
  ),
);

/// Pide confirmación antes de una acción que no se deshace sola.
Future<bool> confirmar(
  BuildContext context, {
  required String titulo,
  required String texto,
  required String accion,
}) async =>
    await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (context) => AlertDialog(
        title: Text(titulo),
        content: Text(texto),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Volver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(accion),
          ),
        ],
      ),
    ) ==
    true;

/// Los pagos que esperan a alguien: los que te toca confirmar (te los han
/// pagado a ti o, si eres el responsable, a la caja) y los tuyos que esperan.
class BloquePorConfirmar extends StatelessWidget {
  const BloquePorConfirmar({
    super.key,
    required this.cuenta,
    required this.esResponsable,
    required this.pagos,
    required this.nombre,
    required this.concepto,
    required this.alResolver,
  });

  final String cuenta;
  final bool esResponsable;
  final List<Pago> pagos;
  final String Function(String usuario) nombre;

  /// El concepto de la cuota de un pago a la caja.
  final String Function(String cuota) concepto;

  /// Null cuando no se puede cambiar nada.
  final void Function(Pago, String accion)? alResolver;

  bool _meToca(Pago p) =>
      p.a == cuenta || (p.a == null && esResponsable && p.de != cuenta);

  @override
  Widget build(BuildContext context) {
    final pendientes = pagos.where((p) => p.estado == EstadoPago.pendiente);
    final aMi = [
      for (final p in pendientes)
        if (_meToca(p) && p.metodo != MetodoPago.tarjeta) p,
    ];
    final mios = [
      for (final p in pendientes)
        if (p.registradoPor == cuenta && !_meToca(p)) p,
    ];
    if (aMi.isEmpty && mios.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        const TituloHoja(
          'Por confirmar',
          nota: 'Un pago no cuenta hasta que lo confirma quien lo recibe.',
          tamano: 24,
        ),
        for (final p in aMi)
          _Fila(
            titulo:
                '${nombre(p.de)} dice que ha pagado ${euros(p.importe)}'
                '${p.a == null ? ' de «${concepto(p.cuota!)}»' : ''}',
            nota: '${p.metodo.etiqueta} · ${fechaCorta(p.fecha)}',
            acciones: [
              TextButton(
                onPressed: alResolver == null
                    ? null
                    : () => alResolver!(p, 'rechazar'),
                child: const Text('No lo he recibido'),
              ),
              FilledButton(
                onPressed: alResolver == null
                    ? null
                    : () => alResolver!(p, 'confirmar'),
                child: const Text('Confirmar'),
              ),
            ],
          ),
        for (final p in mios)
          _Fila(
            titulo: p.metodo == MetodoPago.tarjeta
                ? 'Pago con tarjeta de ${euros(p.importe)} en curso'
                : 'Has pagado ${euros(p.importe)} a '
                      '${p.a == null ? 'la caja' : nombre(p.a!)}',
            nota: p.metodo == MetodoPago.tarjeta
                ? 'Se apunta solo en cuanto Stripe confirma el cobro.'
                : 'Falta que ${p.a == null ? 'el responsable' : nombre(p.a!)} '
                      'lo confirme.',
            acciones: [
              if (p.metodo != MetodoPago.tarjeta)
                TextButton(
                  onPressed: alResolver == null
                      ? null
                      : () => alResolver!(p, 'cancelar'),
                  child: const Text('Cancelar'),
                ),
            ],
          ),
      ],
    );
  }
}

/// «Quién paga a quién»: los pagos que faltan entre compañeros para dejar los
/// saldos a cero. Solo quien paga o quien cobra ve los botones.
class BloqueLiquidacion extends StatelessWidget {
  const BloqueLiquidacion({
    super.key,
    required this.cuenta,
    required this.propuestos,
    required this.nombre,
    required this.alPagar,
  });

  final String cuenta;
  final List<PagoPropuesto> propuestos;
  final String Function(String usuario) nombre;

  /// Null cuando no se puede cambiar nada.
  final ValueChanged<PagoPropuesto>? alPagar;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      const TituloHoja(
        'Quién paga a quién',
        nota: 'Los menos pagos posibles para dejar a todos al día.',
        tamano: 24,
      ),
      if (propuestos.isEmpty)
        const Text('Nadie debe nada a nadie. Todos al día.'),
      for (final p in propuestos)
        _Fila(
          titulo: '${nombre(p.de)} → ${nombre(p.a)}',
          importe: p.importe,
          acciones: [
            if (p.de == cuenta)
              FilledButton(
                onPressed: alPagar == null ? null : () => alPagar!(p),
                child: const Text('Pagar'),
              )
            else if (p.a == cuenta)
              OutlinedButton(
                onPressed: alPagar == null ? null : () => alPagar!(p),
                child: const Text('Me lo ha dado'),
              ),
          ],
        ),
    ],
  );
}

/// Historial: todos los pagos visibles, del más reciente al más antiguo. Nada
/// se borra; quien recibió un pago confirmado puede anularlo.
class BloqueMovimientos extends StatelessWidget {
  const BloqueMovimientos({
    super.key,
    required this.cuenta,
    required this.esResponsable,
    required this.pagos,
    required this.nombre,
    required this.concepto,
    required this.alAnular,
  });

  final String cuenta;
  final bool esResponsable;
  final List<Pago> pagos;
  final String Function(String usuario) nombre;
  final String Function(String cuota) concepto;
  final ValueChanged<Pago>? alAnular;

  @override
  Widget build(BuildContext context) {
    if (pagos.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        const TituloHoja('Movimientos', tamano: 24),
        for (final p in pagos.reversed)
          _Fila(
            titulo:
                '${nombre(p.de)} → '
                '${p.a == null ? 'Caja (${concepto(p.cuota!)})' : nombre(p.a!)}',
            nota:
                '${p.metodo.etiqueta} · ${fechaCorta(p.fecha)} · '
                '${p.estado.etiqueta}',
            importe: p.importe,
            tachado:
                p.estado != EstadoPago.confirmado &&
                p.estado != EstadoPago.pendiente,
            acciones: [
              if (p.estado == EstadoPago.confirmado &&
                  p.metodo != MetodoPago.tarjeta &&
                  (p.a == cuenta || (p.a == null && esResponsable)))
                TextButton(
                  onPressed: alAnular == null ? null : () => alAnular!(p),
                  child: const Text('Anular'),
                ),
            ],
          ),
      ],
    );
  }
}

class _Fila extends StatelessWidget {
  const _Fila({
    required this.titulo,
    this.nota,
    this.importe,
    this.tachado = false,
    this.acciones = const [],
  });

  final String titulo;
  final String? nota;
  final int? importe;
  final bool tachado;
  final List<Widget> acciones;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.only(bottom: 8),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: TemaSquadra.borde)),
    ),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 12,
      runSpacing: 6,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 200),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                titulo,
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  decoration: tachado ? TextDecoration.lineThrough : null,
                ),
              ),
              if (nota != null)
                Text(nota!, style: const TextStyle(color: TemaSquadra.tenue)),
            ],
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (importe != null)
              Text(
                euros(importe!),
                style: TextStyle(
                  fontFamily: TemaSquadra.marcador,
                  fontWeight: FontWeight.w600,
                  fontSize: 22,
                  color: tachado ? TemaSquadra.tenue : TemaSquadra.tinta,
                  fontFeatures: TemaSquadra.cifras,
                ),
              ),
            ...acciones,
          ],
        ),
      ],
    ),
  );
}
