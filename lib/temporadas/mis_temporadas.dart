import 'package:squadra/agenda/tira_jornada.dart';
import 'package:squadra/agenda/proximo_partido.dart';
import 'package:squadra/agenda/servicio_agenda.dart';
import 'package:flutter/material.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/equipo/formulario_invitacion.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/gastos/servicio_gastos.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/comun/fecha.dart';
import 'package:squadra/tema/marco_club.dart';
import 'package:squadra/tema/pista.dart';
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
            if (activas.isNotEmpty)
              JornadaDelClub(
                key: ValueKey(activas.map((t) => t.id).join()),
                cuenta: widget.usuarioId,
                temporadas: activas,
                servicio: widget.servicioAgenda,
                alAbrir: (id) => _abrir(temporadaId: id),
              ),
            LayoutBuilder(
              builder: (context, limites) {
                final nueva = FilledButton.icon(
                  onPressed: _abrir,
                  icon: const Icon(Icons.add),
                  label: const Text('Nueva temporada'),
                );
                final unirse = OutlinedButton.icon(
                  onPressed: () => _abrir(unirse: true),
                  icon: const Icon(Icons.group_add_outlined),
                  label: const Text('Unirse con código'),
                );
                // En móvil se reparten el ancho; en portátil, a su tamaño.
                return limites.maxWidth < 640
                    ? Row(
                        spacing: 8,
                        children: [
                          Expanded(
                            child: FilledButton(
                              onPressed: _abrir,
                              child: const Text('Nueva temporada'),
                            ),
                          ),
                          Expanded(
                            child: OutlinedButton(
                              onPressed: () => _abrir(unirse: true),
                              child: const Text('Unirse con código'),
                            ),
                          ),
                        ],
                      )
                    : Wrap(spacing: 10, children: [nueva, unirse]);
              },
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

/// Lo que viene en todas las temporadas activas: el próximo partido como
/// portada y la tira de jornada con el resto de citas.
class JornadaDelClub extends StatefulWidget {
  const JornadaDelClub({
    super.key,
    required this.cuenta,
    required this.temporadas,
    required this.alAbrir,
    this.servicio,
  });

  final String cuenta;
  final List<Temporada> temporadas;
  final ValueChanged<String> alAbrir;
  final ServicioAgenda? servicio;

  @override
  State<JornadaDelClub> createState() => _JornadaDelClubState();
}

class _JornadaDelClubState extends State<JornadaDelClub> {
  late final _citas = _leer();

  Future<List<CitaJornada>> _leer() async {
    final servicio = widget.servicio ?? AgendaSupabase();
    final listas = await Future.wait([
      for (final t in widget.temporadas)
        servicio
            .listar(widget.cuenta, t.id)
            .then(
              (actividades) => [
                for (final a in actividades)
                  (actividad: a, temporada: t.datos.nombre, id: t.id),
              ],
            ),
    ]);
    return citasPendientes([for (final l in listas) ...l], DateTime.now());
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<CitaJornada>>(
    future: _citas,
    builder: (context, respuesta) {
      // La jornada acompaña a la lista; si falla, las tarjetas siguen ahí.
      final citas = respuesta.data ?? const <CitaJornada>[];
      if (citas.isEmpty) return const SizedBox.shrink();
      final ahora = DateTime.now();
      final destacada = proximaActividad([
        for (final c in citas) c.actividad,
      ], ahora);
      final suya = citas.firstWhere((c) => c.actividad == destacada);
      final equipo = widget.temporadas
          .firstWhere((t) => t.id == suya.id)
          .datos
          .equipo;
      final textos = Theme.of(context).textTheme;
      return Padding(
        padding: const EdgeInsets.only(bottom: 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (destacada != null)
              Semantics(
                button: true,
                child: GestureDetector(
                  onTap: () => widget.alAbrir(suya.id),
                  child: ProximoPartido(
                    actividad: destacada,
                    equipo: equipo,
                    ahora: ahora,
                    imagen: 'portada',
                  ),
                ),
              ),
            const SizedBox(height: 24),
            Semantics(
              header: true,
              child: Text('Lo que viene', style: textos.headlineSmall),
            ),
            const SizedBox(height: 10),
            TiraJornada(
              citas: citas.take(10).toList(),
              alPulsar: (c) => widget.alAbrir(c.id),
            ),
          ],
        ),
      );
    },
  );
}

class _Tarjetas extends StatelessWidget {
  const _Tarjetas({required this.temporadas, required this.alAbrir});
  final List<Temporada> temporadas;
  final ValueChanged<String> alAbrir;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, limites) {
      final columnas = limites.maxWidth >= 1000
          ? 3
          : limites.maxWidth >= 640
          ? 2
          : 1;
      final ancho = (limites.maxWidth - 14 * (columnas - 1)) / columnas;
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
        color: TemaSquadra.superficie,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: TemaSquadra.borde),
        ),
        child: InkWell(
          onTap: alAbrir,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Las activas llevan la pista; las archivadas, la grada en gris.
              (archivada
                  ? (Widget c) =>
                        ColoredBox(color: TemaSquadra.control, child: c)
                  : (Widget c) => FondoPista(child: c))(
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(
                        datos.nombre,
                        style: textos.headlineSmall?.copyWith(
                          color: archivada
                              ? TemaSquadra.tinta
                              : TemaSquadra.linea,
                        ),
                      ),
                      Text(
                        '${datos.equipo} en ${datos.sede}',
                        style: textos.bodyMedium?.copyWith(
                          color: archivada
                              ? TemaSquadra.tenue
                              : TemaSquadra.linea.withValues(alpha: .88),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${fechaCorta(datos.inicio)} – ${fechaCorta(datos.fin)}',
                            style: textos.bodyMedium?.copyWith(
                              fontFeatures: TemaSquadra.cifras,
                            ),
                          ),
                          Text(
                            archivada
                                ? '${temporada.nombreRol}, archivada'
                                : temporada.nombreRol,
                            style: textos.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    PastillaSquadra(temporada.nombreCargo),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
