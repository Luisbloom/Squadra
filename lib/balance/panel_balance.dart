import 'dart:math';

import 'package:flutter/material.dart';
import 'package:squadra/balance/balance.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/gastos/gasto.dart';
import 'package:squadra/gastos/reparto.dart';
import 'package:squadra/gastos/servicio_gastos.dart';
import 'package:squadra/tema/marco_club.dart';
import 'package:squadra/tema/pista.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/marco_temporadas.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';

class PanelBalance extends StatefulWidget {
  const PanelBalance({
    super.key,
    required this.cuenta,
    required this.temporada,
    required this.alCaducar,
    this.servicio,
    this.servicioEquipo,
  });

  final String cuenta;
  final Temporada temporada;
  final ServicioGastos? servicio;
  final ServicioEquipo? servicioEquipo;
  final VoidCallback alCaducar;

  @override
  State<PanelBalance> createState() => _PanelBalanceState();
}

class _PanelBalanceState extends State<PanelBalance> {
  late final _servicio = widget.servicio ?? GastosSupabase();
  late final _equipo = widget.servicioEquipo ?? EquipoSupabase();
  Future<(List<Gasto>, List<MiembroEquipo>)>? _consulta;

  Future<(List<Gasto>, List<MiembroEquipo>)> _leer() async {
    final miembros = _equipo.miembros(widget.cuenta, widget.temporada.id)
      ..ignore();
    try {
      final gastos = await _servicio.listar(widget.cuenta, widget.temporada.id);
      return (gastos, await miembros);
    } catch (causa) {
      final error = interpretarErrorGasto(causa);
      if (mounted && error is SesionCaducada) widget.alCaducar();
      throw error;
    }
  }

  @override
  Widget build(BuildContext context) =>
      FutureBuilder<(List<Gasto>, List<MiembroEquipo>)>(
        future: _consulta ??= _leer(),
        builder: (context, respuesta) {
          if (respuesta.connectionState != ConnectionState.done) {
            return const LinearProgressIndicator(
              semanticsLabel: 'Calculando el balance',
            );
          }
          if (respuesta.hasError) {
            final error = respuesta.error;
            return ErrorLecturaTemporada(
              error is ErrorCuenta ? error.mensaje : '$error',
              reintentar: () => setState(() => _consulta = null),
            );
          }
          final (gastos, miembros) = respuesta.requireData;
          final nombres = {for (final m in miembros) m.usuarioId: m.nombre};
          return _Balance(
            cuenta: widget.cuenta,
            filas: calcularBalance(gastos, nombres.keys),
            nombres: nombres,
            total: gastos.fold(0, (s, g) => s + g.importe),
            cantidad: gastos.length,
          );
        },
      );
}

class _Balance extends StatelessWidget {
  const _Balance({
    required this.cuenta,
    required this.filas,
    required this.nombres,
    required this.total,
    required this.cantidad,
  });

