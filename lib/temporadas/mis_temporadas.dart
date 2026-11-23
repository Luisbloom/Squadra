import 'package:squadra/temporadas/portada_temporada.dart';
import 'package:squadra/tema/carpeta.dart';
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
  Widget build(BuildContext context) {
    final amplio = MediaQuery.sizeOf(context).width >= anchoAmplio;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _BarraClub(alPerfil: widget.alPerfil),
            Expanded(
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  amplio ? 32 : 12,
                  20,
                  amplio ? 32 : 12,
                  32,
                ),
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1340),
                    child: _contenido(context),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _contenido(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    final nueva = MosaicoPortada(
      color: TemaSquadra.accion,
      tinta: TemaSquadra.sobreAccion,
      titulo: 'Nueva temporada',
      mayusculas: false,
      subtitulo: 'Crea la liga o el torneo y invita al equipo.',
      alPulsar: _abrir,
      child: const SizedBox.shrink(),
    );
    final unirse = MosaicoPortada(
      color: TemaSquadra.colorPlantilla,
      titulo: 'Unirse con código',
      mayusculas: false,
      subtitulo: 'Entra en el equipo con la invitación que te pasaron.',
      alPulsar: () => _abrir(unirse: true),
      child: const SizedBox.shrink(),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text('Mis temporadas', style: textos.headlineLarge),
              ),
            ),
            IconButton(
              onPressed: _recargar,
              tooltip: 'Actualizar temporadas',
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        const SizedBox(height: 16),
        FutureBuilder<List<Temporada>>(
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
                JornadaDelClub(
                  key: ValueKey(activas.map((t) => t.id).join()),
                  cuenta: widget.usuarioId,
                  temporadas: activas,
                  servicio: widget.servicioAgenda,
                  alAbrir: (id) => _abrir(temporadaId: id),
                  nueva: nueva,
                  unirse: unirse,
                ),
                Semantics(
                  header: true,
                  child: Text('Activas', style: textos.headlineSmall),
                ),
                const SizedBox(height: 10),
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
                    child: Text('Archivadas', style: textos.headlineSmall),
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
      ],
    );
  }
}

/// Barra superior del club: la marca y el acceso al perfil.
class _BarraClub extends StatelessWidget {
  const _BarraClub({this.alPerfil});
  final VoidCallback? alPerfil;

  @override
  Widget build(BuildContext context) => Container(
    height: 60,
    padding: const EdgeInsets.symmetric(horizontal: 16),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: TemaSquadra.regla)),
    ),
    child: Row(
      spacing: 10,
      children: [
        const MarcaSquadra(color: TemaSquadra.linea),
        const Expanded(
          child: Text(
            'SQUADRA',
            style: TextStyle(
              fontFamily: TemaSquadra.marcador,
              fontWeight: FontWeight.w600,
              fontSize: 28,
              height: 1,
            ),
          ),
        ),
        if (alPerfil != null)
          TextButton.icon(
            onPressed: alPerfil,
            icon: const Icon(Icons.person_outline),
            label: const Text('Mi perfil'),
          ),
      ],
    ),
  );
}

/// Lo que viene en todas las temporadas activas: el partido de la semana
/// junto a las acciones y, debajo, la tira de jornada con el resto de citas.
class JornadaDelClub extends StatefulWidget {
  const JornadaDelClub({
    super.key,
    required this.cuenta,
    required this.temporadas,
    required this.alAbrir,
    required this.nueva,
    required this.unirse,
    this.servicio,
  });

  final String cuenta;
  final List<Temporada> temporadas;
  final ValueChanged<String> alAbrir;
  final Widget nueva, unirse;
  final ServicioAgenda? servicio;

  @override
  State<JornadaDelClub> createState() => _JornadaDelClubState();
}

class _JornadaDelClubState extends State<JornadaDelClub> {
  late final _citas = _leer();

  Future<List<CitaJornada>> _leer() async {
    if (widget.temporadas.isEmpty) return const [];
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
      // La jornada acompaña a la lista; si falla, las acciones siguen ahí.
      final citas = respuesta.data ?? const <CitaJornada>[];
      final destacada = proximaActividad([
        for (final c in citas) c.actividad,
      ], DateTime.now());
      final suya = citas.where((c) => c.actividad == destacada).firstOrNull;
      final equipo = suya == null
          ? ''
          : widget.temporadas.firstWhere((t) => t.id == suya.id).datos.equipo;
      final partido = PartidoDeLaSemana(
        cita: destacada,
        equipo: equipo,
        alPulsar: suya == null ? null : () => widget.alAbrir(suya.id),
      );
      final textos = Theme.of(context).textTheme;
      return Padding(
        padding: const EdgeInsets.only(bottom: 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LayoutBuilder(
              builder: (context, limites) {
                const hueco = 14.0;
                if (limites.maxWidth >= 720) {
                  return SizedBox(
                    height: 300,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: hueco,
                      children: [
                        Expanded(flex: 8, child: partido),
                        Expanded(
                          flex: 4,
                          child: Column(
                            spacing: hueco,
                            children: [
                              Expanded(child: widget.nueva),
                              Expanded(child: widget.unirse),
                            ],
                          ),
                        ),
                      ],
                    ),
                  );
                }
                return Column(
                  spacing: 12,
                  children: [
                    SizedBox(height: 260, child: partido),
                    SizedBox(height: 104, child: widget.nueva),
                    SizedBox(height: 104, child: widget.unirse),
                  ],
                );
              },
            ),
            if (citas.isNotEmpty) ...[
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

  // Cada temporada activa con un color propio, como los bloques de un menú.
  static const _colores = [
    TemaSquadra.colorAgenda,
    TemaSquadra.colorGastos,
    TemaSquadra.colorBalance,
    TemaSquadra.colorDocumentos,
    TemaSquadra.colorPlantilla,
  ];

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
          for (final (i, temporada) in temporadas.indexed)
            SizedBox(
              width: ancho,
              height: 170,
              child: _Tarjeta(
                temporada: temporada,
                color: temporada.archivada
                    ? TemaSquadra.control
                    : _colores[i % _colores.length],
                alAbrir: () => alAbrir(temporada.id),
              ),
            ),
        ],
      );
    },
  );
}

class _Tarjeta extends StatelessWidget {
  const _Tarjeta({
    required this.temporada,
    required this.color,
    required this.alAbrir,
  });
  final Temporada temporada;
  final Color color;
  final VoidCallback alAbrir;

  @override
  Widget build(BuildContext context) {
    final datos = temporada.datos;
    return MosaicoPortada(
      color: color,
      titulo: datos.nombre,
      mayusculas: false,
      subtitulo: '${datos.equipo} en ${datos.sede}',
      alPulsar: alAbrir,
      // Anclado abajo y recortado arriba si la letra crece mucho.
      child: SingleChildScrollView(
        reverse: true,
        physics: const NeverScrollableScrollPhysics(),
        child: Row(
          spacing: 8,
          children: [
            Expanded(
              child: DefaultTextStyle.merge(
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: TemaSquadra.linea,
                  fontFeatures: TemaSquadra.cifras,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${fechaCorta(datos.inicio)} – ${fechaCorta(datos.fin)}',
                    ),
                    Text(
                      temporada.archivada
                          ? '${temporada.nombreRol}, archivada'
                          : temporada.nombreRol,
                    ),
                  ],
                ),
              ),
            ),
            PastillaSquadra(temporada.nombreCargo),
          ],
        ),
      ),
    );
  }
}
