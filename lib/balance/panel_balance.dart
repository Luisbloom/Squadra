import 'package:squadra/comun/fecha.dart';
import 'package:squadra/comun/identificador.dart';
import 'package:squadra/comun/lectura.dart';
import 'package:flutter/material.dart';
import 'package:squadra/balance/balance.dart';
import 'package:squadra/balance/cuotas.dart';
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
import 'package:squadra/temporadas/servicio_temporadas.dart';

class PanelBalance extends StatefulWidget {
  const PanelBalance({
    super.key,
    required this.cuenta,
    required this.temporada,
    required this.alCaducar,
    this.servicio,
    this.servicioEquipo,
    this.alActualizarFicha,
  });

  final String cuenta;
  final Temporada temporada;
  final ServicioGastos? servicio;
  final ServicioEquipo? servicioEquipo;
  final VoidCallback alCaducar;

  /// Si la temporada se archivó o cambió el cargo mientras se miraba.
  final VoidCallback? alActualizarFicha;

  @override
  State<PanelBalance> createState() => _PanelBalanceState();
}

class _PanelBalanceState extends State<PanelBalance> {
  late final _servicio = widget.servicio ?? GastosSupabase();
  late final _equipo = widget.servicioEquipo ?? EquipoSupabase();
  Future<_Datos>? _consulta;
  bool _ocupado = false;
  String? _aviso;

  Future<_Datos> _leer() async {
    final miembros = _equipo.miembros(widget.cuenta, widget.temporada.id)
      ..ignore();
    final transferencias = _servicio.transferencias(
      widget.cuenta,
      widget.temporada.id,
    )..ignore();
    final cuotas = _servicio.cuotas(widget.cuenta, widget.temporada.id)
      ..ignore();
    try {
      final gastos = await _servicio.listar(widget.cuenta, widget.temporada.id);
      return (gastos, await miembros, await transferencias, await cuotas);
    } catch (causa) {
      throw _interpretar(causa);
    }
  }

  ErrorCuenta _interpretar(Object causa) {
    final error = interpretarErrorGasto(causa);
    if (mounted && error is SesionCaducada) widget.alCaducar();
    return error;
  }

