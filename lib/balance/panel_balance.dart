import 'package:squadra/comun/lectura.dart';

import 'dart:async';

import 'package:file_picker/file_picker.dart';

import 'package:flutter/material.dart';
import 'package:squadra/comun/avisos.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:squadra/balance/balance.dart';
import 'package:squadra/balance/caja.dart';
import 'package:squadra/balance/cuotas.dart';
import 'package:squadra/balance/pagos.dart';
import 'package:squadra/balance/resumen.dart';
import 'package:squadra/comun/identificador.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/gastos/gasto.dart';
import 'package:squadra/gastos/reparto.dart';
import 'package:squadra/gastos/servicio_gastos.dart';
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
  var _vista = _Vista.cobros;
  String? _aviso;
  late final _vuelta = AppLifecycleListener(
    onResume: () {
      if (mounted && !_ocupado) setState(() => _consulta = null);
    },
  );

  /// Por defecto, el correo real; en las pruebas no se manda nada.
  Future<String> _avisar(String tipo, String id) async {
    try {
      await (widget.avisar ?? avisarPorCorreo)(tipo, id);
      return '';
    } catch (_) {
      return ' Envío de los avisos por correo sin confirmar.';
    }
  }

  StreamSubscription<EventoTesoreria>? _enDirecto;
  Timer? _reconexion;
  bool _sinDirecto = false;

  @override
  void initState() {
    super.initState();
    _vuelta;
    _escuchar();
  }

  void _escuchar() {
    _enDirecto?.cancel();
    try {
      _enDirecto = _servicio
          .cambios(widget.cuenta, widget.temporada.id)
          .listen(
            (evento) {
              if (!mounted) return;
              if (evento == EventoTesoreria.desconectada) {
                _desconectada();
                return;
              }
              _reconexion?.cancel();
              _reconexion = null;
              setState(() {
                _sinDirecto = false;
                _consulta = null;
              });
            },
            onDone: _desconectada,
            onError: (_) => _desconectada(),
          );
    } catch (_) {
      _desconectada();
    }
  }

  void _desconectada() {
    if (!mounted) return;
    setState(() => _sinDirecto = true);
    _reconexion ??= Timer(const Duration(seconds: 10), () {
      _reconexion = null;
      _escuchar();
    });
  }

  @override
  void dispose() {
    _vuelta.dispose();
    _reconexion?.cancel();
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
      setState(() {
        _aviso = error.mensaje;
        _consulta = null;
      });
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _descargarRecibo(Pago pago) => _cambiar(() async {
    final pdf = await _servicio.recibo(widget.cuenta, pago.id);
    final guardado = await FilePicker.saveFile(
      fileName: 'recibo-squadra-${pago.id.substring(0, 8)}.pdf',
      bytes: pdf,
      mimeType: 'application/pdf',
      dialogTitle: 'Guardar el recibo',
    );
    return guardado == null ? 'Recibo no guardado.' : 'Recibo descargado.';
  });

  Future<void> _cobrarSaldos() async {
    final seguro = await confirmar(
      context,
      titulo: '¿Cobrar los saldos?',
      texto:
          'A cada uno que deba dinero por los gastos se le pedirá lo que debe '
          'como un cobro del equipo, «Saldo de gastos».',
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
      final correo = await _avisar('cuota', id);
      return 'Saldo de gastos pedido a $cuantos '
          '${cuantos == 1 ? 'persona' : 'personas'}.$correo';
    });
  }

  final _intentosReembolso = <(String, int), String>{};

  Future<void> _reembolsar(String usuario, String nombre, int maximo) async {
    final importe = await showDialog<int>(
      context: context,
      useRootNavigator: false,
      builder: (_) => _NuevoImporte(
        titulo: 'Registrar reembolso a $nombre',
        actual: maximo,
        maximo: maximo,
      ),
    );
    if (importe == null || !mounted) return;
    await _cambiar(() async {
      final operacion = (usuario, importe);
      final id = _intentosReembolso.putIfAbsent(operacion, nuevoIdentificador);
      await _servicio.devolver(
        widget.cuenta,
        widget.temporada.id,
        id: id,
        usuario: usuario,
        importe: importe,
      );
      _intentosReembolso.remove(operacion);
      return 'Reembolso registrado. Falta la confirmación de $nombre.';
    });
  }

  Future<void> _responderReembolso(SalidaCaja salida, bool recibido) async {
    final acepta = await confirmar(
      context,
      titulo: recibido
          ? '¿Has recibido ${euros(salida.importe)}?'
          : '¿Rechazar este reembolso?',
      texto: recibido ? 'Se descontará de tu saldo a favor.' : 'El importe volverá a estar disponible en la caja y seguirá pendiente de reembolso.',
      accion: recibido ? 'Confirmar recepción' : 'Rechazar',
    );
    if (!acepta || !mounted) return;
    await _cambiar(() async {
      await _servicio.responderDevolucion(
        widget.cuenta,
        widget.temporada.id,
        salida.id,
        recibida: recibido,
      );
      return recibido ? 'Recepción confirmada.' : 'Reembolso rechazado.';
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

  void _pagarCuota(Cuota cuota, CargoCuota cargo) {
    if (cargo.usuarioId == widget.cuenta) {
      _abrirTarjeta(nuevoIdentificador(), cuota.id, cargo.importe);
    }
  }

  Future<void> _abrirTarjeta(String id, String cuota, int importe) =>
      _cambiar(() async {
        final pagina = await _servicio.pagarConTarjeta(
          widget.cuenta,
          widget.temporada.id,
          id: id,
          cuota: cuota,
          importeEsperado: importe,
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

  Future<void> _nuevaCuota(List<MiembroEquipo> miembros) async {
    if (_ocupado) return;
    String? creadaId;
    final creada = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      barrierDismissible: false,
      builder: (_) => FormularioCuota(
        cuenta: widget.cuenta,
        miembros: [
          for (final m in miembros)
            if (!m.eliminado) m,
        ],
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
      final correo = await _avisar('cuota', creadaId!);
      if (!mounted) return;
      setState(() {
        _aviso = 'Cuota creada.$correo';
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
      final mio = filas.where((f) => f.usuarioId == widget.cuenta).firstOrNull;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 20,
        children: [
          if (_aviso != null) Semantics(liveRegion: true, child: Text(_aviso!)),
          if (_sinDirecto)
            Semantics(
              liveRegion: true,
              child: const Text(
                'Sin conexión en directo. Los importes pueden haber cambiado.',
              ),
            ),
          // Arriba, solo lo que te toca a ti y lo que espera tu confirmación.
          LoTuyo(
            cuenta: widget.cuenta,
            cuotas: cuotas,
            pagos: pagos,
            saldo: mio?.saldo ?? 0,
            alPagar: activo ? _pagarCuota : null,
            caja: responsable ? caja : null,
            debajo: TarjetasPendientes(
              cuenta: widget.cuenta,
              pagos: pagos,
              concepto: concepto,
              alRetomar: activo
                  ? (p) => _abrirTarjeta(p.id, p.cuota!, p.importe)
                  : null,
            ),
          ),
          for (final salida in salidas)
            if (salida.beneficiario == widget.cuenta &&
                !salida.confirmada &&
                !salida.anulada)
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Confirma si has recibido ${euros(salida.importe)} de la caja.',
                  ),
                  Wrap(
                    children: [
                      TextButton(
                        onPressed: activo
                            ? () => _responderReembolso(salida, false)
                            : null,
                        child: const Text('No lo he recibido'),
                      ),
                      FilledButton(
                        onPressed: activo
                            ? () => _responderReembolso(salida, true)
                            : null,
                        child: const Text('Lo he recibido'),
                      ),
                    ],
                  ),
                ],
              ),
          // El resto, de uno en uno.
          SegmentedButton<_Vista>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: _Vista.cobros, label: Text('Cobros')),
              ButtonSegment(
                value: _Vista.saldos,
                label: Text('Gastos y saldos'),
              ),
              ButtonSegment(value: _Vista.caja, label: Text('Caja')),
            ],
            selected: {_vista},
            onSelectionChanged: (v) => setState(() => _vista = v.single),
          ),
          ...switch (_vista) {
            _Vista.cobros => [
              BloqueCuotas(
                cuenta: widget.cuenta,
                cuotas: cuotas,
                pagos: pagos,
                miembros: miembros,
                esResponsable: responsable,
                hoy: DateTime.now(),
                alNueva: activo ? () => _nuevaCuota(miembros) : null,
                alPagar: activo ? _pagarCuota : null,
                alEliminar: activo ? _eliminarCuota : null,
                alEditar: activo
                    ? (c, cargo) => _editarCargo(c, cargo, nombre)
                    : null,
                // También en una temporada archivada: solo se lee.
                alRecibo: _ocupado ? null : _descargarRecibo,
              ),
            ],
            _Vista.saldos => [
              if (responsable &&
                  filas.any((f) => f.usuarioId != idCaja && f.saldo < 0))
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    onPressed: activo ? _cobrarSaldos : null,
                    icon: const Icon(Icons.request_quote_outlined),
                    label: const Text('Cobrar saldos'),
                  ),
                ),
              TablaSaldos(
                cuenta: widget.cuenta,
                filas: filas,
                nombres: nombres,
                total: gastos.fold(0, (s, g) => s + g.importe),
              ),
              if (responsable)
                for (final fila in filas.where(
                  (f) => f.usuarioId != idCaja && f.saldo > 0,
                ))
                  Builder(
                    builder: (context) {
                      final pendientes = salidas
                          .where(
                            (s) =>
                                s.beneficiario == fila.usuarioId &&
                                !s.confirmada &&
                                !s.anulada,
                          )
                          .fold(0, (total, s) => total + s.importe);
                      final restante = fila.saldo - pendientes;
                      final disponible = caja.ingresos - caja.salidas;
                      final maximo = restante < disponible
                          ? restante
                          : disponible;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (pendientes > 0)
                            Text(
                              '${nombre(fila.usuarioId)} tiene ${euros(pendientes)} pendientes de confirmar.',
                            ),
                          if (restante > 0)
                            OutlinedButton(
                              onPressed: activo && maximo > 0
                                  ? () => _reembolsar(
                                      fila.usuarioId,
                                      nombre(fila.usuarioId),
                                      maximo,
                                    )
                                  : null,
                              child: Text(
                                'Registrar reembolso a ${nombre(fila.usuarioId)}',
                              ),
                            ),
                        ],
                      );
                    },
                  ),
            ],
            _Vista.caja => [
              BloqueCaja(caja: caja, salidas: salidas),
              BloqueMovimientos(
                pagos: pagos,
                nombre: nombre,
                concepto: concepto,
              ),
            ],
          },
        ],
      );
    },
  );
}

enum _Vista { cobros, saldos, caja }

typedef _Datos = ({
  List<Gasto> gastos,
  List<MiembroEquipo> miembros,
  List<Pago> pagos,
  List<Cuota> cuotas,
  EstadoCaja caja,
  List<SalidaCaja> salidas,
});

/// Pide el nuevo importe de un cobro para una persona.
class _NuevoImporte extends StatefulWidget {
  const _NuevoImporte({
    required this.titulo,
    required this.actual,
    this.maximo,
  });
  final String titulo;
  final int actual;
  final int? maximo;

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
        decoration: InputDecoration(
          labelText: widget.maximo == null
              ? 'Nuevo importe'
              : 'Importe ya entregado',
          helperText: widget.maximo == null
              ? null
              : 'Registra el dinero entregado fuera de Squadra.',
          helperMaxLines: 2,
          suffixText: '€',
        ),
        validator: (valor) {
          final importe = leerEuros(valor ?? '');
          if (importe == null) return 'Escribe un importe como 15,00.';
          if (importe <= 0) return 'El importe debe ser positivo.';
          if (widget.maximo case final maximo? when importe > maximo) {
            return 'El máximo disponible es ${euros(maximo)}.';
          }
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
