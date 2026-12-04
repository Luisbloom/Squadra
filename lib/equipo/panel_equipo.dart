import 'dart:async';

import 'package:squadra/agenda/actividad.dart';
import 'package:squadra/agenda/proximo_partido.dart';
import 'package:squadra/agenda/servicio_agenda.dart';
import 'package:squadra/comun/lectura.dart';
import 'package:squadra/tema/marco_club.dart';
import 'package:squadra/plantilla/carta_jugador.dart';
import 'package:squadra/equipo/pista_plantilla.dart';
import 'package:flutter/material.dart';
import 'package:squadra/comun/fecha.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/equipo/formulario_invitacion.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/marco_temporadas.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';

class PanelEquipo extends StatefulWidget {
  const PanelEquipo({
    super.key,
    required this.usuarioId,
    required this.temporada,
    required this.alCaducar,
    required this.alActualizar,
    this.servicio,
    this.servicioAgenda,
  });

  final String usuarioId;
  final Temporada temporada;
  final VoidCallback alCaducar;
  final VoidCallback alActualizar;
  final ServicioEquipo? servicio;
  final ServicioAgenda? servicioAgenda;

  @override
  State<PanelEquipo> createState() => _PanelEquipoState();
}

enum _VistaPlantilla { partido, equipo, invitaciones }

class _PanelEquipoState extends State<PanelEquipo> {
  late final _servicio = widget.servicio ?? EquipoSupabase();
  _VistaPlantilla? _vista;
  late final _agenda = widget.servicioAgenda ?? AgendaSupabase();
  StreamSubscription<EventoAgenda>? _cambiosAgenda;
  Timer? _reconexion;
  late Future<List<Actividad>> _actividades = _leerAgenda();
  late Future<Actividad?> _partido = _partidoDe(_actividades);
  Future<List<Actividad>> _leerAgenda([Set<String>? solo]) => _leer(() async {
    if (widget.temporada.archivada) return const [];
    return _agenda.listar(widget.usuarioId, widget.temporada.id, solo: solo);
  });
  Future<Actividad?> _partidoDe(Future<List<Actividad>> actividades) =>
      actividades.then((a) => partidoParaAlineacion(a, DateTime.now()));
  @override
  void initState() {
    super.initState();
    if (!widget.temporada.archivada) _escuchar();
  }

  void _escuchar() {
    _reconexion = null;
    _cambiosAgenda?.cancel();
    _cambiosAgenda = _agenda
        .vigilar(widget.usuarioId, widget.temporada.id)
        .listen(
          (evento) {
            if (!mounted) return;
            if (evento == EventoAgenda.desconectada) return _alDesconectar();
            _reconexion?.cancel();
            _reconexion = null;
            final previas = _actividades;
            setState(() {
              _actividades = switch (evento.actividad) {
                // Tras un «Voy» basta con releer esa actividad.
                final id? =>
                  previas
                      .then(
                        (lista) async =>
                            conCambios(lista, {id}, await _leerAgenda({id})),
                      )
                      .catchError(
                        (Object _) => _leerAgenda(),
                        test: (error) => error is! SesionCaducada,
                      ),
                null => _leerAgenda(),
              };
              _partido = _partidoDe(_actividades);
            });
          },
          onError: (Object error) {
            if (!mounted) return;
            if (error is SesionCaducada) return widget.alCaducar();
            _alDesconectar();
          },
        );
  }

  // El SDK reintenta los cortes de red; un canal cerrado del todo necesita
  // una suscripción nueva. Al volver, «conectada» relee la agenda.
  void _alDesconectar() {
    if (mounted) _reconexion ??= Timer(const Duration(seconds: 10), _escuchar);
  }

  @override
  void dispose() {
    _reconexion?.cancel();
    _cambiosAgenda?.cancel();
    super.dispose();
  }

  late final Future<List<MiembroEquipo>> _miembros = _leer(
    () => _servicio.miembros(widget.usuarioId, widget.temporada.id),
  );

  late final _invitaciones = _leer(
    () => _servicio.invitaciones(widget.usuarioId, widget.temporada.id),
  );

