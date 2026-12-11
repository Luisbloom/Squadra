import 'package:squadra/tema/marco_club.dart';
import 'package:squadra/temporadas/portada_temporada.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:squadra/agenda/actividad.dart';
import 'package:squadra/agenda/dialogo_calendario.dart';
import 'package:squadra/agenda/formulario_actividad.dart';
import 'package:squadra/agenda/proximo_partido.dart';
import 'package:squadra/agenda/servicio_agenda.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/partido/acta.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/marco_temporadas.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';
import 'package:url_launcher/url_launcher.dart';

Future<bool> _abrirMapaExterno(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

class PanelAgenda extends StatefulWidget {
  const PanelAgenda({
    super.key,
    required this.cuenta,
    required this.temporada,
    required this.alCaducar,
    required this.alActualizarFicha,
    this.servicio,
    this.abrirMapa = _abrirMapaExterno,
  });
  final String cuenta;
  final Temporada temporada;
  final ServicioAgenda? servicio;
  final Future<bool> Function(Uri) abrirMapa;
  final VoidCallback alCaducar, alActualizarFicha;

  @override
  State<PanelAgenda> createState() => _PanelAgendaState();
}

class _PanelAgendaState extends State<PanelAgenda> with WidgetsBindingObserver {
  ServicioAgenda get _servicio => widget.servicio ?? AgendaSupabase();
  StreamSubscription<EventoAgenda>? _suscripcion;
  Timer? _reconexion;
  List<Actividad> _actividades = [];
  Map<String, String> _nombres = const {};
  DateTime? _dia;
  CategoriaActividad? _categoria;
  int _generacion = 0;
  Future<void>? _lectura;
  bool _pendiente = false, _sinDirecto = false, _leida = false;
  bool _cargando = true, _ocupado = false;
  String? _error, _aviso;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _escuchar();
    _cargar();
  }

  @override
  void dispose() {
    _generacion++;
    _reconexion?.cancel();
    _suscripcion?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    if (estado == AppLifecycleState.resumed) _cargar();
  }

  void _escuchar() {
    _reconexion?.cancel();
    _reconexion = null;
    _suscripcion?.cancel();
    _suscripcion = _servicio
        .vigilar(widget.cuenta, widget.temporada.id)
        .listen(
          (evento) {
            if (evento == EventoAgenda.desconectada) {
              _alDesconectar();
            } else if (evento == EventoAgenda.conectada) {
              _reconexion?.cancel();
              _reconexion = null;
              final recuperada = _sinDirecto;
              setState(() => _sinDirecto = false);
              _cargar(
                aviso: recuperada
                    ? 'Conexión recuperada. Agenda actualizada.'
                    : null,
              );
            } else if (evento.actividad case final id?) {
              _actualizar(id);
            } else {
              _cargar();
            }
          },
          onError: (Object causa) {
            // La lectura inicial también comprueba la sesión y dirige al acceso.
            if (causa is! SesionCaducada) _alDesconectar();
          },
        );
  }

  void _alDesconectar() {
    setState(() => _sinDirecto = true);
    // El SDK reintenta los cortes de transporte. Un cierre definitivo del
    // canal o un fallo de replicación requiere una suscripción nueva.
    _reconexion ??= Timer(const Duration(seconds: 10), _escuchar);
  }

  @override
  void didUpdateWidget(PanelAgenda anterior) {
    super.didUpdateWidget(anterior);
    if (anterior.cuenta != widget.cuenta ||
        anterior.temporada.id != widget.temporada.id ||
        anterior.servicio != widget.servicio) {
      _generacion++;
      _lectura = null;
      _pendiente = _sinDirecto = _leida = _ocupado = false;
      _cambiadas.clear();
      _actividades = [];
      _dia = null;
      _categoria = null;
      _error = _aviso = _avisoPendiente = null;
      _escuchar();
      _cargar();
    }
  }

  String? _avisoPendiente;

  Future<void> _cargar({String? aviso}) {
    if (aviso != null) _avisoPendiente = aviso;
    _pendiente = true;
    return _lectura ??= _leerPendientes(_generacion);
  }

  /// Relee solo una actividad: un «Voy» no obliga a bajar la agenda entera.
  Future<void> _actualizar(String actividad) {
    _cambiadas.add(actividad);
    return _lectura ??= _leerPendientes(_generacion);
  }

  final _cambiadas = <String>{};

  Future<void> _leerPendientes(int generacion) async {
    setState(() => _cargando = !_leida);
    try {
      while (_pendiente || _cambiadas.isNotEmpty) {
        // Una lectura completa ya incluye las actividades cambiadas.
        final solo = _pendiente || !_leida ? null : {..._cambiadas};
        _pendiente = false;
        _cambiadas.clear();
        try {
          final leidas = await _servicio.listar(
            widget.cuenta,
            widget.temporada.id,
            solo: solo,
          );
          if (generacion != _generacion) return;
          final actividades = solo == null
              ? leidas
              : conCambios(_actividades, solo, leidas);
          // Los nombres del MVP y de los goleadores salen de la plantilla.
          final ids = {
            for (final a in actividades) ...[
              ...a.mvp,
              ...?a.acta?.estadisticas.keys,
            ],
          };
          if (ids.any((id) => !_nombres.containsKey(id))) {
            final nombres = await _servicio.plantilla(
              widget.cuenta,
              widget.temporada.id,
            );
            if (generacion != _generacion) return;
            _nombres = nombres;
          }
          if (_pendiente) continue;
          setState(() {
            _actividades = actividades;
            _leida = true;
            _cargando = false;
            _aviso =
                _avisoPendiente ??
                (_error != null ? 'Agenda actualizada.' : _aviso);
            _error = _avisoPendiente = null;
          });
        } catch (causa) {
          if (generacion != _generacion) return;
          final error = interpretarErrorAgenda(causa);
          if (error is SesionCaducada) {
            widget.alCaducar();
            return;
          }
          setState(() {
            _error = error.mensaje;
            _aviso = null;
            _cargando = false;
          });
        }
      }
    } finally {
      if (generacion == _generacion) _lectura = null;
    }
  }

  Future<void> _abrir([Actividad? actividad]) async {
    if (_ocupado) return;
    setState(() => _ocupado = true);
    var actualizarFicha = false;
    try {
      final guardada = await abrirPanel<Actividad>(
        context,
        FormularioActividad(
          cuenta: widget.cuenta,
          temporada: widget.temporada,
          diaInicial: _dia ?? diaDeTemporada(widget.temporada),
          servicio: widget.servicio,
          actividad: actividad,
          alCaducar: widget.alCaducar,
          alCambiarPermiso: () => actualizarFicha = true,
        ),
      );
      if (!mounted) return;
      if (actualizarFicha) {
        widget.alActualizarFicha();
        return;
      }
      if (guardada != null) {
        if (_dia != null) _dia = guardada.fecha;
        if (_categoria != null) _categoria = guardada.categoria;
      }
      await _cargar(aviso: guardada == null ? null : 'Actividad guardada.');
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _participar(Actividad actividad, {bool? asistencia}) async {
    if (_ocupado) return;
    final generacion = _generacion;
    setState(() => _ocupado = true);
    try {
      final cuenta = widget.cuenta;
      final temporada = widget.temporada;
      if (asistencia != null) {
        await _servicio.participar(
          cuenta,
          temporada.id,
          actividad.id,
          asistencia,
        );
      } else {
        final miembros = await _servicio.plantilla(cuenta, temporada.id);
        if (!mounted || generacion != _generacion) return;
        final orden = await showDialog<_Orden>(
          useRootNavigator: false,
          context: context,
          builder: (context) =>
              _DialogoConvocatoria(actividad: actividad, nombres: miembros),
        );
        if (orden == null || !mounted || generacion != _generacion) return;
        String? sustituye;
        if (orden.accion == _Accion.convocar &&
            actividad.convocados.length >= 14) {
          sustituye = await showDialog<String>(
            useRootNavigator: false,
            context: context,
            builder: (context) => SimpleDialog(
              title: Text(
                '¿Quién deja su plaza a ${miembros[orden.jugador] ?? 'este jugador'}?',
              ),
              children: [
                for (final id in actividad.convocados)
                  SimpleDialogOption(
                    onPressed: () => Navigator.pop(context, id),
                    child: Text(_nombre(miembros, id)),
                  ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancelar'),
                ),
              ],
            ),
          );
          if (sustituye == null || !mounted || generacion != _generacion) {
            return;
          }
        }
        switch (orden.accion) {
          case _Accion.convocar || _Accion.quitar:
            await _servicio.participar(
              cuenta,
              temporada.id,
              actividad.id,
              orden.accion == _Accion.convocar,
              convocado: orden.jugador,
              sustituye: sustituye,
            );
          case _Accion.subir || _Accion.bajar:
            await _servicio.moverEnEspera(
              cuenta,
              temporada.id,
              actividad.id,
              orden.jugador,
              subir: orden.accion == _Accion.subir,
            );
        }
      }
      if (mounted && generacion == _generacion) {
        await _actualizar(actividad.id);
      }
    } catch (causa) {
      if (!mounted || generacion != _generacion) return;
      final error = interpretarErrorAgenda(causa);
      if (error is SesionCaducada) {
        widget.alCaducar();
      } else {
        setState(() => _aviso = error.mensaje);
        if (error is TemporadaSoloLectura) widget.alActualizarFicha();
      }
    } finally {
      if (mounted && generacion == _generacion) {
        setState(() => _ocupado = false);
      }
    }
  }

  /// Ejecuta una acción del partido con el panel ocupado y avisa de los errores.
  Future<void> _accionPartido(
    Future<String?> Function(int generacion) cuerpo,
  ) async {
    if (_ocupado) return;
    final generacion = _generacion;
    setState(() {
      _ocupado = true;
      _aviso = null;
    });
    try {
      final aviso = await cuerpo(generacion);
      if (aviso != null && mounted && generacion == _generacion) {
        await _cargar(aviso: aviso);
      }
    } catch (causa) {
      if (!mounted || generacion != _generacion) return;
      final error = interpretarErrorAgenda(causa);
      if (error is SesionCaducada) {
        widget.alCaducar();
      } else {
        setState(() => _aviso = error.mensaje);
        if (error is TemporadaSoloLectura) widget.alActualizarFicha();
      }
    } finally {
      if (mounted && generacion == _generacion) {
        setState(() => _ocupado = false);
      }
    }
  }

  Future<Map<String, String>> _convocadosConNombre(Actividad actividad) async {
    _nombres = await _servicio.plantilla(widget.cuenta, widget.temporada.id);
    final ids = actividad.convocados.toList()
      ..sort((a, b) => _nombre(_nombres, a).compareTo(_nombre(_nombres, b)));
    return {for (final id in ids) id: _nombre(_nombres, id)};
  }

  Future<void> _rellenarActa(Actividad actividad) =>
      _accionPartido((generacion) async {
        final convocados = await _convocadosConNombre(actividad);
        if (!mounted || generacion != _generacion) return null;
        final guardada = await showDialog<bool>(
          useRootNavigator: false,
          context: context,
          barrierDismissible: false,
          builder: (_) => FormularioActa(
            convocados: convocados,
            anterior: actividad.acta,
            guardar: (favor, contra, lineas) async {
              try {
                await _servicio.guardarActa(
                  widget.cuenta,
                  widget.temporada.id,
                  actividad.id,
                  favor,
                  contra,
                  lineas,
                );
                return null;
              } catch (causa) {
                final error = interpretarErrorAgenda(causa);
                if (error is SesionCaducada) widget.alCaducar();
                return error.mensaje;
              }
            },
          ),
        );
        return guardada == true ? 'Acta guardada.' : null;
      });

  Future<void> _votarMvp(Actividad actividad) =>
      _accionPartido((generacion) async {
        final candidatos = await _convocadosConNombre(actividad)
          ..remove(widget.cuenta);
        if (!mounted || generacion != _generacion) return null;
        final votado = await showDialog<String>(
          useRootNavigator: false,
          context: context,
          builder: (_) => DialogoVotoMvp(
            candidatos: candidatos,
            miVoto: actividad.miVoto,
            cierre: actividad.acta!.votoHasta,
          ),
        );
        if (votado == null || votado == actividad.miVoto) return null;
        if (!mounted || generacion != _generacion) return null;
        await _servicio.votarMvp(
          widget.cuenta,
          widget.temporada.id,
          actividad.id,
          votado,
        );
        return 'Voto registrado. Puedes cambiarlo mientras siga abierta.';
      });

  Future<void> _eliminar(Actividad actividad) async {
    if (_ocupado) return;
    setState(() {
      _ocupado = true;
      _aviso = null;
    });
    try {
      final confirma = await showDialog<bool>(
        context: context,
        useRootNavigator: false,
        builder: (context) => AlertDialog(
          title: const Text('¿Eliminar actividad?'),
          content: Text(actividad.titulo),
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
      if (!mounted || confirma != true) return;
      await _servicio.eliminar(
        widget.cuenta,
        widget.temporada.id,
        actividad.id,
      );
      if (mounted) await _cargar(aviso: 'Actividad eliminada.');
    } catch (causa) {
      if (!mounted) return;
      final error = interpretarErrorAgenda(causa);
      if (error is SesionCaducada) {
        widget.alCaducar();
      } else if (error is TemporadaSoloLectura) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error.mensaje)));
        widget.alActualizarFicha();
      } else {
        setState(() => _aviso = error.mensaje);
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _elegirDia() async {
    final elegido = await showDatePicker(
      context: context,
      useRootNavigator: false,
      initialDate: _dia ?? diaDeTemporada(widget.temporada),
      firstDate: widget.temporada.datos.inicio,
      lastDate: widget.temporada.datos.fin,
    );
    if (mounted && elegido != null) setState(() => _dia = elegido);
  }

  @override
  Widget build(BuildContext context) {
    final fechas = MaterialLocalizations.of(context);
    // En una agenda vacía se orienta al usuario con el día de la temporada.
    // Solo una selección explícita debe ocultar futuras altas de otros días.
    final diaVisible =
        _dia ??
        (_actividades.isEmpty ? diaDeTemporada(widget.temporada) : null);
    final porDia = <DateTime, List<Actividad>>{};
    for (final actividad in _actividades) {
      if (_dia != null && !DateUtils.isSameDay(_dia, actividad.fecha)) continue;
      if (_categoria != null && _categoria != actividad.categoria) continue;
      (porDia[actividad.fecha] ??= []).add(actividad);
    }
    final tipo = _categoria == null
        ? ''
        : ' de ${_categoria!.etiqueta.toLowerCase()}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!_cargando && _error == null)
          if (proximaActividad(_actividades, DateTime.now()) case final cita?)
            Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: SizedBox(
                height: MediaQuery.sizeOf(context).width >= anchoAmplio
                    ? 280
                    : 250,
                child: PartidoDeLaSemana(
                  cita: cita,
                  equipo: widget.temporada.datos.equipo,
                  escudo: widget.temporada.escudo,
                  alPulsar: null,
                ),
              ),
            ),
        if (puedeCrearActividad(widget.temporada))
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: _ocupado ? null : _abrir,
              icon: const Icon(Icons.add),
              label: const Text('Nueva actividad'),
            ),
          ),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            TextButton.icon(
              onPressed: _elegirDia,
              icon: const Icon(Icons.date_range_outlined),
              label: Text(
                diaVisible == null
                    ? 'Todos los días'
                    : fechas.formatCompactDate(diaVisible),
              ),
            ),
            if (_dia != null)
              IconButton(
                onPressed: () => setState(() => _dia = null),
                tooltip: 'Mostrar todos los días',
                icon: const Icon(Icons.close),
              ),
            PopupMenuButton<String>(
              tooltip: 'Filtrar por categoría',
              onSelected: (valor) => setState(
                () => _categoria = valor.isEmpty
                    ? null
                    : CategoriaActividad.values.byName(valor),
              ),
              initialValue: _categoria?.name ?? '',
              itemBuilder: (_) => [
                const PopupMenuItem(
                  value: '',
                  child: Text('Todas las categorías'),
                ),
                for (final tipo in CategoriaActividad.values)
                  PopupMenuItem(value: tipo.name, child: Text(tipo.etiqueta)),
              ],
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  vertical: 14,
                  horizontal: 8,
                ),
                // Mismo aspecto que los botones de texto de al lado.
                child: Builder(
                  builder: (context) {
                    final color = Theme.of(context)
                        .textButtonTheme
                        .style
                        ?.foregroundColor
                        ?.resolve({});
                    return Wrap(
                      spacing: 6,
                      children: [
                        Icon(Icons.filter_list, color: color, size: 18),
                        Text(
                          _categoria?.etiqueta ?? 'Todas las categorías',
                          style: TextStyle(
                            color: color,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
            TextButton.icon(
              onPressed: () => showDialog<void>(
                useRootNavigator: false,
                context: context,
                builder: (_) => DialogoCalendario(
                  cuenta: widget.cuenta,
                  temporada: widget.temporada.id,
                  servicio: _servicio,
                  abrir: widget.abrirMapa,
                ),
              ),
              icon: const Icon(Icons.event_available_outlined),
              label: const Text('Añadir a mi calendario'),
            ),
          ],
        ),
        if (_sinDirecto)
          Semantics(
            liveRegion: true,
            child: const Text('Agenda sin conexión en directo. Reconectando…'),
          )
        else if (_aviso != null)
          Semantics(liveRegion: true, child: Text(_aviso!)),
        if (_cargando)
          const LinearProgressIndicator(semanticsLabel: 'Cargando agenda')
        else if (_error != null)
          ErrorLecturaTemporada(_error!, reintentar: _cargar)
        else if (porDia.isEmpty) ...[
          const SizedBox(height: 12),
          Semantics(
            liveRegion: true,
            child: Text(
              diaVisible == null
                  ? 'No hay actividades$tipo en esta temporada.'
                  : 'No hay actividades$tipo el ${fechas.formatFullDate(diaVisible)}.',
            ),
          ),
        ] else
          for (final grupo in porDia.entries) ...[
            Padding(
              padding: const EdgeInsets.only(top: 20, bottom: 8),
              child: Semantics(
                header: true,
                child: Text(
                  _capitalizar(fechas.formatFullDate(grupo.key)),
                  style: const TextStyle(
                    fontFamily: TemaSquadra.mano,
                    fontWeight: FontWeight.w700,
                    fontSize: 21,
                  ),
                ),
              ),
            ),
            for (final actividad in grupo.value)
              _FilaActividad(
                actividad: actividad,
                abrirMapa: widget.abrirMapa,
                cuenta: widget.cuenta,
                temporada: widget.temporada,
                responder: (valor) => _participar(actividad, asistencia: valor),
                convocatoria: () => _participar(actividad),
                nombres: _nombres,
                rellenarActa: () => _rellenarActa(actividad),
                votarMvp: () => _votarMvp(actividad),
                puedeModificar: puedeModificarActividad(
                  widget.temporada,
                  widget.cuenta,
                  actividad,
                ),
                ocupado: _ocupado,
                editar: () => _abrir(actividad),
                eliminar: () => _eliminar(actividad),
              ),
          ],
      ],
    );
  }
}

class _FilaActividad extends StatelessWidget {
  const _FilaActividad({
    required this.actividad,
    required this.abrirMapa,
    required this.cuenta,
    required this.temporada,
    required this.responder,
    required this.convocatoria,
    required this.nombres,
    required this.rellenarActa,
    required this.votarMvp,
    required this.puedeModificar,
    required this.ocupado,
    required this.editar,
    required this.eliminar,
  });
  final Actividad actividad;
  final Future<bool> Function(Uri) abrirMapa;
  final String cuenta;
  final Temporada temporada;
  final ValueChanged<bool> responder;
  final VoidCallback convocatoria, rellenarActa, votarMvp;
  final Map<String, String> nombres;
  final bool puedeModificar, ocupado;
  final VoidCallback editar, eliminar;

  Future<void> _comoLlegar(BuildContext context, String destino) async {
    final uri = Uri.https('www.google.com', '/maps/dir/', {
      'api': '1',
      'destination': destino,
    });
    try {
      if (await abrirMapa(uri)) return;
    } catch (_) {
      // Algunas plataformas lanzan una excepción si no pueden abrir el mapa.
    }
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo abrir Google Maps.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    final secundario = textos.bodySmall?.copyWith(fontSize: 14);
    final destino = [actividad.pabellon, actividad.direccion]
        .whereType<String>()
        .map((valor) => valor.trim())
        .where((valor) => valor.isNotEmpty)
        .join(', ');
    final contenido = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 3,
      children: [
        Text(actividad.titulo, style: textos.titleMedium),
        Text(
          [actividad.categoria.etiqueta, ?actividad.pabellon].join(' · '),
          style: secundario,
        ),
        if (actividad.direccion case final direccion?)
          Text(direccion, style: secundario),
        if (destino.isNotEmpty)
          TextButton.icon(
            onPressed: () => _comoLlegar(context, destino),
            icon: const Icon(Icons.directions_outlined),
            label: const Text('Cómo llegar'),
          ),
        if (actividad.convocatoria case final hora?)
          Text('Convocatoria a las $hora', style: textos.bodySmall),
        if (actividad.equipamiento case final equipo?)
          Text('Equipamiento: $equipo', style: textos.bodySmall),
        if (actividad.notas case final notas?)
          Text(notas, style: textos.bodySmall),
        if (actividad.categoria == CategoriaActividad.entrenamiento ||
            actividad.categoria == CategoriaActividad.partido) ...[
          Text(switch (actividad.respuestas[cuenta]) {
            true => 'Tu respuesta · Voy',
            false => 'Tu respuesta · No voy',
            null => 'Aún no has respondido',
          }),
          if (temporada.cargo != 'jugador')
            Text(
              'Asisten: ${actividad.respuestas.values.where((v) => v).length} · No asisten: ${actividad.respuestas.values.where((v) => !v).length}',
            ),
          Wrap(
            spacing: 8,
            children: [
              // Con el acta guardada la convocatoria queda fija en el servidor.
              if (!temporada.archivada && actividad.acta == null)
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(
                      value: true,
                      icon: Icon(Icons.check),
                      label: Text('Voy'),
                    ),
                    ButtonSegment(
                      value: false,
                      icon: Icon(Icons.close),
                      label: Text('No voy'),
                    ),
                  ],
                  selected: {?actividad.respuestas[cuenta]},
                  emptySelectionAllowed: true,
                  showSelectedIcon: false,
                  onSelectionChanged: ocupado
                      ? null
                      : (valores) {
                          if (valores.isNotEmpty) responder(valores.single);
                        },
                  style: SegmentedButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    foregroundColor: TemaSquadra.tinta,
                    backgroundColor: TemaSquadra.superficie,
                    selectedForegroundColor: TemaSquadra.sobreSeccion,
                    selectedBackgroundColor:
                        actividad.respuestas[cuenta] == false
                        ? TemaSquadra.negativo
                        : TemaSquadra.destacado,
                    side: const BorderSide(color: TemaSquadra.control),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              if (actividad.categoria == CategoriaActividad.partido &&
                  temporada.puedeEscribir)
                TextButton(
                  onPressed: ocupado ? null : convocatoria,
                  child: Text(
                    [
                      'Convocatoria (${actividad.convocados.length}/14)',
                      if (actividad.espera.isNotEmpty)
                        '${actividad.espera.length} en espera',
                    ].join(' · '),
                  ),
                ),
              if (actividad.categoria == CategoriaActividad.partido &&
                  actividad.respuestas[cuenta] == true)
                Text(
                  actividad.convocados.contains(cuenta)
                      ? 'Estás en la convocatoria'
                      : actividad.espera.contains(cuenta)
                      ? 'Lista de espera · puesto ${actividad.espera.indexOf(cuenta) + 1}'
                      : 'No estás convocado',
                ),
            ],
          ),
        ],
        if (actividad.categoria == CategoriaActividad.partido &&
            !inicioDe(
              actividad.fecha,
              actividad.inicio,
            ).isAfter(DateTime.now()))
          ResumenActa(
            acta: actividad.acta,
            ahora: DateTime.now(),
            nombres: nombres,
            mvp: actividad.mvp,
            miVoto: actividad.miVoto,
            puedeVotar:
                !temporada.archivada &&
                actividad.convocados.contains(cuenta) &&
                actividad.convocados.length > 1,
            puedeEditar: temporada.puedeEscribir,
            ocupado: ocupado,
            editar: rellenarActa,
            votar: votarMvp,
          ),
      ],
    );
    final horario = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          actividad.inicio,
          style: TextStyle(
            fontFamily: TemaSquadra.marcador,
            fontWeight: FontWeight.w600,
            fontSize: 36,
            height: 1,
            color: Theme.of(context).colorScheme.primary,
            fontFeatures: TemaSquadra.cifras,
          ),
        ),
        if (actividad.fin case final fin?)
          Text(
            'hasta $fin',
            style: textos.bodySmall?.copyWith(fontFeatures: TemaSquadra.cifras),
          ),
      ],
    );
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 4, 14),
        child: LayoutBuilder(
          builder: (context, limites) {
            final estrecho =
                limites.maxWidth < 430 ||
                MediaQuery.textScalerOf(context).scale(16) > 24;
            final acciones = puedeModificar
                ? PopupMenuButton<bool>(
                    tooltip: 'Acciones de ${actividad.titulo}',
                    enabled: !ocupado,
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: true, child: Text('Editar')),
                      PopupMenuItem(value: false, child: Text('Eliminar')),
                    ],
                    onSelected: (modificar) =>
                        modificar ? editar() : eliminar(),
                  )
                : const SizedBox.shrink();
            if (estrecho) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(child: horario),
                      acciones,
                    ],
                  ),
                  contenido,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 88, child: horario),
                Expanded(child: contenido),
                acciones,
              ],
            );
          },
        ),
      ),
    );
  }
}

