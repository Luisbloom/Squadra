import 'package:squadra/agenda/panel_agenda.dart';
import 'package:squadra/agenda/servicio_agenda.dart';
import 'package:squadra/agenda/tira_jornada.dart';
import 'package:squadra/balance/panel_balance.dart';
import 'package:flutter/material.dart';
import 'package:squadra/comun/fecha.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/equipo/panel_equipo.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/gastos/panel_gastos.dart';
import 'package:squadra/gastos/servicio_gastos.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/formulario_temporada.dart';
import 'package:squadra/temporadas/marco_temporadas.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';
import 'package:squadra/temporadas/resumen_temporada.dart';
import 'package:squadra/temporadas/secciones_temporada.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';

class FichaTemporada extends StatefulWidget {
  const FichaTemporada({
    super.key,
    required this.usuarioId,
    required this.temporadaId,
    required this.alCaducar,
    this.servicio,
    this.servicioSecciones,
    this.servicioEquipo,
    this.servicioAgenda,
    this.servicioGastos,
    this.incorporacion = false,
  });
  final String usuarioId;
  final String temporadaId;
  final VoidCallback alCaducar;
  final ServicioTemporadas? servicio;
  final ServicioSecciones? servicioSecciones;
  final ServicioEquipo? servicioEquipo;
  final ServicioAgenda? servicioAgenda;
  final ServicioGastos? servicioGastos;
  final bool incorporacion;

  @override
  State<FichaTemporada> createState() => _FichaTemporadaState();
}

class _FichaTemporadaState extends State<FichaTemporada> {
  late final _servicio = widget.servicio ?? TemporadasSupabase();
  Future<Temporada>? _consulta;
  bool _gestionando = false;
  late String? _aviso = widget.incorporacion
      ? 'Ya formas parte del equipo.'
      : null;
  late SeccionTemporada _seccion = widget.incorporacion
      ? SeccionTemporada.miembros
      : SeccionTemporada.agenda;

  Future<Temporada> _leer() async {
    try {
      return await _servicio.leer(widget.usuarioId, widget.temporadaId);
    } catch (causa) {
      final error = interpretarErrorTemporada(causa);
      if (mounted && error is SesionCaducada) widget.alCaducar();
      throw error;
    }
  }

  // Sube con cada recarga para que los paneles vuelvan a leer sus datos.
  int _version = 0;

  void _recargar() => setState(() {
    _aviso = null;
    _consulta = null;
    _version++;
  });

  Future<void> _editar(Temporada temporada) async {
    if (_gestionando) return;
    setState(() => _gestionando = true);
    await abrirPantallaTemporada<String>(
      context,
      FormularioTemporada(
        usuarioId: widget.usuarioId,
        temporada: temporada,
        servicio: _servicio,
        alCaducar: widget.alCaducar,
      ),
    );
    if (!mounted) return;
    setState(() => _gestionando = false);
    _recargar();
  }

