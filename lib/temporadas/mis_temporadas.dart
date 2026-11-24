import 'package:squadra/documentos/servicio_documentos.dart';
import 'package:squadra/agenda/proximo_partido.dart';
import 'package:squadra/equipo/nuevo_fichaje.dart';
import 'package:squadra/gastos/reparto.dart';
import 'package:squadra/balance/balance.dart';
import 'package:squadra/agenda/actividad.dart';
import 'package:squadra/temporadas/portada_temporada.dart';
import 'package:squadra/tema/carpeta.dart';
import 'package:squadra/agenda/tira_jornada.dart';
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
    this.servicioDocumentos,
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
  final ServicioDocumentos? servicioDocumentos;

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
        temporadaId = await abrirPanel<String>(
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
        if (unirse) {
          await abrirPantallaTemporada<void>(
            context,
            NuevoFichaje(
              usuarioId: widget.usuarioId,
              temporadaId: temporadaId,
              servicioTemporadas: _servicio,
              servicioEquipo: widget.servicioEquipo,
            ),
          );
          if (!mounted) return;
        }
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
          servicioDocumentos: widget.servicioDocumentos,
          incorporacion: unirse,
        ),
      );
      if (mounted) _recargar();
    } finally {
      _abriendo = false;
    }
  }

  Future<void> _verArchivadas(List<Temporada> archivadas) =>
      showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (hoja) => SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                const TituloHoja(
                  'Archivadas',
                  nota: 'Temporadas cerradas: se consultan en solo lectura.',
                ),
                _Tarjetas(
                  temporadas: archivadas,
                  alAbrir: (id) {
                    Navigator.pop(hoja);
                    _abrir(temporadaId: id);
                  },
                ),
              ],
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final amplio = MediaQuery.sizeOf(context).width >= anchoAmplio;
    return Scaffold(
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            BarraSquadra(
              accion: TextButton.icon(
                onPressed: widget.alPerfil,
                icon: const Icon(Icons.person_outline),
                label: const Text('Mi perfil'),
              ),
            ),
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
    return FutureBuilder<List<Temporada>>(
      future: _consulta ??= _listar(),
      builder: (context, respuesta) {
        final temporadas = respuesta.data ?? const <Temporada>[];
        final activas = temporadas.where((t) => !t.archivada).toList();
        final archivadas = temporadas.where((t) => t.archivada).toList();
        final listo = respuesta.connectionState == ConnectionState.done;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: 14,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 14,
                    crossAxisAlignment: WrapCrossAlignment.end,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          'Mis temporadas',
                          style: textos.headlineLarge,
                        ),
                      ),
                      if (listo && !respuesta.hasError)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Text(
                            [
                              activas.length == 1
                                  ? '1 activa'
                                  : '${activas.length} activas',
                              if (archivadas.isNotEmpty)
                                archivadas.length == 1
                                    ? '1 archivada'
                                    : '${archivadas.length} archivadas',
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: TemaSquadra.tenue),
                          ),
                        ),
                    ],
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
            if (!listo)
              const LinearProgressIndicator(
                semanticsLabel: 'Cargando temporadas',
              )
            else if (respuesta.hasError)
              ErrorLecturaTemporada(
                interpretarErrorTemporada(respuesta.error!).mensaje,
                reintentar: _recargar,
              )
            else ...[
              if (activas.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Text(
                    archivadas.isEmpty
                        ? 'Todavía no formas parte de ninguna temporada.'
                        : 'No tienes temporadas activas.',
                  ),
                ),
              MenuTemporadas(
                key: ValueKey(activas.map((t) => t.id).join()),
                cuenta: widget.usuarioId,
                activas: activas,
                archivadas: archivadas,
                servicioAgenda: widget.servicioAgenda,
                servicioGastos: widget.servicioGastos,
                servicioEquipo: widget.servicioEquipo,
                alAbrir: (id) => _abrir(temporadaId: id),
                alCrear: _abrir,
                alUnirse: () => _abrir(unirse: true),
                // Las archivadas se abren desde su bloque, no en una lista
                // aparte debajo, que repetía «Archivadas».
                alArchivadas: () => _verArchivadas(archivadas),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Datos que acompañan al menú: las citas de todas las temporadas activas y
/// las cifras de la temporada principal.
typedef _DatosMenu = ({
  List<CitaJornada> citas,
  int? miembros,
  int? gastado,
  int? saldo,
});

/// El menú de Mis temporadas, como los modos de un juego: la temporada con la
/// cita más cercana en grande, con su partido sobre la foto; el resto de
/// temporadas en su color, y Nueva, Unirse y Archivadas como bloques del
/// mismo menú. Debajo, lo que viene en todas.
class MenuTemporadas extends StatefulWidget {
  const MenuTemporadas({
    super.key,
    required this.cuenta,
    required this.activas,
    required this.archivadas,
    required this.alAbrir,
    required this.alCrear,
    required this.alUnirse,
    required this.alArchivadas,
    this.servicioAgenda,
    this.servicioGastos,
    this.servicioEquipo,
  });

  final String cuenta;
  final List<Temporada> activas, archivadas;
  final ValueChanged<String> alAbrir;
  final VoidCallback alCrear, alUnirse, alArchivadas;
  final ServicioAgenda? servicioAgenda;
  final ServicioGastos? servicioGastos;
  final ServicioEquipo? servicioEquipo;

  @override
  State<MenuTemporadas> createState() => _MenuTemporadasState();
}

class _MenuTemporadasState extends State<MenuTemporadas> {
  // Cada temporada secundaria con un color propio; el azul es de la principal
  // y el morado, de Unirse.
  static const _colores = [
    TemaSquadra.colorBalance,
    TemaSquadra.colorGastos,
    TemaSquadra.colorDocumentos,
  ];

  late final Future<_DatosMenu> _datos = _leer();

  Future<List<CitaJornada>> _citas() async {
    if (widget.activas.isEmpty) return const [];
    final servicio = widget.servicioAgenda ?? AgendaSupabase();
    final listas = await Future.wait([
      for (final t in widget.activas)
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

  Future<_DatosMenu> _leer() async {
    final citas = await _citas().catchError((_) => <CitaJornada>[]);
    final principal = _principal(citas);
    if (principal == null) {
      return (citas: citas, miembros: null, gastado: null, saldo: null);
    }
    try {
      final miembros = (widget.servicioEquipo ?? EquipoSupabase()).miembros(
        widget.cuenta,
        principal.id,
      )..ignore();
      final servicio = widget.servicioGastos ?? GastosSupabase();
      final transferencias = servicio.transferencias(
        widget.cuenta,
        principal.id,
      )..ignore();
      final gastos = await servicio.listar(widget.cuenta, principal.id);
      final ids = [for (final m in await miembros) m.usuarioId];
      final mio = calcularBalance(
        gastos,
        ids,
        await transferencias,
      ).where((s) => s.usuarioId == widget.cuenta).firstOrNull;
      return (
        citas: citas,
        miembros: ids.length,
        gastado: gastos.fold(0, (s, g) => s + g.importe),
        saldo: mio?.saldo,
      );
    } catch (_) {
      // Las cifras acompañan; sin ellas el menú sigue siendo útil.
      return (citas: citas, miembros: null, gastado: null, saldo: null);
    }
  }

  /// La temporada con la cita más cercana o, si no hay citas, la primera.
  Temporada? _principal(List<CitaJornada> citas) {
    if (widget.activas.isEmpty) return null;
    final primera = citas.firstOrNull;
    return widget.activas.firstWhere(
      (t) => t.id == primera?.id,
      orElse: () => widget.activas.first,
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_DatosMenu>(
    future: _datos,
    builder: (context, respuesta) {
      final datos = respuesta.data;
      final citas = datos?.citas ?? const <CitaJornada>[];
      final principal = _principal(citas);
      final textos = Theme.of(context).textTheme;
      final bloques = <Widget>[
        for (final (i, t)
            in widget.activas.where((t) => t != principal).indexed)
          _BloqueTemporada(
            temporada: t,
            color: _colores[i % _colores.length],
            alPulsar: () => widget.alAbrir(t.id),
          ),
        MosaicoPortada(
          color: TemaSquadra.accion,
          tinta: TemaSquadra.sobreAccion,
          foto: 'recursos/imagenes/temporadas.jpg',
          encuadre: const Alignment(-.2, .2),
          titulo: 'Nueva temporada',
          mayusculas: false,
          subtitulo: 'Crea la liga o el torneo e invita al equipo.',
          accion: 'Crear',
          alPulsar: widget.alCrear,
          child: const SizedBox.shrink(),
        ),
        MosaicoPortada(
          color: TemaSquadra.colorPlantilla,
          foto: 'recursos/imagenes/temporada.jpg',
          encuadre: const Alignment(.3, -.2),
          titulo: 'Unirse con código',
          mayusculas: false,
          subtitulo: 'Con la invitación que te pasaron.',
          accion: 'Unirme',
          alPulsar: widget.alUnirse,
          child: const SizedBox.shrink(),
        ),
        // Siempre a la vista, como en la maqueta: sin archivadas dice dónde irán.
        MosaicoPortada(
          color: TemaSquadra.control,
          foto: 'recursos/imagenes/archivadas.jpg',
          encuadre: const Alignment(.3, .1),
          titulo: 'Archivadas',
          mayusculas: false,
          subtitulo: switch (widget.archivadas.length) {
            0 => 'Aquí quedan las temporadas que cierres, en solo lectura.',
            1 => '1 temporada · solo lectura',
            final n => '$n temporadas · solo lectura',
          },
          accion: widget.archivadas.isEmpty ? null : 'Ver',
          alPulsar: widget.archivadas.isEmpty ? null : widget.alArchivadas,
          child: const SizedBox.shrink(),
        ),
      ];
      final grande = principal == null
          ? null
          : _BloquePrincipal(
              temporada: principal,
              // Como en la portada: el próximo partido si lo hay.
              cita: proximaActividad([
                for (final c in citas)
                  if (c.id == principal.id) c.actividad,
              ], DateTime.now()),
              miembros: datos?.miembros,
              gastado: datos?.gastado,
              saldo: datos?.saldo,
              alPulsar: () => widget.alAbrir(principal.id),
            );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(
            builder: (context, limites) {
              const hueco = 14.0;
              final amplio = limites.maxWidth >= 720;
              final alto = amplio ? 190.0 : 108.0;
              // Dos o menos bloques van uno encima de otro y llenan el alto
              // del grande; en móvil, siempre una columna.
              final columnas = amplio && bloques.length > 2 ? 2 : 1;
              Widget rejilla(double ancho) {
                final columna = (ancho - hueco * (columnas - 1)) / columnas;
                return Wrap(
                  spacing: hueco,
                  runSpacing: hueco,
                  children: [
                    for (final b in bloques)
                      SizedBox(width: columna, height: alto, child: b),
                  ],
                );
              }

              if (!amplio || grande == null) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: hueco,
                  children: [
                    if (grande != null) SizedBox(height: 300, child: grande),
                    rejilla(limites.maxWidth),
                  ],
                );
              }
              final filas = (bloques.length / columnas).ceil().clamp(2, 99);
              final ancho =
                  (limites.maxWidth - hueco) *
                  (columnas == 2 ? 7 / 12 : 5 / 12);
              return SizedBox(
                height: filas * alto + (filas - 1) * hueco,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: hueco,
                  children: [
                    Expanded(child: grande),
                    SizedBox(width: ancho, child: rejilla(ancho)),
                  ],
                ),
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
      );
    },
  );
}

/// La temporada principal: su nombre sobre la foto, su próxima cita como un
/// marcador y, al pie, sus cifras y tu saldo.
class _BloquePrincipal extends StatelessWidget {
  const _BloquePrincipal({
    required this.temporada,
    required this.cita,
    required this.miembros,
    required this.gastado,
    required this.saldo,
    required this.alPulsar,
  });

  final Temporada temporada;
  final Actividad? cita;
  final int? miembros, gastado, saldo;
  final VoidCallback alPulsar;

  @override
  Widget build(BuildContext context) {
    final datos = temporada.datos;
    final saldo = this.saldo;
    return PartidoDeLaSemana(
      cita: cita,
      equipo: datos.equipo,
      titulo: datos.nombre,
      subtitulo: '${datos.equipo} · ${datos.sede}',
      accion: 'Abrir',
      alPulsar: alPulsar,
      pie: Padding(
        padding: const EdgeInsets.only(top: 6, right: 70),
        child: Wrap(
          spacing: 18,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            PastillaSquadra(temporada.nombreCargo),
            Text(
              temporada.nombreRol,
              style: const TextStyle(color: TemaSquadra.linea),
            ),
            if (miembros case final miembros?)
              Text(
                miembros == 1 ? '1 miembro' : '$miembros miembros',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: TemaSquadra.linea,
                ),
              ),
            if (gastado case final g?)
              Text(
                '${euros(g)} gastados',
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  color: TemaSquadra.linea,
                ),
              ),
            if (saldo != null)
              Text(
                saldo == 0
                    ? 'Estás al día'
                    : saldo < 0
                    ? 'Debes ${euros(-saldo)}'
                    : 'Te deben ${euros(saldo)}',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: saldo < 0
                      ? TemaSquadra.negativo
                      : TemaSquadra.destacado,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Otra temporada activa, en su color, con lo que falta para que empiece.
class _BloqueTemporada extends StatelessWidget {
  const _BloqueTemporada({
    required this.temporada,
    required this.color,
    required this.alPulsar,
  });

  final Temporada temporada;
  final Color color;
  final VoidCallback alPulsar;

  @override
  Widget build(BuildContext context) {
    final datos = temporada.datos;
    final hoy = DateUtils.dateOnly(DateTime.now());
    final faltan = DateUtils.dateOnly(datos.inicio).difference(hoy).inDays;
    return MosaicoPortada(
      color: color,
      titulo: datos.nombre,
      mayusculas: false,
      foto: 'recursos/imagenes/portada.jpg',
      encuadre: const Alignment(.3, -.3),
      subtitulo: '${fechaCorta(datos.inicio)} – ${fechaCorta(datos.fin)}',
      accion: 'Abrir',
      alPulsar: alPulsar,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Flexible(
            child: Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                PastillaSquadra(temporada.nombreCargo),
                Text(
                  temporada.nombreRol,
                  style: const TextStyle(color: TemaSquadra.linea),
                ),
              ],
            ),
          ),
          const Spacer(),
          Flexible(
            flex: 3,
            child: FittedBox(
              child: Text(
                faltan > 1
                    ? 'EN $faltan DÍAS'
                    : faltan == 1
                    ? 'MAÑANA'
                    : 'EN JUEGO',
                style: const TextStyle(
                  fontFamily: TemaSquadra.marcador,
                  fontWeight: FontWeight.w600,
                  fontSize: 44,
                  height: 1,
                  color: TemaSquadra.linea,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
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
      foto: 'recursos/imagenes/archivadas.jpg',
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
