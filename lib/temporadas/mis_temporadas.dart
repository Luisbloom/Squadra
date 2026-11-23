import 'package:squadra/agenda/actividad.dart';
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
        final lista = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
        // En portátil, lo próximo de todas las temporadas a la derecha.
        if (MediaQuery.sizeOf(context).width < 1100 || activas.isEmpty) {
          return lista;
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: lista),
            const SizedBox(width: 28),
            SizedBox(
              width: 360,
              child: LoProximo(
                key: ValueKey(activas.map((t) => t.id).join()),
                cuenta: widget.usuarioId,
                temporadas: activas,
                servicio: widget.servicioAgenda,
                alAbrir: (id) => _abrir(temporadaId: id),
              ),
            ),
          ],
        );
      },
    ),
  );
}

/// Las próximas actividades de todas las temporadas activas, por fecha.
class LoProximo extends StatefulWidget {
  const LoProximo({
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
  State<LoProximo> createState() => _LoProximoState();
}

class _LoProximoState extends State<LoProximo> {
  late final _citas = _leer();

  Future<List<(Temporada, Actividad)>> _leer() async {
    final servicio = widget.servicio ?? AgendaSupabase();
    final hoy = DateTime.now();
    final inicio = DateTime(hoy.year, hoy.month, hoy.day);
    final listas = await Future.wait([
      for (final t in widget.temporadas)
        servicio
            .listar(widget.cuenta, t.id)
            .then((actividades) => [for (final a in actividades) (t, a)]),
    ]);
    String clave((Temporada, Actividad) c) =>
        '${c.$2.fecha.toIso8601String()} ${c.$2.inicio}';
    return [
      for (final lista in listas)
        for (final cita in lista)
          if (!cita.$2.fecha.isBefore(inicio)) cita,
    ]..sort((a, b) => clave(a).compareTo(clave(b)));
  }

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text('Lo próximo', style: textos.headlineSmall),
            ),
            const SizedBox(height: 8),
            FutureBuilder(
              future: _citas,
              builder: (context, respuesta) {
                if (respuesta.connectionState != ConnectionState.done) {
                  return const LinearProgressIndicator(
                    semanticsLabel: 'Cargando lo próximo',
                  );
                }
                final citas = respuesta.data ?? const [];
                if (citas.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      respuesta.hasError
                          ? 'No se pudo leer la agenda.'
                          : 'Nada en el calendario de tus temporadas.',
                      style: textos.bodySmall,
                    ),
                  );
                }
                return Column(
                  children: [
                    for (final (temporada, cita) in citas.take(6))
                      InkWell(
                        onTap: () => widget.alAbrir(temporada.id),
                        borderRadius: BorderRadius.circular(10),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          child: Row(
                            spacing: 14,
                            children: [
                              _Dia(cita.fecha),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      cita.titulo,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: textos.titleMedium,
                                    ),
                                    Text(
                                      '${cita.inicio}, ${temporada.datos.nombre}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: textos.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

/// Fecha como la hoja de un calendario: el día grande y el mes debajo.
class _Dia extends StatelessWidget {
  const _Dia(this.fecha);
  final DateTime fecha;

  static const _meses = [
    'ene',
    'feb',
    'mar',
    'abr',
    'may',
    'jun',
    'jul',
    'ago',
    'sep',
    'oct',
    'nov',
    'dic',
  ];

  @override
  Widget build(BuildContext context) => Container(
    width: 52,
    padding: const EdgeInsets.symmetric(vertical: 6),
    decoration: const BoxDecoration(
      color: TemaSquadra.elevada,
      border: Border(top: BorderSide(color: TemaSquadra.granate, width: 4)),
    ),
    child: Column(
      children: [
        Text(
          '${fecha.day}',
          style: const TextStyle(
            fontFamily: TemaSquadra.titular,
            fontSize: 24,
            height: 1.1,
            color: TemaSquadra.tinta,
          ),
        ),
        Text(
          _meses[fecha.month - 1],
          style: const TextStyle(fontSize: 13, color: TemaSquadra.tenue),
        ),
      ],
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