  Future<void> _archivar(Temporada temporada) async {
    if (_gestionando) return;
    setState(() {
      _gestionando = true;
      _aviso = null;
    });
    final archivar = !temporada.archivada;
    try {
      if (archivar) {
        final confirmado = await showDialog<bool>(
          context: context,
          useRootNavigator: false,
          builder: (context) => AlertDialog(
            title: const Text('¿Archivar temporada?'),
            content: const Text(
              'El equipo conservará el acceso de lectura. Puedes reactivarla cuando quieras.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Archivar'),
              ),
            ],
          ),
        );
        if (!mounted || confirmado != true) return;
      }
      await _servicio.archivar(widget.usuarioId, temporada.id, archivar);
      if (mounted) _recargar();
    } catch (causa) {
      if (!mounted) return;
      final error = interpretarErrorTemporada(causa);
      if (error is SesionCaducada) {
        widget.alCaducar();
      } else {
        setState(() {
          _aviso = error.mensaje;
          _consulta = null;
        });
      }
    } finally {
      if (mounted) setState(() => _gestionando = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Temporada>(
    future: _consulta ??= _leer(),
    builder: (context, respuesta) {
      final cargando = respuesta.connectionState != ConnectionState.done;
      final temporada = cargando ? null : respuesta.data;
      final datos = temporada?.datos;
      void elegir(SeccionTemporada seccion) =>
          setState(() => _seccion = seccion);
      return MarcoTemporadas(
        imagen: temporada?.archivada == true
            ? 'archivadas'
            : fotoSeccion(_seccion),
        lateral: temporada == null
            ? null
            : _MenuSecciones(seleccion: _seccion, alElegir: elegir),
        superior: temporada == null
            ? null
            : _TiraTemporada(
                key: ValueKey(('tira', temporada.id, _version)),
                cuenta: widget.usuarioId,
                temporada: temporada,
                servicio: widget.servicioAgenda,
                alPulsar: () => elegir(SeccionTemporada.agenda),
              ),
        derecha: temporada == null
            ? null
            : ResumenTemporada(
                key: ValueKey(('resumen', temporada.id, _version)),
                cuenta: widget.usuarioId,
                temporada: temporada,
                alIr: elegir,
                servicioAgenda: widget.servicioAgenda,
                servicioGastos: widget.servicioGastos,
                servicioEquipo: widget.servicioEquipo,
              ),
        detalle: temporada == null
            ? null
            : Wrap(
                spacing: 18,
                runSpacing: 6,
                children: [
                  _Dato(Icons.location_on_outlined, temporada.datos.sede),
                  _Dato(
                    Icons.calendar_month_outlined,
                    '${fechaCorta(temporada.datos.inicio)} – ${fechaCorta(temporada.datos.fin)}',
                  ),
                  _Dato(Icons.badge_outlined, temporada.nombreCargo),
                  if (temporada.archivada)
                    const _Dato(
                      Icons.inventory_2_outlined,
                      'Archivada · Solo lectura',
                    ),
                ],
              ),
        barraInferior: temporada != null
            ? NavigationBar(
                selectedIndex: _seccion.index,
                onDestinationSelected: (i) =>
                    elegir(SeccionTemporada.values[i]),
                destinations: [
                  for (final seccion in SeccionTemporada.values)
                    NavigationDestination(
                      icon: Icon(seccion.icono),
                      label: seccion.etiqueta,
                    ),
                ],
              )
            : null,
        accion: IconButton(
          onPressed: _gestionando || cargando ? null : _recargar,
          tooltip: 'Actualizar ficha',
          icon: const Icon(Icons.refresh),
        ),
        titulo: datos?.nombre ?? 'Ficha de temporada',
        subtitulo: datos?.equipo,
        alVolver: () => Navigator.maybePop(context),
        child: cargando
            ? const LinearProgressIndicator(
                semanticsLabel: 'Cargando temporada',
              )
            : temporada == null
            ? ErrorLecturaTemporada(
                interpretarErrorTemporada(respuesta.error!).mensaje,
                reintentar: _recargar,
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (temporada.datos.descripcion case final descripcion?
                      when descripcion.trim().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        descripcion,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(fontSize: 15),
                      ),
                    ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (temporada.esResponsable && !temporada.archivada)
                        FilledButton.icon(
                          onPressed: _gestionando
                              ? null
                              : () => _editar(temporada),
                          icon: const Icon(Icons.edit_outlined),
                          label: const Text('Editar temporada'),
                        ),
                      if (temporada.esResponsable)
                        TextButton.icon(
                          onPressed: _gestionando
                              ? null
                              : () => _archivar(temporada),
                          icon: Icon(
                            temporada.archivada
                                ? Icons.unarchive_outlined
                                : Icons.archive_outlined,
                          ),
                          label: Text(
                            temporada.archivada
                                ? 'Reactivar temporada'
                                : 'Archivar temporada',
                          ),
                        ),
                    ],
                  ),
                  if (_aviso != null)
                    Semantics(liveRegion: true, child: Text(_aviso!)),
                  const SizedBox(height: 20),
                  SeccionesTemporada(
                    temporadaId: temporada.id,
                    alCaducar: widget.alCaducar,
                    servicio: widget.servicioSecciones,
                    inicial: _seccion,
                    mostrarSelector: false,
                    alSeleccionar: (seccion) {
                      if (_seccion != seccion) {
                        setState(() => _seccion = seccion);
                      }
                    },
                    agenda: PanelAgenda(
                      key: ValueKey((widget.usuarioId, temporada.id)),
                      cuenta: widget.usuarioId,
                      temporada: temporada,
                      servicio: widget.servicioAgenda,
                      alCaducar: widget.alCaducar,
                      alActualizarFicha: _recargar,
                    ),
                    gastos: PanelGastos(
                      key: ValueKey((
                        'gastos',
                        widget.usuarioId,
                        temporada.id,
                        _version,
                      )),
                      cuenta: widget.usuarioId,
                      temporada: temporada,
                      servicio: widget.servicioGastos,
                      servicioEquipo: widget.servicioEquipo,
                      alCaducar: widget.alCaducar,
                      alActualizarFicha: _recargar,
                    ),
                    balance: PanelBalance(
                      key: ValueKey((
                        'balance',
                        widget.usuarioId,
                        temporada.id,
                        _version,
                      )),
                      cuenta: widget.usuarioId,
                      temporada: temporada,
                      servicio: widget.servicioGastos,
                      servicioEquipo: widget.servicioEquipo,
                      alCaducar: widget.alCaducar,
                    ),
                    miembros: PanelEquipo(
                      usuarioId: widget.usuarioId,
                      temporada: temporada,
                      servicio: widget.servicioEquipo,
                      alCaducar: widget.alCaducar,
                      alActualizar: _recargar,
                    ),
                  ),
                ],
              ),
      );
    },
  );
}