  // Sin estadísticas las cartas siguen saliendo, en plata.
  late final Future<Map<String, EstadisticasCarta>> _estadisticas = Future.sync(
    () => _servicio.estadisticas(widget.usuarioId, widget.temporada.id),
  ).then((v) => v, onError: (_) => const <String, EstadisticasCarta>{});

  /// Las cartas de la plantilla.
  late final _cartas = _miembros.then(
    (miembros) async => porOrdenDeAlta(
      cartasDelEquipo(
        miembros,
        escudo: widget.temporada.escudo,
        estadisticas: await _estadisticas,
      ),
      miembros,
    ),
  );
  bool _gestionando = false;
  bool get _permiteCambios =>
      widget.temporada.esResponsable && !widget.temporada.archivada;

  Future<T> _leer<T>(Future<T> Function() consulta) async {
    try {
      return await consulta();
    } catch (causa) {
      final error = interpretarErrorEquipo(causa);
      if (mounted && error is SesionCaducada) widget.alCaducar();
      throw error;
    }
  }

  Future<void> _gestionar(
    Future<void> Function() abrir, {
    bool enArchivada = false,
  }) async {
    final permitido = enArchivada
        ? widget.temporada.esResponsable
        : _permiteCambios;
    if (_gestionando || !permitido) return;
    setState(() => _gestionando = true);
    try {
      await abrir();
    } finally {
      if (mounted) {
        setState(() => _gestionando = false);
        widget.alActualizar();
      }
    }
  }

  Future<void> _invitar() => _gestionar(
    () => abrirPanel<void>(
      context,
      FormularioInvitacion.crear(
        usuarioId: widget.usuarioId,
        temporada: widget.temporada,
        servicio: _servicio,
        alCaducar: widget.alCaducar,
      ),
    ),
  );