  final String cuenta;
  final List<SaldoMiembro> filas;
  final Map<String, String> nombres;
  final int total, cantidad;

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    final mio = filas.where((f) => f.usuarioId == cuenta).firstOrNull;
    final maximo = filas.fold(1, (m, f) => max(m, f.saldo.abs()));
    final asignado = filas.fold(0, (s, f) => s + f.asignado);
    final suma = filas.fold(0, (s, f) => s + f.saldo);
    // Un único momento animado: las barras salen de la línea de medio campo
    // y las cifras cuentan hasta su valor.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duracionClub(context) == Duration.zero
          ? Duration.zero
          : const Duration(milliseconds: 1100),
      curve: Curves.easeOutCubic,
      builder: (context, avance, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 20,
        children: [
          if (mio != null) _TuSaldo(fila: mio, avance: avance),
          Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Semantics(
                    header: true,
                    child: Text(
                      'Saldo por persona',
                      style: textos.headlineSmall,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Expanded(
                        child: Text('Debe aportar', style: textos.bodySmall),
                      ),
                      Text('Debe recibir', style: textos.bodySmall),
                    ],
                  ),
                  for (final (i, fila) in filas.indexed)
                    _FilaSaldo(
                      fila: fila,
                      nombre:
                          (nombres[fila.usuarioId] ?? 'Antiguo miembro') +
                          (fila.usuarioId == cuenta ? ' (tú)' : ''),
                      proporcion: fila.saldo.abs() / maximo,
                      // Cada fila arranca un poco después que la anterior.
                      avance: ((avance * (1 + filas.length * .08)) - i * .08)
                          .clamp(0.0, 1.0),
                      ultima: i == filas.length - 1,
                    ),
                ],
              ),
            ),
          ),
          Wrap(
            spacing: 32,
            runSpacing: 12,
            children: [
              _Cifra('Gastado', euros(total), '$cantidad gastos'),
              _Cifra('Repartido', euros(asignado), 'entre los miembros'),
              _Cifra(
                'Suma de saldos',
                euros(suma),
                suma == 0 ? 'cuadra al céntimo' : 'no cuadra',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _TuSaldo extends StatelessWidget {
  const _TuSaldo({required this.fila, required this.avance});
  final SaldoMiembro fila;
  final double avance;

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    final visible = (fila.saldo.abs() * avance).round();
    final titular = switch (fila.saldo) {
      > 0 => 'Debes recibir ${euros(visible)}',
      < 0 => 'Debes aportar ${euros(visible)}',
      _ => 'Estás al día',
    };
    return FondoPista(
      radio: 14,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 20, 22, 22),
        child: Semantics(
          // Se anuncia el valor final, no la cuenta animada.
          label: '${estadoSaldo(fila.saldo)}: ${euros(fila.saldo.abs())}',
          excludeSemantics: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              Text(
                'Tu saldo',
                style: textos.titleSmall?.copyWith(
                  color: TemaSquadra.linea.withValues(alpha: .85),
                ),
              ),
              Text(
                titular,
                style: textos.displaySmall?.copyWith(
                  color: TemaSquadra.linea,
                  fontFeatures: TemaSquadra.cifras,
                ),
              ),
              Text(
                'Has pagado ${euros(fila.pagado)} y te corresponden '
                '${euros(fila.asignado)}.',
                style: textos.bodyLarge?.copyWith(
                  color: TemaSquadra.linea.withValues(alpha: .9),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilaSaldo extends StatelessWidget {
  const _FilaSaldo({
    required this.fila,
    required this.nombre,
    required this.proporcion,
    required this.avance,
    required this.ultima,
  });

  final SaldoMiembro fila;
  final String nombre;
  final double proporcion, avance;
  final bool ultima;

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    final recibe = fila.saldo > 0;
    final color = recibe ? TemaSquadra.destacado : TemaSquadra.acento;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        border: ultima
            ? null
            : const Border(bottom: BorderSide(color: TemaSquadra.regla)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(child: Text(nombre, style: textos.titleMedium)),
              Text('${estadoSaldo(fila.saldo)} ', style: textos.bodySmall),
              Text(
                euros(fila.saldo, signo: true),
                style: textos.titleMedium?.copyWith(
                  fontFamily: TemaSquadra.titular,
                  fontSize: 20,
                  fontWeight: FontWeight.w400,
                  fontFeatures: TemaSquadra.cifras,
                ),
              ),
            ],
          ),
          ExcludeSemantics(
            child: SizedBox(
              height: 14,
              child: LayoutBuilder(
                builder: (context, limites) {
                  final mitad = limites.maxWidth / 2;
                  final largo = mitad * proporcion * avance;
                  return Stack(
                    children: [
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 6,
                        child: Container(height: 2, color: TemaSquadra.regla),
                      ),
                      Positioned(
                        left: recibe ? mitad : mitad - largo,
                        top: 1,
                        width: largo,
                        height: 12,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: recibe
                                  ? Alignment.centerLeft
                                  : Alignment.centerRight,
                              end: recibe
                                  ? Alignment.centerRight
                                  : Alignment.centerLeft,
                              colors: [color.withValues(alpha: .55), color],
                            ),
                            borderRadius: BorderRadius.horizontal(
                              left: Radius.circular(recibe ? 0 : 6),
                              right: Radius.circular(recibe ? 6 : 0),
                            ),
                          ),
                        ),
                      ),
                      // La línea de medio campo.
                      Positioned(
                        left: mitad - 1,
                        top: 0,
                        bottom: 0,
                        width: 2,
                        child: const ColoredBox(color: TemaSquadra.tinta),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          Text(
            'Pagó ${euros(fila.pagado)} · le corresponden ${euros(fila.asignado)}',
            style: textos.bodySmall?.copyWith(fontFeatures: TemaSquadra.cifras),
          ),
        ],
      ),
    );
  }
}

class _Cifra extends StatelessWidget {
  const _Cifra(this.etiqueta, this.valor, this.nota);
  final String etiqueta, valor, nota;

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(etiqueta, style: textos.bodySmall),
        Text(
          valor,
          style: textos.headlineSmall?.copyWith(
            fontFeatures: TemaSquadra.cifras,
          ),
        ),
        Text(nota, style: textos.bodySmall),
      ],
    );
  }
}
