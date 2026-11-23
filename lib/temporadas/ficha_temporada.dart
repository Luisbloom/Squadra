import 'package:squadra/agenda/panel_agenda.dart';
import 'package:squadra/agenda/servicio_agenda.dart';
import 'package:flutter/material.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/equipo/panel_equipo.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/formulario_temporada.dart';
import 'package:squadra/temporadas/marco_temporadas.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';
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
    this.incorporacion = false,
  });
  final String usuarioId;
  final String temporadaId;
  final VoidCallback alCaducar;
  final ServicioTemporadas? servicio;
  final ServicioSecciones? servicioSecciones;
  final ServicioEquipo? servicioEquipo;
  final ServicioAgenda? servicioAgenda;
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

  void _recargar() => setState(() {
    _aviso = null;
    _consulta = null;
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
      final fecha = MaterialLocalizations.of(context).formatCompactDate;
      return MarcoTemporadas(
        imagen: temporada?.archivada == true
            ? 'archivadas'
            : switch (_seccion) {
                SeccionTemporada.agenda => 'agenda',
                SeccionTemporada.miembros => 'plantilla',
                SeccionTemporada.gastos => 'gastos',
                SeccionTemporada.documentos => 'documentos',
              },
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
                  Wrap(
                    spacing: 24,
                    runSpacing: 8,
                    children: [
                      _Dato(Icons.location_on_outlined, temporada.datos.sede),
                      _Dato(
                        Icons.calendar_month_outlined,
                        '${fecha(temporada.datos.inicio)} – ${fecha(temporada.datos.fin)}',
                      ),
                      _Dato(Icons.badge_outlined, temporada.nombreCargo),
                    ],
                  ),
                  if (temporada.datos.descripcion case final descripcion?
                      when descripcion.trim().isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 15),
                      child: Text(descripcion),
                    ),
                  if (temporada.archivada)
                    const Padding(
                      padding: EdgeInsets.only(top: 16),
                      child: _Dato(
                        Icons.inventory_2_outlined,
                        'Archivada · Solo lectura',
                      ),
                    ),
                  const SizedBox(height: 12),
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
                      IconButton(
                        onPressed: _gestionando ? null : _recargar,
                        tooltip: 'Actualizar ficha',
                        icon: const Icon(Icons.refresh),
                      ),
                    ],
                  ),
                  if (_aviso != null)
                    Semantics(liveRegion: true, child: Text(_aviso!)),
                  const Divider(height: 36),
                  SeccionesTemporada(
                    temporadaId: temporada.id,
                    alCaducar: widget.alCaducar,
                    servicio: widget.servicioSecciones,
                    inicial: _seccion,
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
      Icon(icono, size: 19, color: TemaSquadra.hielo),
      const SizedBox(width: 8),
      Flexible(child: Text(texto)),
    ],
  );
}