  Future<void> _cambiarCargo(MiembroEquipo miembro) => _gestionar(
    () => showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (_) => _ConfirmarGestion(
        titulo: 'Cambiar cargo',
        detalle: miembro.nombre,
        cargoActual: miembro.cargo,
        alCaducar: widget.alCaducar,
        guardar: (cargo) => _servicio.cambiarCargo(
          widget.usuarioId,
          widget.temporada.id,
          miembro.usuarioId,
          cargo!,
        ),
      ),
    ),
  );

  // También en temporadas archivadas: sin ceder el cargo, el responsable no
  // podría eliminar su cuenta.
  Future<void> _cederResponsable(MiembroEquipo miembro) => _gestionar(
    enArchivada: true,
    () => showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (_) => _ConfirmarGestion(
        titulo: '¿Ceder el cargo de responsable?',
        detalle:
            '${miembro.nombre} pasará a ser responsable y tú pasarás a '
            '${nombreCargoEquipo(miembro.cargo).toLowerCase()}. Ya no podrás '
            'administrar el equipo, salvo que te devuelva el cargo.',
        accion: 'Ceder el cargo',
        alCaducar: widget.alCaducar,
        guardar: (_) => _servicio.cederResponsable(
          widget.usuarioId,
          widget.temporada.id,
          miembro.usuarioId,
        ),
      ),
    ),
  );

  Future<void> _revocar(InvitacionEquipo invitacion) => _gestionar(
    () => showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (_) => _ConfirmarGestion(
        titulo: '¿Revocar invitación?',
        detalle:
            '${invitacion.correo} ya no podrá usar este código para unirse al equipo.',
        alCaducar: widget.alCaducar,
        guardar: (_) => _servicio.revocar(
          widget.usuarioId,
          widget.temporada.id,
          invitacion.id,
        ),
      ),
    ),
  );

  Widget _lista<T>(
    Future<List<T>> consulta,
    String etiqueta,
    String vacio,
    Widget Function(T) fila,
  ) => Lectura<List<T>>(
    clave: ('equipo', etiqueta, widget.usuarioId, widget.temporada.id),
    futuro: consulta,
    cargando: LinearProgressIndicator(semanticsLabel: 'Cargando $etiqueta'),
    error: (error) => ErrorLecturaTemporada(
      interpretarErrorEquipo(error).mensaje,
      reintentar: widget.alActualizar,
    ),
    datos: (elementos) {
      if (elementos.isEmpty) return Text(vacio);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final elemento in elementos) ...[
            const Divider(height: 1),
            fila(elemento),
          ],
        ],
      );
    },
  );

  Widget _miembro(MiembroEquipo miembro) {
    final propio = miembro.usuarioId == widget.usuarioId;
    final editable =
        _permiteCambios &&
        !propio &&
        !miembro.eliminado &&
        miembro.cargo != 'responsable';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          CircleAvatar(
            radius: 19,
            backgroundColor: TemaSquadra.tonoPersona(miembro.usuarioId).$1,
            foregroundColor: TemaSquadra.tonoPersona(miembro.usuarioId).$2,
            child: ExcludeSemantics(
              child: Text(
                miembro.nombre.characters.firstOrNull?.toUpperCase() ?? '·',
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  propio ? '${miembro.nombre} · Tú' : miembro.nombre,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  '${nombreCargoEquipo(miembro.cargo)} · ${nombreRolEquipo(miembro.cargo)}',
                ),
              ],
            ),
          ),
          if (_puedeEditarFicha(miembro) && !miembro.eliminado)
            IconButton(
              onPressed: _gestionando ? null : () => _editarFicha(miembro),
              tooltip: 'Editar ficha de ${miembro.nombre}',
              icon: const Icon(Icons.badge_outlined),
            ),
          if (editable)
            IconButton(
              onPressed: _gestionando ? null : () => _cambiarCargo(miembro),
              tooltip: 'Cambiar cargo de ${miembro.nombre}',
              icon: const Icon(Icons.manage_accounts_outlined),
            ),
          if (widget.temporada.esResponsable && !propio && !miembro.eliminado)
            IconButton(
              onPressed: _gestionando ? null : () => _cederResponsable(miembro),
              tooltip: 'Ceder el cargo de responsable a ${miembro.nombre}',
              icon: const Icon(Icons.workspace_premium_outlined),
            ),
        ],
      ),
    );
  }

  Widget _invitacion(InvitacionEquipo invitacion) {
    final fecha = fechaCorta(invitacion.caducaEl);
    final estado = switch (invitacion.estado) {
      'pendiente' => 'Pendiente · Caduca el $fecha',
      'caducada' => 'Caducada el $fecha',
      'revocada' => 'Revocada',
      'aceptada' => 'Aceptada',
      _ => invitacion.estado,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  invitacion.correo,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text('${nombreCargoEquipo(invitacion.cargo)} · $estado'),
              ],
            ),
          ),
          if (_permiteCambios && invitacion.estado == 'pendiente')
            IconButton(
              onPressed: _gestionando ? null : () => _revocar(invitacion),
              tooltip: 'Revocar invitación a ${invitacion.correo}',
              icon: const Icon(Icons.link_off_outlined),
            ),
        ],
      ),
    );
  }

  /// Responsable, capitán y entrenador cambian la alineación mientras la
  /// temporada no esté archivada.
  bool get _alineable => widget.temporada.puedeEscribir;
  (String, String)? _avisoAlineacion;

  Future<void> _alinear(
    String partido,
    Future<void> Function() cambio,
    String hecho,
  ) async {
    if (_gestionando) return;
    setState(() {
      _gestionando = true;
      _avisoAlineacion = null;
    });
    try {
      await cambio();
      if (!mounted) return;
      setState(() {
        _avisoAlineacion = (partido, hecho);
        _partido = _partidoDe(_actividades = _leerAgenda());
      });
    } catch (causa) {
      if (!mounted) return;
      final error = interpretarErrorEquipo(causa);
      if (error is SesionCaducada) {
        widget.alCaducar();
        return;
      }
      setState(() => _avisoAlineacion = (partido, error.mensaje));
      // Otro cambio pudo llegar antes: se vuelve a leer lo que hay.
      if (error is TemporadaSoloLectura) {
        widget.alActualizar();
      } else {
        setState(() {
          _partido = _partidoDe(_actividades = _leerAgenda());
        });
      }
    } finally {
      if (mounted) setState(() => _gestionando = false);
    }
  }

  Future<void> _cambiar(
    String partido,
    MiembroEquipo jugador,
    String? puesto, {
    MiembroEquipo? por,
  }) {
    final nombrePuesto = abreviaturaPosicion(puesto, 'jugador');
    return _alinear(
      partido,
      () => _servicio.cambiarAlineacion(
        widget.usuarioId,
        widget.temporada.id,
        jugador.usuarioId,
        puesto,
        por: por?.usuarioId,
        partido: partido,
      ),
      puesto == null
          ? '${jugador.nombre}, al banquillo.'
          : por == null
          ? '${jugador.nombre} juega de $nombrePuesto.'
          : jugador.puesto == null
          ? 'Cambio: entra ${jugador.nombre} por ${por.nombre}.'
          : '${jugador.nombre} y ${por.nombre} se cambian el puesto.',
    );
  }

  Future<void> _completar(String partido) => _alinear(partido, () async {
    final puestos = await _servicio.completarAlineacion(
      widget.usuarioId,
      widget.temporada.id,
      partido: partido,
    );
    if (puestos == 0) {
      throw const ErrorCuenta('No hay suplentes para esos puestos.');
    }
  }, 'Alineación completada con los suplentes de cada posición.');

  /// Los de [puesto] primero: son los cambios naturales.
  List<MiembroEquipo> _porAfinidad(List<MiembroEquipo> lista, String? puesto) =>
      [...lista]..sort(
        (a, b) => (a.posicion == puesto ? 0 : 1).compareTo(
          b.posicion == puesto ? 0 : 1,
        ),
      );

  String _detalle(MiembroEquipo m) => [
    if (m.posicion != null) abreviaturaPosicion(m.posicion, m.cargo),
    if (m.dorsal != null) 'dorsal ${m.dorsal}',
  ].join(' · ');

  Future<void> _hoja(String titulo, String? nota, List<Widget> opciones) =>
      showModalBottomSheet<void>(
        context: context,
        useRootNavigator: false,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (hoja) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(hoja).height * .8,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TituloHoja(titulo, nota: nota, tamano: 26),
                  const SizedBox(height: 8),
                  ...opciones,
                ],
              ),
            ),
          ),
        ),
      );

  Widget _opcion(
    IconData icono,
    String texto,
    String? detalle,
    VoidCallback accion,
  ) => Builder(
    builder: (contexto) => ListTile(
      leading: Icon(icono),
      title: Text(texto),
      subtitle: detalle == null || detalle.isEmpty ? null : Text(detalle),
      onTap: () {
        Navigator.pop(contexto);
        accion();
      },
    ),
  );

  Widget _seccionHoja(String texto) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 2),
    child: Text(
      texto.toUpperCase(),
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        letterSpacing: .6,
        color: TemaSquadra.tenue,
      ),
    ),
  );

  void _opciones(
    String partido,
    MiembroEquipo m,
    ({
      List<MiembroEquipo> titulares,
      List<MiembroEquipo> suplentes,
      List<String> libres,
    })
    datos,
  ) {
    final enPista = m.puesto != null;
    final tecnico = m.cargo == 'entrenador';
    _hoja(
      m.nombre,
      tecnico
          ? 'Cuerpo técnico'
          : enPista
          ? 'Titular de ${abreviaturaPosicion(m.puesto, 'jugador')}'
                '${fueraDePosicion(m) != null ? ' (fuera de su posición)' : ''}'
          : 'En el banquillo',
      [
        if (enPista) ...[
          _seccionHoja('Cambiar por'),
          if (datos.suplentes.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('No hay suplentes en el banquillo.'),
            ),
          for (final s in _porAfinidad(datos.suplentes, m.puesto))
            _opcion(
              Icons.swap_vert,
              'Entra ${s.nombre}',
              _detalle(s),
              () => _cambiar(partido, s, m.puesto, por: m),
            ),
          _seccionHoja('Otras acciones'),
          _opcion(
            Icons.event_seat_outlined,
            'Mandar al banquillo',
            null,
            () => _cambiar(partido, m, null),
          ),
        ] else if (!tecnico) ...[
          _seccionHoja('Sacar a la pista'),
          for (final puesto in datos.libres.toSet())
            _opcion(
              Icons.add_circle_outline,
              'Puesto libre de ${abreviaturaPosicion(puesto, 'jugador')}',
              null,
              () => _cambiar(partido, m, puesto),
            ),
          for (final t in datos.titulares.where(
            (t) => t.posicion == m.posicion || t.puesto == m.posicion,
          ))
            _opcion(
              Icons.swap_vert,
              'En lugar de ${t.nombre}',
              'Juega de ${abreviaturaPosicion(t.puesto, 'jugador')}',
              () => _cambiar(partido, m, t.puesto, por: t),
            ),
          for (final t in datos.titulares.where(
            (t) => t.posicion != m.posicion && t.puesto != m.posicion,
          ))
            _opcion(
              Icons.swap_vert,
              'En lugar de ${t.nombre}',
              'Juega de ${abreviaturaPosicion(t.puesto, 'jugador')}',
              () => _cambiar(partido, m, t.puesto, por: t),
            ),
        ],
        if (_puedeEditarFicha(m)) ...[
          _seccionHoja('Ficha'),
          _opcion(
            Icons.badge_outlined,
            'Editar posición y dorsal',
            _detalle(m),
            () => _editarFicha(m),
          ),
        ],
      ],
    );
  }

  void _elegirParaHueco(
    String partido,
    String puesto,
    ({
      List<MiembroEquipo> titulares,
      List<MiembroEquipo> suplentes,
      List<String> libres,
    })
    datos,
  ) => _hoja(
    'Puesto de ${abreviaturaPosicion(puesto, 'jugador')}',
    'Elige quién sale a la pista',
    [
      if (datos.suplentes.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 8),
          child: Text('No hay suplentes en el banquillo.'),
        ),
      for (final s in _porAfinidad(datos.suplentes, puesto))
        _opcion(
          Icons.add_circle_outline,
          s.nombre,
          _detalle(s),
          () => _cambiar(partido, s, puesto),
        ),
    ],
  );

  bool _puedeEditarFicha(MiembroEquipo miembro) =>
      !widget.temporada.archivada &&
      (widget.temporada.esResponsable || miembro.usuarioId == widget.usuarioId);

  Future<void> _editarFicha(MiembroEquipo miembro) async {
    if (_gestionando || !_puedeEditarFicha(miembro)) return;
    setState(() => _gestionando = true);
    try {
      await showDialog<void>(
        context: context,
        useRootNavigator: false,
        builder: (_) => EditorFicha(
          miembro: miembro,
          alCaducar: widget.alCaducar,
          guardar: (posicion, dorsal) => _servicio.cambiarFicha(
            widget.usuarioId,
            widget.temporada.id,
            miembro.usuarioId,
            posicion: posicion,
            dorsal: dorsal,
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _gestionando = false);
        widget.alActualizar();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cabecera = Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        const TituloHoja('Plantilla'),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          children: [
            if (_permiteCambios)
              FilledButton.icon(
                onPressed: _gestionando ? null : _invitar,
                icon: const Icon(Icons.person_add_alt_1_outlined),
                label: const Text('Invitar al equipo'),
              ),
            IconButton(
              onPressed: _gestionando ? null : widget.alActualizar,
              tooltip: 'Actualizar equipo',
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
      ],
    );
    Widget dibujarEquipo(
      Actividad partido,
    ) => Lectura<List<(MiembroEquipo, DatosCarta)>>(
      clave: ('quinteto', widget.usuarioId, widget.temporada.id),
      futuro: _cartas,
      cargando: const LinearProgressIndicator(),
      error: (_) => ErrorLecturaTemporada(
        'No se pudo cargar la plantilla.',
        reintentar: widget.alActualizar,
      ),
      datos: (cartas) {
        final seleccion = cartasDelPartido(cartas, partido);
        if (seleccion.isEmpty) {
          return const Text('Todavía no hay convocados para este partido.');
        }
        final (:pista, :banquillo, :libres) = alinear(seleccion);
        // El cuerpo técnico no juega: va aparte y no cuenta como jugador.
        final suplentes = [
          for (final b in banquillo)
            if (b.$1.cargo != 'entrenador') b,
        ];
        final tecnicos = [
          for (final b in banquillo)
            if (b.$1.cargo == 'entrenador') b,
        ];
        const plazasBanquillo = maximoEnActa - jugadoresEnPista;
        final alineable = _alineable;
        // Quien puede cambiar la alineación abre las opciones de cualquier
        // carta; los demás, solo la ficha que pueden editar.
        bool pulsable(MiembroEquipo m) => alineable || _puedeEditarFicha(m);
        final datosAlineacion = (
          titulares: [for (final p in pista) p.$1],
          suplentes: [for (final s in suplentes) s.$1],
          libres: [for (final l in libres) l.$1],
        );
        void abrir(MiembroEquipo m) => alineable
            ? _opciones(partido.id, m, datosAlineacion)
            : _editarFicha(m);
        Widget cartaBanquillo((MiembroEquipo, DatosCarta) c, double ancho) =>
            CartaArrastrable(
              miembro: c.$1,
              datos: c.$2,
              ancho: ancho,
              alPulsar: pulsable(c.$1) ? () => abrir(c.$1) : null,
              arrastrable: alineable && c.$1.cargo != 'entrenador',
            );
        final completable =
            alineable &&
            libres.any((l) => suplentes.any((s) => s.$1.posicion == l.$1));
        // Soltar una carta de la pista en el banquillo la manda al banquillo.
        Widget banco(double ancho) => DragTarget<MiembroEquipo>(
          onWillAcceptWithDetails: (d) => alineable && d.data.puesto != null,
          onAcceptWithDetails: (d) => _cambiar(partido.id, d.data, null),
          builder: (context, candidatos, _) => AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: candidatos.isNotEmpty
                    ? TemaSquadra.acento
                    : Colors.transparent,
                width: 2,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 10,
              children: [
                TituloHoja(
                  'Banquillo',
                  nota: alineable
                      ? '${suplentes.length} de $plazasBanquillo suplentes · '
                            'arrastra una carta a la pista para hacer un cambio'
                      : '${suplentes.length} de $plazasBanquillo suplentes',
                  tamano: 22,
                ),
                Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final s in suplentes) cartaBanquillo(s, ancho),
                    for (var i = suplentes.length; i < plazasBanquillo; i++)
                      HuecoVacio(abreviatura: 'SUP', ancho: ancho),
                  ],
                ),
              ],
            ),
          ),
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            Wrap(
              spacing: 28,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                _Recuento('En pista', pista.length, jugadoresEnPista),
                _Recuento(
                  'Convocados',
                  partido.convocados.length,
                  maximoEnActa,
                ),
                if (completable)
                  OutlinedButton.icon(
                    onPressed: _gestionando
                        ? null
                        : () => _completar(partido.id),
                    icon: const Icon(Icons.auto_fix_high_outlined),
                    label: const Text('Completar alineación'),
                  ),
              ],
            ),
            if (_avisoAlineacion case (final id, final aviso)
                when id == partido.id)
              Semantics(liveRegion: true, child: Text(aviso)),
            PistaPlantilla(
              pista: pista,
              libres: libres,
              puedeEditar: pulsable,
              alPulsar: abrir,
              alPulsarHueco: alineable
                  ? (puesto) =>
                        _elegirParaHueco(partido.id, puesto, datosAlineacion)
                  : null,
              alSoltar: alineable
                  ? (jugador, puesto, por) =>
                        _cambiar(partido.id, jugador, puesto, por: por)
                  : null,
            ),
            banco(76),
            if (tecnicos.isNotEmpty) ...[
              const TituloHoja('Cuerpo técnico', tamano: 22),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [for (final t in tecnicos) cartaBanquillo(t, 76)],
              ),
            ],
          ],
        );
      },
    );
    final quinteto = FutureBuilder<Actividad?>(
      future: _partido,
      builder: (context, estado) {
        if (estado.connectionState != ConnectionState.done &&
            !estado.hasData &&
            _vista == null) {
          return const LinearProgressIndicator();
        }
        final partido = estado.data;
        final vista =
            _vista ??
            (partido == null || partido.convocados.isEmpty
                ? _VistaPlantilla.equipo
                : _VistaPlantilla.partido);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Wrap(
              spacing: 8,
              children: [
                for (final (opcion, nombre) in [
                  if (!widget.temporada.archivada)
                    (_VistaPlantilla.partido, 'Próximo partido'),
                  (_VistaPlantilla.equipo, 'Equipo completo'),
                  if (widget.temporada.esResponsable)
                    (_VistaPlantilla.invitaciones, 'Invitaciones'),
                ])
                  ChoiceChip(
                    label: Text(nombre),
                    selected: vista == opcion,
                    onSelected: (_) => setState(() => _vista = opcion),
                  ),
              ],
            ),
            if (estado.hasError && vista != _VistaPlantilla.invitaciones)
              ErrorLecturaTemporada(
                'No se pudo cargar la convocatoria.',
                reintentar: widget.alActualizar,
              ),
            if (vista == _VistaPlantilla.equipo)
              _lista(
                _miembros,
                'miembros',
                'No hay miembros visibles.',
                _miembro,
              )
            else if (vista == _VistaPlantilla.invitaciones)
              _lista(
                _invitaciones,
                'invitaciones',
                'Aún no hay invitaciones para esta temporada.',
                _invitacion,
              )
            else if (partido != null) ...[
              TituloHoja(
                partido.titulo,
                nota: '${fechaCorta(partido.fecha)} · ${partido.inicio}',
                tamano: 24,
              ),
              dibujarEquipo(partido),
            ] else if (!estado.hasError)
              const Text('No hay próximos partidos programados.'),
          ],
        );
      },
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [cabecera, quinteto],
    );
  }
}

