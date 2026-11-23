import 'package:flutter/material.dart';
import 'package:squadra/balance/balance.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/gastos/gasto.dart';
import 'package:squadra/gastos/reparto.dart';
import 'package:squadra/gastos/servicio_gastos.dart';
import 'package:squadra/tema/marco_club.dart';
import 'package:squadra/plantilla/carta_jugador.dart';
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
            cartas: {
              for (final (m, carta) in cartasDelEquipo(gastos, miembros))
                m.usuarioId: carta,
            },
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
    required this.cartas,
    required this.nombres,
    required this.total,
    required this.cantidad,
  });

  final String cuenta;
  final List<SaldoMiembro> filas;
  final Map<String, DatosCarta> cartas;
  final Map<String, String> nombres;
  final int total, cantidad;

  String _nombre(String id) =>
      (nombres[id] ?? 'Antiguo miembro') + (id == cuenta ? ' (tú)' : '');

  @override
  Widget build(BuildContext context) {
    final mio = filas.where((f) => f.usuarioId == cuenta).firstOrNull;
    final asignado = filas.fold(0, (s, f) => s + f.asignado);
    final suma = filas.fold(0, (s, f) => s + f.saldo);
    final pagos = liquidar(filas);
    // Un único momento animado: tu saldo cuenta hasta su valor y las cartas
    // van apareciendo una detrás de otra.
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duracionClub(context) == Duration.zero
          ? Duration.zero
          : const Duration(milliseconds: 1100),
      curve: Curves.easeOutCubic,
      builder: (context, avance, _) {
        final plantilla = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 18,
          children: [
            if (mio != null) _TuSaldo(fila: mio, avance: avance),
            const TituloHoja(
              'Saldo por persona',
              nota: 'Oro: debe recibir · Plata: al día · Bronce: debe aportar',
              tamano: 24,
            ),
            Wrap(
              spacing: 14,
              runSpacing: 18,
              children: [
                for (final (i, fila) in filas.indexed)
                  Opacity(
                    opacity: ((avance * (1 + filas.length * .1)) - i * .1)
                        .clamp(0.0, 1.0),
                    child: _CartaSaldo(
                      fila: fila,
                      nombre: _nombre(fila.usuarioId),
                      carta: cartas[fila.usuarioId],
                    ),
                  ),
              ],
            ),
          ],
        );
        final cuentas = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            TituloHoja(
              'Quién paga a quién',
              nota: pagos.isEmpty
                  ? 'Las cuentas están a cero.'
                  : pagos.length == 1
                  ? 'Con este pago las cuentas quedan a cero.'
                  : 'Con estos ${pagos.length} pagos las cuentas quedan a cero.',
              tamano: 24,
            ),
            for (final p in pagos)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: const BoxDecoration(
                  border: Border(bottom: BorderSide(color: TemaSquadra.borde)),
                ),
                child: Row(
                  spacing: 10,
                  children: [
                    Expanded(
                      child: Text(
                        '${_nombre(p.de)} → ${_nombre(p.a)}',
                        style: const TextStyle(fontSize: 15),
                      ),
                    ),
                    Text(
                      euros(p.importe),
                      style: TextStyle(
                        fontFamily: TemaSquadra.marcador,
                        fontWeight: FontWeight.w600,
                        fontSize: 24,
                        height: 1,
                        color: Theme.of(context).colorScheme.primary,
                        fontFeatures: TemaSquadra.cifras,
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 6),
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
        );
        return LayoutBuilder(
          builder: (context, limites) => limites.maxWidth >= 820
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 28,
                  children: [
                    Expanded(flex: 3, child: plantilla),
                    Expanded(flex: 2, child: cuentas),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 28,
                  children: [plantilla, cuentas],
                ),
        );
      },
    );
  }
}

class _TuSaldo extends StatelessWidget {
  const _TuSaldo({required this.fila, required this.avance});
  final SaldoMiembro fila;
  final double avance;

  @override
  Widget build(BuildContext context) {
    final visible = (fila.saldo.abs() * avance).round();
    final titular = switch (fila.saldo) {
      > 0 => 'Debes recibir ${euros(visible)}',
      < 0 => 'Debes aportar ${euros(visible)}',
      _ => 'Estás al día',
    };
    return Semantics(
      // Se anuncia el valor final, no la cuenta animada.
      label: '${estadoSaldo(fila.saldo)}: ${euros(fila.saldo.abs())}',
      excludeSemantics: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TituloHoja(
            'Tu saldo',
            nota:
                'Has pagado ${euros(fila.pagado)} y te corresponden '
                '${euros(fila.asignado)}.',
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              titular,
              style: TextStyle(
                fontFamily: TemaSquadra.marcador,
                fontWeight: FontWeight.w600,
                fontSize: 54,
                height: 1,
                color: fila.saldo < 0
                    ? TemaSquadra.negativo
                    : TemaSquadra.destacado,
                fontFeatures: TemaSquadra.cifras,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// La carta de un miembro con su estado y su saldo debajo.
class _CartaSaldo extends StatelessWidget {
  const _CartaSaldo({
    required this.fila,
    required this.nombre,
    required this.carta,
  });

  final SaldoMiembro fila;
  final String nombre;
  final DatosCarta? carta;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 132,
    child: Column(
      spacing: 4,
      children: [
        if (carta != null) CartaJugador(carta!, ancho: 120),
        Text(
          nombre,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              '${estadoSaldo(fila.saldo)} ',
              style: const TextStyle(fontSize: 12, color: TemaSquadra.tenue),
            ),
            Text(
              euros(fila.saldo, signo: true),
              style: TextStyle(
                fontFamily: TemaSquadra.marcador,
                fontWeight: FontWeight.w600,
                fontSize: 20,
                height: 1,
                color: fila.saldo < 0
                    ? TemaSquadra.negativo
                    : fila.saldo > 0
                    ? TemaSquadra.destacado
                    : TemaSquadra.tinta,
                fontFeatures: TemaSquadra.cifras,
              ),
            ),
          ],
        ),
      ],
    ),
  );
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
