import 'package:squadra/comun/lectura.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:squadra/comun/avisos.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:squadra/balance/balance.dart';
import 'package:squadra/balance/caja.dart';
import 'package:squadra/balance/cuotas.dart';
import 'package:squadra/balance/pagos.dart';
import 'package:squadra/comun/identificador.dart';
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
    this.avisar,
  });

  final String cuenta;
  final Temporada temporada;
  final ServicioGastos? servicio;
  final ServicioEquipo? servicioEquipo;
  final VoidCallback alCaducar;

  /// Si la temporada se archivó o cambió el cargo mientras se miraba.
  final VoidCallback? alActualizarFicha;

  /// Envía los avisos por correo. Null: [avisarPorCorreo].
  final Future<void> Function(String tipo, String id)? avisar;

  @override
  State<PanelBalance> createState() => _PanelBalanceState();
}

class _PanelBalanceState extends State<PanelBalance> {
  late final _servicio = widget.servicio ?? GastosSupabase();
  late final _equipo = widget.servicioEquipo ?? EquipoSupabase();
  Future<_Datos>? _consulta;
  bool _ocupado = false;
  String? _aviso;
  late final _vuelta = AppLifecycleListener(
    onResume: () {
      if (mounted && !_ocupado) setState(() => _consulta = null);
    },
  );

  /// Por defecto, el correo real; en las pruebas no se manda nada.
  void _avisar(String tipo, String id) =>
      unawaited((widget.avisar ?? avisarPorCorreo)(tipo, id));

  StreamSubscription<void>? _enDirecto;

  @override
  void initState() {
    super.initState();
    _vuelta;
    try {
      _enDirecto = _servicio.cambios(widget.cuenta, widget.temporada.id).listen(
        (_) {
          if (mounted && !_ocupado) setState(() => _consulta = null);
        },
        // Sin directo la pantalla sigue sirviendo; se lee al volver.
        onError: (_) {},
      );
    } catch (_) {
      // Servicios sin directo (como los de las pruebas).
    }
  }

  @override
  void dispose() {
    _vuelta.dispose();
    _enDirecto?.cancel();
    super.dispose();
  }

  Future<_Datos> _leer() async {
    final cuenta = widget.cuenta, id = widget.temporada.id;
    final miembros = _equipo.miembros(cuenta, id)..ignore();
    final pagos = _servicio.pagos(cuenta, id)..ignore();
    final cuotas = _servicio.cuotas(cuenta, id)..ignore();
    final caja = _servicio.caja(cuenta, id)..ignore();
    final salidas = _servicio.salidas(cuenta, id)..ignore();
    try {
      final gastos = await _servicio.listar(cuenta, id);
      return (
        gastos: gastos,
        miembros: await miembros,
        pagos: await pagos,
        cuotas: await cuotas,
        caja: await caja,
        salidas: await salidas,
      );
    } catch (causa) {
      throw _interpretar(causa);
    }
  }

  ErrorCuenta _interpretar(Object causa) {
    final error = interpretarErrorGasto(causa);
    if (mounted && error is SesionCaducada) widget.alCaducar();
    return error;
  }