class _ConfirmarGestion extends StatefulWidget {
  const _ConfirmarGestion({
    required this.titulo,
    required this.detalle,
    required this.guardar,
    required this.alCaducar,
    this.cargoActual,
    this.accion = 'Revocar',
  });
  final String titulo;
  final String accion;
  final String detalle;
  final String? cargoActual;
  final Future<void> Function(String?) guardar;
  final VoidCallback alCaducar;

  @override
  State<_ConfirmarGestion> createState() => _ConfirmarGestionState();
}

class _ConfirmarGestionState extends State<_ConfirmarGestion> {
  late String? _cargo = widget.cargoActual;
  bool _guardando = false;
  ErrorCuenta? _error;

  Future<void> _guardar() async {
    if (_guardando || _error is TemporadaSoloLectura) return;
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await widget.guardar(_cargo);
      if (mounted) Navigator.pop(context);
    } catch (causa) {
      if (!mounted) return;
      final error = interpretarErrorEquipo(causa);
      if (error is SesionCaducada) {
        widget.alCaducar();
      } else {
        setState(() {
          _error = error;
          _guardando = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final permiteGuardar = !_guardando && _error is! TemporadaSoloLectura;
    return PopScope(
      canPop: !_guardando,
      child: AlertDialog(
        scrollable: true,
        title: Text(widget.titulo),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            Text(widget.detalle),
            if (_cargo case final String cargo)
              SelectorCargo(
                valor: cargo,
                alCambiar: permiteGuardar
                    ? (nuevo) => setState(() => _cargo = nuevo!)
                    : null,
              ),
            if (_error case final error?)
              Semantics(liveRegion: true, child: Text(error.mensaje)),
            if (_guardando)
              const LinearProgressIndicator(semanticsLabel: 'Guardando cambio'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _guardando ? null : () => Navigator.pop(context),
            child: Text(
              _error is TemporadaSoloLectura ? 'Volver al equipo' : 'Cancelar',
            ),
          ),
          if (_error is! TemporadaSoloLectura)
            FilledButton(
              onPressed:
                  !permiteGuardar ||
                      _cargo != null && _cargo == widget.cargoActual
                  ? null
                  : _guardar,
              child: Text(_cargo == null ? widget.accion : 'Guardar cargo'),
            ),
        ],
      ),
    );
  }
}

/// Cifra de marcador con su tope: «3/5».
class _Recuento extends StatelessWidget {
  const _Recuento(this.etiqueta, this.valor, this.maximo);
  final String etiqueta;
  final int valor, maximo;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$etiqueta: $valor de $maximo',
    excludeSemantics: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          etiqueta.toUpperCase(),
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: .6,
            color: TemaSquadra.tenue,
          ),
        ),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '$valor',
                style: TextStyle(
                  color: valor > maximo
                      ? TemaSquadra.negativo
                      : TemaSquadra.colorPlantilla,
                ),
              ),
              TextSpan(
                text: '/$maximo',
                style: const TextStyle(color: TemaSquadra.tenue),
              ),
            ],
          ),
          style: const TextStyle(
            fontFamily: TemaSquadra.marcador,
            fontWeight: FontWeight.w600,
            fontSize: 40,
            height: 1,
            fontFeatures: TemaSquadra.cifras,
          ),
        ),
      ],
    ),
  );
}