String _capitalizar(String texto) =>
    texto.isEmpty ? texto : texto[0].toUpperCase() + texto.substring(1);

enum _Accion { convocar, quitar, subir, bajar }

typedef _Orden = ({_Accion accion, String jugador});

String _nombre(Map<String, String> nombres, String id) =>
    nombres[id] ?? 'Antiguo miembro';

class _DialogoConvocatoria extends StatelessWidget {
  const _DialogoConvocatoria({required this.actividad, required this.nombres});

  final Actividad actividad;
  final Map<String, String> nombres;

  Widget _fila(
    BuildContext context,
    String id,
    String estado,
    List<(_Accion, String)> acciones,
  ) {
    final nombre = _nombre(nombres, id);
    return ListTile(
      title: Text(nombre),
      subtitle: Text(estado),
      trailing: PopupMenuButton<_Accion>(
        tooltip: 'Opciones de $nombre',
        itemBuilder: (_) => [
          for (final (accion, texto) in acciones)
            PopupMenuItem(value: accion, child: Text(texto)),
        ],
        onSelected: (accion) =>
            Navigator.pop(context, (accion: accion, jugador: id)),
      ),
    );
  }

  Widget _titulo(BuildContext context, String texto) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 12, 24, 4),
    child: Semantics(
      header: true,
      child: Text(texto, style: Theme.of(context).textTheme.titleSmall),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final espera = actividad.espera;
    final sinConvocar = [
      for (final entrada in actividad.respuestas.entries)
        if (entrada.value &&
            !actividad.convocados.contains(entrada.key) &&
            !espera.contains(entrada.key))
          entrada.key,
    ];
    return SimpleDialog(
      title: Text('Convocatoria · ${actividad.convocados.length}/14'),
      children: [
        _titulo(context, 'Convocados'),
        if (actividad.convocados.isEmpty)
          const ListTile(title: Text('Todavía no hay nadie convocado.')),
        for (final id in actividad.convocados)
          _fila(context, id, 'Convocado', const [
            (_Accion.quitar, 'Quitar de la convocatoria'),
          ]),
        if (espera.isNotEmpty) ...[
          _titulo(context, 'Lista de espera'),
          for (final (puesto, id) in espera.indexed)
            _fila(context, id, 'Puesto ${puesto + 1}', [
              (_Accion.convocar, 'Convocar'),
              if (puesto > 0) (_Accion.subir, 'Subir en la lista'),
              if (puesto < espera.length - 1)
                (_Accion.bajar, 'Bajar en la lista'),
            ]),
        ],
        if (sinConvocar.isNotEmpty) ...[
          _titulo(context, 'Han dicho Voy, sin convocar'),
          for (final id in sinConvocar)
            _fila(context, id, 'Fuera de la lista', const [
              (_Accion.convocar, 'Convocar'),
            ]),
        ],
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cerrar'),
        ),
      ],
    );
  }
}