  /// Registra o deshace un pago y vuelve a leer el balance. Un solo envío a la
  /// vez; el id se crea antes de enviar, así que reintentar no duplica.
  Future<void> _cambiar(Future<void> Function() envio, String hecho) async {
    if (_ocupado) return;
    setState(() {
      _ocupado = true;
      _aviso = null;
    });
    try {
      await envio();
      if (!mounted) return;
      setState(() {
        _aviso = hecho;
        _consulta = null;
      });
    } catch (causa) {
      if (!mounted) return;
      final error = _interpretar(causa);
      if (error is TemporadaSoloLectura) widget.alActualizarFicha?.call();
      setState(() => _aviso = error.mensaje);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  void _marcarPagado(PagoPendiente pago) {
    final transferencia = (
      id: nuevoIdentificador(),
      de: pago.de,
      a: pago.a,
      importe: pago.importe,
      fecha: DateTime.now(),
    );
    _cambiar(
      () => _servicio.registrarTransferencia(
        widget.cuenta,
        widget.temporada.id,
        transferencia,
      ),
      'Pago de ${euros(pago.importe)} registrado.',
    );
  }

  void _deshacer(Transferencia t) => _cambiar(
    () => _servicio.deshacerTransferencia(
      widget.cuenta,
      widget.temporada.id,
      t.id,
    ),
    'Pago de ${euros(t.importe)} deshecho.',
  );

  Future<void> _nuevaCuota(List<MiembroEquipo> miembros) async {
    if (_ocupado) return;
    final creada = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      barrierDismissible: false,
      builder: (_) => FormularioCuota(
        cuenta: widget.cuenta,
        miembros: miembros,
        guardar: (id, concepto, usuarios, importe) async {
          try {
            await _servicio.crearCuota(
              widget.cuenta,
              widget.temporada.id,
              id: id,
              concepto: concepto,
              usuarios: usuarios,
              importe: importe,
            );
          } catch (causa) {
            final error = _interpretar(causa);
            if (error is TemporadaSoloLectura) widget.alActualizarFicha?.call();
            throw error;
          }
        },
      ),
    );
    if (creada == true && mounted) {
      setState(() {
        _aviso = 'Cuota creada.';
        _consulta = null;
      });
    }
  }

  void _marcarCuota(Cuota cuota, CargoCuota cargo, bool pagado) => _cambiar(
    () => _servicio.marcarCuota(
      widget.cuenta,
      widget.temporada.id,
      cuota.id,
      cargo.usuarioId,
      pagado: pagado,
    ),
    pagado
        ? '${cuota.concepto}: pago de ${euros(cargo.importe)} marcado.'
        : '${cuota.concepto}: pago desmarcado.',
  );

  Future<void> _eliminarCuota(Cuota cuota) async {
    final confirmado = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (context) => AlertDialog(
        title: const Text('¿Eliminar cuota?'),
        content: Text('Se borrará «${cuota.concepto}» para todos.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmado != true || !mounted) return;
    await _cambiar(
      () =>
          _servicio.eliminarCuota(widget.cuenta, widget.temporada.id, cuota.id),
      'Cuota eliminada.',
    );
  }

  @override
  Widget build(BuildContext context) => Lectura<_Datos>(
    clave: ('balance', widget.cuenta, widget.temporada.id),
    futuro: _consulta ??= _leer(),
    cargando: const LinearProgressIndicator(
      semanticsLabel: 'Calculando el balance',
    ),
    error: (error) => ErrorLecturaTemporada(
      error is ErrorCuenta ? error.mensaje : '$error',
      reintentar: () => setState(() => _consulta = null),
    ),
    datos: (datos) {
      final (gastos, miembros, transferencias, cuotas) = datos;
      final nombres = {for (final m in miembros) m.usuarioId: m.nombre};
      // En una temporada archivada las cuentas se miran, no se tocan.
      final activo = !widget.temporada.archivada && !_ocupado;
      final responsable = widget.temporada.esResponsable;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 28,
        children: [
          if (_aviso != null) Semantics(liveRegion: true, child: Text(_aviso!)),
          if (responsable || cuotas.isNotEmpty)
            BloqueCuotas(
              cuenta: widget.cuenta,
              cuotas: cuotas,
              miembros: miembros,
              esResponsable: responsable,
              alNueva: activo ? () => _nuevaCuota(miembros) : null,
              alMarcar: activo ? _marcarCuota : null,
              alEliminar: activo ? _eliminarCuota : null,
            ),
          _Balance(
            cuenta: widget.cuenta,
            filas: calcularBalance(gastos, nombres.keys, transferencias),
            cartas: {
              for (final (m, carta) in cartasDelEquipo(
                gastos,
                miembros,
                transferencias,
              ))
                m.usuarioId: carta,
            },
            transferencias: transferencias,
            alMarcar: activo ? _marcarPagado : null,
            alDeshacer: activo ? _deshacer : null,
            nombres: nombres,
            total: gastos.fold(0, (s, g) => s + g.importe),
            cantidad: gastos.length,
          ),
        ],
      );
    },
  );
}

typedef _Datos = (
  List<Gasto>,
  List<MiembroEquipo>,
  List<Transferencia>,
  List<Cuota>,
);

class _Balance extends StatelessWidget {
  const _Balance({
    required this.cuenta,
    required this.filas,
    required this.transferencias,
    required this.alMarcar,
    required this.alDeshacer,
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
  final List<Transferencia> transferencias;
  final ValueChanged<PagoPendiente>? alMarcar;
  final ValueChanged<Transferencia>? alDeshacer;

  /// Solo quien paga o quien cobra marca o deshace un pago.
  bool _esParte(String de, String a) => cuenta == de || cuenta == a;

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
            for (final p in pagos)
              if (_esParte(p.de, p.a))
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.tonal(
                    onPressed: alMarcar == null ? null : () => alMarcar!(p),
                    child: Text(
                      p.de == cuenta
                          ? 'He pagado ${euros(p.importe)} a ${_nombre(p.a)}'
                          : 'He cobrado ${euros(p.importe)} de ${_nombre(p.de)}',
                    ),
                  ),
                ),
            if (transferencias.isNotEmpty) ...[
              const SizedBox(height: 6),
              const TituloHoja(
                'Pagos hechos',
                nota: 'Ya descontados de los saldos.',
                tamano: 20,
              ),
              for (final t in transferencias.reversed)
                Row(
                  spacing: 10,
                  children: [
                    Expanded(
                      child: Text(
                        '${_nombre(t.de)} → ${_nombre(t.a)} · '
                        '${euros(t.importe)} · ${fechaCorta(t.fecha)}',
                        style: const TextStyle(color: TemaSquadra.tenue),
                      ),
                    ),
                    if (_esParte(t.de, t.a))
                      TextButton(
                        onPressed: alDeshacer == null
                            ? null
                            : () => alDeshacer!(t),
                        child: Text(
                          'Deshacer',
                          semanticsLabel:
                              'Deshacer el pago de ${euros(t.importe)} de '
                              '${_nombre(t.de)} a ${_nombre(t.a)}',
                        ),
                      ),
                  ],
                ),
            ],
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
            nota: switch (fila.saldo - (fila.pagado - fila.asignado)) {
              0 =>
                'Has pagado ${euros(fila.pagado)} y te corresponden '
                    '${euros(fila.asignado)}.',
              final liquidado =>
                'Has pagado ${euros(fila.pagado)}, te corresponden '
                    '${euros(fila.asignado)} y has '
                    '${liquidado > 0 ? 'transferido' : 'cobrado'} '
                    '${euros(liquidado.abs())}.',
            },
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
