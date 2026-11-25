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
    this.salidas = const [],
    this.alResponder,
  });

  final String cuenta;
  final bool esResponsable;
  final List<Pago> pagos;

  /// Las devoluciones que te ha hecho el equipo y aún no has confirmado.
  final List<SalidaCaja> salidas;
  final void Function(SalidaCaja, bool recibida)? alResponder;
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
    final devoluciones = [
      for (final s in salidas)
        if (s.beneficiario == cuenta && !s.confirmada && !s.anulada) s,
    ];
    if (aMi.isEmpty && mios.isEmpty && devoluciones.isEmpty) {
      return const SizedBox.shrink();
    }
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
        for (final s in devoluciones)
          _Fila(
            titulo: 'El equipo dice que te ha devuelto ${euros(s.importe)}',
            nota: fechaCorta(s.fecha),
            acciones: [
              TextButton(
                onPressed: alResponder == null
                    ? null
                    : () => alResponder!(s, false),
                child: const Text('No lo he recibido'),
              ),
              FilledButton(
                onPressed: alResponder == null
                    ? null
                    : () => alResponder!(s, true),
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

/// Los saldos de los gastos se arreglan con el equipo, nunca entre
/// compañeros: quien debe lo paga al equipo cuando el responsable lo pide como
/// cobro, y el equipo devuelve a quien le deben. El responsable ve a todos y
/// tiene los botones; cada jugador, solo lo suyo.
class BloqueSaldos extends StatelessWidget {
  const BloqueSaldos({
    super.key,
    required this.cuenta,
    required this.esResponsable,
    required this.saldos,
    required this.salidas,
    required this.nombre,
    required this.alCobrar,
    required this.alDevolver,
  });

  final String cuenta;
  final bool esResponsable;

  /// Saldo de cada miembro (sin la caja), ya con lo pagado y lo devuelto.
  final List<SaldoMiembro> saldos;
  final List<SalidaCaja> salidas;
  final String Function(String usuario) nombre;

  /// Null cuando no se puede cambiar nada.
  final VoidCallback? alCobrar;
  final void Function(String usuario, int importe)? alDevolver;

  /// Devoluciones dadas que el miembro aún no ha confirmado.
  int _enCamino(String usuario) => [
    for (final s in salidas)
      if (s.beneficiario == usuario && !s.confirmada && !s.anulada) s.importe,
  ].fold(0, (a, b) => a + b);

  @override
  Widget build(BuildContext context) {
    final deben = [
      for (final f in saldos)
        if (f.saldo < 0) f,
    ];
    final reciben = [
      for (final f in saldos)
        if (f.saldo > 0) f,
    ];
    if (!esResponsable) {
      final mio = saldos.where((f) => f.usuarioId == cuenta).firstOrNull;
      if (mio == null || mio.saldo == 0) return const SizedBox.shrink();
      final enCamino = _enCamino(cuenta);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 6,
        children: [
          const TituloHoja('Tu saldo con el equipo', tamano: 24),
          Text(
            mio.saldo < 0
                ? 'Debes ${euros(-mio.saldo)} por los gastos. Se paga al '
                      'equipo: te saldrá en tus cobros cuando el responsable '
                      'lo pida.'
                : enCamino > 0
                ? 'El equipo te ha devuelto ${euros(enCamino)}: confírmalo en '
                      '«Por confirmar».'
                : 'El equipo te devolverá ${euros(mio.saldo)}.',
          ),
        ],
      );
    }
    if (deben.isEmpty && reciben.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        const TituloHoja(
          'Saldos de los gastos',
          nota:
              'Nadie se paga entre sí: quien debe paga al equipo y el '
              'equipo devuelve a quien le deben.',
          tamano: 24,
        ),
        if (deben.isNotEmpty) ...[
          for (final f in deben)
            _Fila(
              titulo: '${nombre(f.usuarioId)} debe al equipo',
              importe: -f.saldo,
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: alCobrar,
              icon: const Icon(Icons.request_quote_outlined),
              label: const Text('Cobrar saldos'),
            ),
          ),
        ],
        for (final f in reciben)
          if (_enCamino(f.usuarioId) case final enCamino)
            _Fila(
              titulo: 'El equipo debe a ${nombre(f.usuarioId)}',
              nota: enCamino == 0
                  ? null
                  : '${euros(enCamino)} devueltos, falta que lo confirme',
              importe: f.saldo,
              acciones: [
                if (f.saldo - enCamino > 0)
                  OutlinedButton(
                    onPressed: alDevolver == null
                        ? null
                        : () => alDevolver!(f.usuarioId, f.saldo - enCamino),
                    child: const Text('Devolver'),
                  ),
              ],
            ),
      ],
    );
  }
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
