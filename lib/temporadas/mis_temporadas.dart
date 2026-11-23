import 'package:squadra/agenda/servicio_agenda.dart';
import 'package:flutter/material.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/equipo/formulario_invitacion.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/gastos/servicio_gastos.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/comun/fecha.dart';
import 'package:squadra/tema/marco_club.dart';
import 'package:squadra/temporadas/ficha_temporada.dart';
import 'package:squadra/temporadas/formulario_temporada.dart';
import 'package:squadra/temporadas/marco_temporadas.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';
import 'package:squadra/temporadas/secciones_temporada.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';

class MisTemporadas extends StatefulWidget {
  const MisTemporadas({
    super.key,
    required this.usuarioId,
    this.correo = '',
    required this.alCaducar,
    required this.alPerfil,
    this.servicio,
    this.servicioSecciones,
    this.servicioEquipo,
    this.servicioAgenda,
    this.servicioGastos,
  });
  final String usuarioId;
  final String correo;
  final VoidCallback alCaducar;
  final VoidCallback alPerfil;
  final ServicioTemporadas? servicio;
  final ServicioSecciones? servicioSecciones;
  final ServicioEquipo? servicioEquipo;
  final ServicioAgenda? servicioAgenda;
  final ServicioGastos? servicioGastos;

  @override
  State<MisTemporadas> createState() => _MisTemporadasState();
}

class _MisTemporadasState extends State<MisTemporadas> {
  late final _servicio = widget.servicio ?? TemporadasSupabase();
  Future<List<Temporada>>? _consulta;
  bool _abriendo = false;

  Future<List<Temporada>> _listar() async {
    try {
      return await _servicio.listar(widget.usuarioId);
    } catch (causa) {
      final error = interpretarErrorTemporada(causa);
      if (mounted && error is SesionCaducada) widget.alCaducar();
      throw error;
    }
  }

  void _recargar() => setState(() {
    _consulta = null;
  });

  Future<void> _abrir({String? temporadaId, bool unirse = false}) async {
    if (_abriendo) return;
    _abriendo = true;
    try {
      if (temporadaId == null) {
        temporadaId = await abrirPantallaTemporada<String>(
          context,
          unirse
              ? FormularioInvitacion.unirse(
                  usuarioId: widget.usuarioId,
                  correoCuenta: widget.correo,
                  alPerfil: () {
                    Navigator.of(context).pop();
                    widget.alPerfil();
                  },
                  alCaducar: widget.alCaducar,
                  servicio: widget.servicioEquipo,
                )
              : FormularioTemporada(
                  usuarioId: widget.usuarioId,
                  alCaducar: widget.alCaducar,
                  servicio: _servicio,
                ),
        );
        if (!mounted || temporadaId == null) return;
      }
      await abrirPantallaTemporada<void>(
        context,
        FichaTemporada(
          usuarioId: widget.usuarioId,
          temporadaId: temporadaId,
          alCaducar: widget.alCaducar,
          servicio: _servicio,
          servicioSecciones: widget.servicioSecciones,
          servicioEquipo: widget.servicioEquipo,
          servicioAgenda: widget.servicioAgenda,
          servicioGastos: widget.servicioGastos,
          incorporacion: unirse,
        ),
      );
      if (mounted) _recargar();
    } finally {
      _abriendo = false;
    }
  }

  @override
  Widget build(BuildContext context) => MarcoTemporadas(
    titulo: 'Mis temporadas',
    alPerfil: widget.alPerfil,
    child: FutureBuilder<List<Temporada>>(
      future: _consulta ??= _listar(),
      builder: (context, respuesta) {
        if (respuesta.connectionState != ConnectionState.done) {
          return const LinearProgressIndicator(
            semanticsLabel: 'Cargando temporadas',
          );
        }
        if (respuesta.hasError) {
          return ErrorLecturaTemporada(
            interpretarErrorTemporada(respuesta.error!).mensaje,
            reintentar: _recargar,
          );
        }
        final temporadas = respuesta.requireData;
        final activas = temporadas.where((t) => !t.archivada).toList();
        final archivadas = temporadas.where((t) => t.archivada).toList();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    onPressed: _abrir,
                    child: const Text('Nueva temporada'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _abrir(unirse: true),
                    child: const Text('Unirse con código'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      'Activas',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: _recargar,
                  tooltip: 'Actualizar temporadas',
                  icon: const Icon(Icons.refresh, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 4),
            if (activas.isEmpty)
              Text(
                archivadas.isEmpty
                    ? 'Todavía no formas parte de ninguna temporada.'
                    : 'No tienes temporadas activas.',
              )
            else
              _Tarjetas(
                temporadas: activas,
                alAbrir: (id) => _abrir(temporadaId: id),
              ),
            if (archivadas.isNotEmpty) ...[
              const SizedBox(height: 28),
              Semantics(
                header: true,
                child: Text(
                  'Archivadas',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              const SizedBox(height: 10),
              _Tarjetas(
                temporadas: archivadas,
                alAbrir: (id) => _abrir(temporadaId: id),
              ),
            ],
          ],
        );
      },
    ),
  );
}

class _Tarjetas extends StatelessWidget {
  const _Tarjetas({required this.temporadas, required this.alAbrir});
  final List<Temporada> temporadas;
  final ValueChanged<String> alAbrir;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, limites) {
      final ancho = limites.maxWidth >= 740
          ? (limites.maxWidth - 14) / 2
          : limites.maxWidth;
      return Wrap(
        spacing: 14,
        runSpacing: 14,
        children: [
          for (final temporada in temporadas)
            SizedBox(
              width: ancho,
              child: _Tarjeta(
                temporada: temporada,
                alAbrir: () => alAbrir(temporada.id),
              ),
            ),
        ],
      );
    },
  );
}

class _Tarjeta extends StatelessWidget {
  const _Tarjeta({required this.temporada, required this.alAbrir});
  final Temporada temporada;
  final VoidCallback alAbrir;

  @override
  Widget build(BuildContext context) {
    final datos = temporada.datos;
    final textos = Theme.of(context).textTheme;
    final archivada = temporada.archivada;
    return Semantics(
      button: true,
      child: Material(
        color: archivada ? TemaSquadra.elevada : TemaSquadra.superficie,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: archivada
              ? BorderSide.none
              : const BorderSide(color: TemaSquadra.borde),
        ),
        child: InkWell(
          onTap: alAbrir,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            datos.nombre,
                            style: textos.titleMedium?.copyWith(fontSize: 17),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${datos.equipo} · ${datos.sede}',
                            style: textos.bodySmall?.copyWith(fontSize: 14),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    PastillaSquadra(temporada.nombreCargo),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text(
                      '${fechaCorta(datos.inicio)} – ${fechaCorta(datos.fin)}',
                      style: textos.bodySmall?.copyWith(
                        fontFeatures: TemaSquadra.cifras,
                      ),
                    ),
                    Text(
                      archivada
                          ? '${temporada.nombreRol} · archivada'
                          : temporada.nombreRol,
                      style: textos.bodySmall,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