  /// Envía un cambio y vuelve a leer la tesorería. Un solo envío a la vez.
  Future<void> _cambiar(Future<String> Function() envio) async {
    if (_ocupado) return;
    setState(() {
      _ocupado = true;
      _aviso = null;
    });
    try {
      final hecho = await envio();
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

  Future<void> _cobrarSaldos() async {
    final seguro = await confirmar(
      context,
      titulo: '¿Cobrar los saldos?',
      texto:
          'A cada uno que deba dinero por los gastos se le pedirá lo que debe '
          'como un cobro del equipo, «Saldo de gastos». Podrás cambiar los '
          'importes mientras no lo hayan pagado.',
      accion: 'Cobrar saldos',
    );
    if (!seguro || !mounted) return;
    await _cambiar(() async {
      final id = nuevoIdentificador();
      final cuantos = await _servicio.cobrarSaldos(
        widget.cuenta,
        widget.temporada.id,
        id,
      );
      _avisar('cuota', id);
      return 'Saldo de gastos pedido a $cuantos '
          '${cuantos == 1 ? 'persona' : 'personas'}.';
    });
  }

  Future<void> _devolver(
    String usuario,
    int importe,
    String Function(String) nombre,
  ) async {
    final seguro = await confirmar(
      context,
      titulo: 'Devolver ${euros(importe)} a ${nombre(usuario)}',
      texto:
          'Sale de la caja. Dáselo (en mano, Bizum o transferencia) y '
          'contará cuando ${nombre(usuario)} confirme que lo ha recibido.',
      accion: 'Devolver',
    );
    if (!seguro || !mounted) return;
    await _cambiar(() async {
      await _servicio.devolver(
        widget.cuenta,
        widget.temporada.id,
        id: nuevoIdentificador(),
        usuario: usuario,
        importe: importe,
      );
      return 'Devolución apuntada: falta que ${nombre(usuario)} la confirme.';
    });
  }

  Future<void> _responderDevolucion(SalidaCaja salida, bool recibida) async {
    if (!recibida) {
      final seguro = await confirmar(
        context,
        titulo: '¿No te ha llegado?',
        texto:
            'La devolución de ${euros(salida.importe)} quedará anulada y el '
            'equipo te seguirá debiendo ese dinero.',
        accion: 'No lo he recibido',
      );
      if (!seguro || !mounted) return;
    }
    await _cambiar(() async {
      await _servicio.responderDevolucion(
        widget.cuenta,
        widget.temporada.id,
        salida.id,
        recibida: recibida,
      );
      return recibida
          ? 'Devolución de ${euros(salida.importe)} confirmada.'
          : 'Devolución rechazada.';
    });
  }

  Future<void> _editarCargo(
    Cuota cuota,
    CargoCuota cargo,
    String Function(String) nombre,
  ) async {
    final importe = await showDialog<int>(
      context: context,
      useRootNavigator: false,
      builder: (_) => _NuevoImporte(
        titulo: '${cuota.concepto}: ${nombre(cargo.usuarioId)}',
        actual: cargo.importe,
      ),
    );
    if (importe == null || importe == cargo.importe || !mounted) return;
    await _cambiar(() async {
      await _servicio.editarCargo(
        widget.cuenta,
        widget.temporada.id,
        cuota: cuota.id,
        usuario: cargo.usuarioId,
        importe: importe,
      );
      return '${cuota.concepto}: ${nombre(cargo.usuarioId)} pagará '
          '${euros(importe)}.';
    });
  }

  Future<void> _resolver(Pago pago, String accion) async {
    if (accion == 'rechazar' || accion == 'anular') {
      final seguro = await confirmar(
        context,
        titulo: accion == 'rechazar'
            ? '¿No lo has recibido?'
            : '¿Anular el pago?',
        texto: accion == 'rechazar'
            ? 'El pago de ${euros(pago.importe)} quedará rechazado y la deuda '
                  'seguirá pendiente.'
            : 'El pago de ${euros(pago.importe)} dejará de contar. Quedará en '
                  'los movimientos como anulado.',
        accion: accion == 'rechazar' ? 'Rechazar' : 'Anular',
      );
      if (!seguro || !mounted) return;
    }
    await _cambiar(() async {
      await _servicio.resolverPago(
        widget.cuenta,
        widget.temporada.id,
        pago.id,
        accion,
      );
      if (accion == 'confirmar') _avisar('recibo', pago.id);
      return switch (accion) {
        'confirmar' => 'Pago de ${euros(pago.importe)} confirmado.',
        'rechazar' => 'Pago rechazado.',
        'cancelar' => 'Pago cancelado.',
        _ => 'Pago anulado.',
      };
    });
  }

  Future<void> _pagarCuota(
    Cuota cuota,
    CargoCuota cargo,
    String Function(String) nombre,
  ) async {
    final propio = cargo.usuarioId == widget.cuenta;
    final responsable = widget.temporada.esResponsable;
    final metodo = await elegirMetodo(
      context,
      titulo: propio
          ? 'Pagar «${cuota.concepto}»: ${euros(cargo.importe)}'
          : '${nombre(cargo.usuarioId)} ha pagado «${cuota.concepto}»',
      explicacion: propio && !responsable
          ? 'Con tarjeta se apunta solo. Si lo pagas de otra forma, dinos '
                'cómo: contará cuando el responsable lo confirme.'
          : propio
          ? 'Con tarjeta se apunta solo; si no, dinos cómo lo has pagado.'
          : '¿Cómo lo ha pagado? Contará en cuanto lo apuntes.',
      conTarjeta: propio,
    );
    if (metodo == null || !mounted) return;
    if (metodo == MetodoPago.tarjeta) {
      await _cambiar(() async {
        final pagina = await _servicio.pagarConTarjeta(
          widget.cuenta,
          widget.temporada.id,
          id: nuevoIdentificador(),
          cuota: cuota.id,
        );
        // En la web se paga en la misma pestaña y Stripe devuelve a la app;
        // en el móvil se abre el navegador y al volver se recarga.
        if (!await launchUrl(
          pagina,
          mode: LaunchMode.externalApplication,
          webOnlyWindowName: '_self',
        )) {
          throw const ErrorCuenta('No se ha podido abrir la página de pago.');
        }
        return 'Pago con tarjeta abierto. Se apuntará solo en cuanto Stripe '
            'lo confirme.';
      });
      return;
    }
    await _cambiar(() async {
      final id = nuevoIdentificador();
      final estado = await _servicio.pagarCuota(
        widget.cuenta,
        widget.temporada.id,
        id: id,
        cuota: cuota.id,
        usuario: cargo.usuarioId,
        metodo: metodo,
      );
      _avisar(estado == EstadoPago.confirmado ? 'recibo' : 'pago', id);
      return estado == EstadoPago.confirmado
          ? '${cuota.concepto}: ${euros(cargo.importe)} cobrados.'
          : '${cuota.concepto}: pago apuntado, falta que el responsable lo '
                'confirme.';
    });
  }

  Future<void> _pagarConCaja(EstadoCaja caja) async {
    if (_ocupado) return;
    final pagado = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      barrierDismissible: false,
      builder: (_) => FormularioSalida(
        disponible: caja.ingresos - caja.salidas,
        guardar: (id, concepto, importe, fecha, categoria) async {
          try {
            await _servicio.pagarConCaja(
              widget.cuenta,
              widget.temporada.id,
              id: id,
              concepto: concepto,
              importe: importe,
              fecha: fecha,
              categoria: categoria,
            );
          } catch (causa) {
            final error = _interpretar(causa);
            if (error is TemporadaSoloLectura) widget.alActualizarFicha?.call();
            throw error;
          }
        },
      ),
    );
    if (pagado == true && mounted) {
      setState(() {
        _aviso = 'Gasto pagado con la caja.';
        _consulta = null;
      });
    }
  }

  Future<void> _anularSalida(SalidaCaja salida) async {
    final seguro = await confirmar(
      context,
      titulo: '¿Anular el gasto?',
      texto:
          '«${salida.concepto}» dejará de contar y sus ${euros(salida.importe)} '
          'volverán a la caja. Quedará en la lista como anulado.',
      accion: 'Anular',
    );
    if (!seguro || !mounted) return;
    await _cambiar(() async {
      await _servicio.anularSalida(
        widget.cuenta,
        widget.temporada.id,
        salida.id,
      );
      return 'Gasto de la caja anulado.';
    });
  }

  Future<void> _nuevaCuota(List<MiembroEquipo> miembros) async {
    if (_ocupado) return;
    String? creadaId;
    final creada = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      barrierDismissible: false,
      builder: (_) => FormularioCuota(
        cuenta: widget.cuenta,
        miembros: miembros,
        guardar: (id, concepto, usuarios, importes, limite) async {
          creadaId = id;
          try {
            await _servicio.crearCuota(
              widget.cuenta,
              widget.temporada.id,
              id: id,
              concepto: concepto,
              usuarios: usuarios,
              importes: importes,
              fechaLimite: limite,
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
      _avisar('cuota', creadaId!);
      setState(() {
        _aviso = 'Cuota creada.';
        _consulta = null;
      });
    }
  }

  Future<void> _eliminarCuota(Cuota cuota) async {
    final seguro = await confirmar(
      context,
      titulo: '¿Eliminar cuota?',
      texto: 'Se borrará «${cuota.concepto}» para todos.',
      accion: 'Eliminar',
    );
    if (!seguro || !mounted) return;
    await _cambiar(() async {
      await _servicio.eliminarCuota(
        widget.cuenta,
        widget.temporada.id,
        cuota.id,
      );
      return 'Cuota eliminada.';
    });
  }

  @override
  Widget build(BuildContext context) => Lectura<_Datos>(
    clave: ('balance', widget.cuenta, widget.temporada.id),
    futuro: _consulta ??= _leer(),
    cargando: const LinearProgressIndicator(
      semanticsLabel: 'Cargando la tesorería',
    ),
    error: (error) => ErrorLecturaTemporada(
      error is ErrorCuenta ? error.mensaje : '$error',
      reintentar: () => setState(() => _consulta = null),
    ),
    datos: (datos) {
      final (:gastos, :miembros, :pagos, :cuotas, :caja, :salidas) = datos;
      final nombres = {
        for (final m in miembros) m.usuarioId: m.nombre,
        idCaja: 'Caja del equipo',
      };
      String nombre(String id) =>
          (nombres[id] ?? 'Antiguo miembro') +
          (id == widget.cuenta ? ' (tú)' : '');
      final conceptos = {for (final c in cuotas) c.id: c.concepto};
      String concepto(String id) => conceptos[id] ?? 'cuota';
      // En una temporada archivada las cuentas se miran, no se tocan.
      final activo = !widget.temporada.archivada && !_ocupado;
      final responsable = widget.temporada.esResponsable;
      // La caja entra en el balance cuando cobra saldos o devuelve dinero.
      final filas = calcularBalance(
        gastos,
        miembros.map((m) => m.usuarioId),
        conElEquipo(pagos, {
          for (final c in cuotas)
            if (c.deSaldo) c.id,
        }, salidas),
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 28,
        children: [
          if (_aviso != null) Semantics(liveRegion: true, child: Text(_aviso!)),
          BloquePorConfirmar(
            cuenta: widget.cuenta,
            esResponsable: responsable,
            pagos: pagos,
            nombre: nombre,
            concepto: concepto,
            alResolver: activo ? _resolver : null,
            salidas: salidas,
            alResponder: activo ? _responderDevolucion : null,
          ),
          BloqueCaja(
            caja: caja,
            salidas: salidas,
            esResponsable: responsable,
            alPagar: activo ? () => _pagarConCaja(caja) : null,
            alAnular: activo ? _anularSalida : null,
          ),
          if (responsable || cuotas.isNotEmpty)
            BloqueCuotas(
              cuenta: widget.cuenta,
              cuotas: cuotas,
              pagos: pagos,
              miembros: miembros,
              esResponsable: responsable,
              hoy: DateTime.now(),
              alNueva: activo ? () => _nuevaCuota(miembros) : null,
              alPagar: activo
                  ? (c, cargo) => _pagarCuota(c, cargo, nombre)
                  : null,
              alEliminar: activo ? _eliminarCuota : null,
              alEditar: activo
                  ? (c, cargo) => _editarCargo(c, cargo, nombre)
                  : null,
            ),
          BloqueSaldos(
            cuenta: widget.cuenta,
            esResponsable: responsable,
            saldos: [
              for (final f in filas)
                if (f.usuarioId != idCaja) f,
            ],
            salidas: salidas,
            nombre: nombre,
            alCobrar: activo ? _cobrarSaldos : null,
            alDevolver: activo ? (u, i) => _devolver(u, i, nombre) : null,
          ),
          _Balance(
            cuenta: widget.cuenta,
            filas: filas,
            cartas: {
              for (final (m, carta) in cartasDelEquipo(miembros))
                m.usuarioId: carta,
            },
            nombres: nombres,
            total: gastos.fold(0, (s, g) => s + g.importe),
            cantidad: gastos.length,
          ),
          BloqueMovimientos(
            cuenta: widget.cuenta,
            esResponsable: responsable,
            pagos: pagos,
            nombre: nombre,
            concepto: concepto,
            alAnular: activo ? (p) => _resolver(p, 'anular') : null,
          ),
        ],
      );
    },
  );
}

typedef _Datos = ({
  List<Gasto> gastos,
  List<MiembroEquipo> miembros,
  List<Pago> pagos,
  List<Cuota> cuotas,
  EstadoCaja caja,
  List<SalidaCaja> salidas,
});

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
            const TituloHoja('Saldo entre compañeros', tamano: 24),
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
            const TituloHoja('Cuentas de la temporada', tamano: 24),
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
                    '${liquidado > 0 ? 'pagado a otros' : 'cobrado'} '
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

/// Pide el nuevo importe de un cobro para una persona.
class _NuevoImporte extends StatefulWidget {
  const _NuevoImporte({required this.titulo, required this.actual});
  final String titulo;
  final int actual;

  @override
  State<_NuevoImporte> createState() => _NuevoImporteState();
}

class _NuevoImporteState extends State<_NuevoImporte> {
  late final _importe = TextEditingController(
    text: eurosEditables(widget.actual),
  );
  final _formulario = GlobalKey<FormState>();

  @override
  void dispose() {
    _importe.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.titulo),
    content: Form(
      key: _formulario,
      child: TextFormField(
        controller: _importe,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: const InputDecoration(
          labelText: 'Nuevo importe',
          suffixText: '€',
        ),
        validator: (valor) {
          final importe = leerEuros(valor ?? '');
          if (importe == null) return 'Escribe un importe como 15,00.';
          if (importe <= 0) return 'El importe debe ser positivo.';
          return null;
        },
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: () {
          if (_formulario.currentState!.validate()) {
            Navigator.pop(context, leerEuros(_importe.text));
          }
        },
        child: const Text('Guardar'),
      ),
    ],
  );
}
