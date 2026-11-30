import 'package:flutter/material.dart';
import 'package:squadra/comun/fecha.dart';
import 'package:squadra/gastos/gasto.dart';
import 'package:squadra/gastos/reparto.dart';
import 'package:squadra/tema/marco_club.dart';
import 'package:squadra/tema/tema_squadra.dart';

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

/// Reservas de tarjeta del titular que aún esperan el resultado de Stripe.
class TarjetasPendientes extends StatelessWidget {
  const TarjetasPendientes({
    super.key,
    required this.cuenta,
    required this.pagos,
    required this.concepto,
    required this.alRetomar,
  });
  final String cuenta;
  final List<Pago> pagos;
  final String Function(String cuota) concepto;
  final ValueChanged<Pago>? alRetomar;

  @override
  Widget build(BuildContext context) {
    final pendientes = pagos.where(
      (p) =>
          p.de == cuenta &&
          p.cuota != null &&
          p.metodo == MetodoPago.tarjeta &&
          p.estado == EstadoPago.pendiente,
    );
    if (pendientes.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final pago in pendientes)
          _Fila(
            titulo: '${concepto(pago.cuota!)} · ${euros(pago.importe)}',
            nota: 'Pendiente de confirmación de Stripe.',
            acciones: [
              OutlinedButton(
                onPressed: alRetomar == null ? null : () => alRetomar!(pago),
                child: const Text('Retomar pago con tarjeta'),
              ),
            ],
          ),
      ],
    );
  }
}

/// Historial de pagos visibles, del más reciente al más antiguo.
class BloqueMovimientos extends StatelessWidget {
  const BloqueMovimientos({
    super.key,
    required this.pagos,
    required this.nombre,
    required this.concepto,
  });

  final List<Pago> pagos;
  final String Function(String usuario) nombre;
  final String Function(String cuota) concepto;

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
                '${nombre(p.de)} · ${p.cuota == null ? 'Pago histórico' : concepto(p.cuota!)}',
            nota:
                '${p.metodo.etiqueta} · ${fechaCorta(p.fecha)} · '
                '${p.estado.etiqueta}',
            importe: p.importe,
            tachado:
                p.estado != EstadoPago.confirmado &&
                p.estado != EstadoPago.pendiente,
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