class _Dato extends StatelessWidget {
  const _Dato(this.icono, this.texto);
  final IconData icono;
  final String texto;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icono, size: 18),
      const SizedBox(width: 6),
      Flexible(child: Text(texto, style: const TextStyle(fontSize: 15))),
    ],
  );
}

/// Secciones de la temporada en un menú vertical, para portátil.
class _MenuSecciones extends StatelessWidget {
  const _MenuSecciones({required this.seleccion, required this.alElegir});
  final SeccionTemporada seleccion;
  final ValueChanged<SeccionTemporada> alElegir;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 4,
    children: [
      for (final seccion in SeccionTemporada.values)
        Semantics(
          selected: seccion == seleccion,
          button: true,
          child: Material(
            color: seccion == seleccion
                ? TemaSquadra.superficie
                : Colors.transparent,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
              side: seccion == seleccion
                  ? const BorderSide(color: TemaSquadra.borde)
                  : BorderSide.none,
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => alElegir(seccion),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  spacing: 12,
                  children: [
                    // Cada sección con su foto, como las historias de una liga.
                    Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: seccion == seleccion
                              ? TemaSquadra.accion
                              : TemaSquadra.borde,
                          width: 2,
                        ),
                      ),
                      child: CircleAvatar(
                        radius: 17,
                        backgroundColor: TemaSquadra.elevada,
                        backgroundImage: AssetImage(
                          'recursos/imagenes/${fotoSeccion(seccion)}.jpg',
                        ),
                      ),
                    ),
                    Flexible(
                      child: Text(
                        seccion.etiqueta,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: seccion == seleccion
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: seccion == seleccion
                              ? TemaSquadra.tinta
                              : TemaSquadra.tenue,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
    ],
  );
}

/// Foto de cada sección en `recursos/imagenes`.
String fotoSeccion(SeccionTemporada seccion) => switch (seccion) {
  SeccionTemporada.agenda => 'agenda',
  SeccionTemporada.gastos => 'gastos',
  SeccionTemporada.balance => 'balance',
  SeccionTemporada.documentos => 'documentos',
  SeccionTemporada.miembros => 'miembros',
};

/// La tira de jornada de esta temporada, sobre las columnas.
class _TiraTemporada extends StatefulWidget {
  const _TiraTemporada({
    super.key,
    required this.cuenta,
    required this.temporada,
    required this.alPulsar,
    this.servicio,
  });

  final String cuenta;
  final Temporada temporada;
  final VoidCallback alPulsar;
  final ServicioAgenda? servicio;

  @override
  State<_TiraTemporada> createState() => _TiraTemporadaState();
}

class _TiraTemporadaState extends State<_TiraTemporada> {
  late final _citas = (widget.servicio ?? AgendaSupabase())
      .listar(widget.cuenta, widget.temporada.id)
      .then(
        (actividades) => citasPendientes([
          for (final a in actividades)
            (actividad: a, temporada: null, id: widget.temporada.id),
        ], DateTime.now()),
      );

  @override
  Widget build(BuildContext context) => FutureBuilder<List<CitaJornada>>(
    future: _citas,
    // La agenda ya avisa si la lectura falla; la tira solo acompaña.
    builder: (context, respuesta) => TiraJornada(
      citas: (respuesta.data ?? const []).take(12).toList(),
      alPulsar: (_) => widget.alPulsar(),
    ),
  );
}
