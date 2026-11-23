import 'package:squadra/agenda/servicio_agenda.dart';
import 'package:flutter/material.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/equipo/formulario_invitacion.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/tema/tema_squadra.dart';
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
  });
  final String usuarioId;
  final String correo;
  final VoidCallback alCaducar;
  final VoidCallback alPerfil;
  final ServicioTemporadas? servicio;
  final ServicioSecciones? servicioSecciones;
  final ServicioEquipo? servicioEquipo;
  final ServicioAgenda? servicioAgenda;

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
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              runSpacing: 8,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    'Activas',
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                ),
                Wrap(
                  spacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    TextButton.icon(
                      onPressed: () => _abrir(unirse: true),
                      icon: const Icon(Icons.group_add_outlined),
                      label: const Text('Unirse con código'),
                    ),
                    FilledButton.icon(
                      onPressed: _abrir,
                      icon: const Icon(Icons.add),
                      label: const Text('Nueva temporada'),
                    ),
                    IconButton(
                      onPressed: _recargar,
                      tooltip: 'Actualizar temporadas',
                      icon: const Icon(Icons.refresh),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 16),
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
              const SizedBox(height: 30),
              Semantics(
                header: true,
                child: Text(
                  'Archivadas',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
              ),
              const SizedBox(height: 14),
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
    final fecha = MaterialLocalizations.of(context).formatCompactDate;
    return Semantics(
      button: true,
      child: Material(
        color: TemaSquadra.panel,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: Color(0xFF3A4965)),
        ),
        child: InkWell(
          onTap: alAbrir,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      temporada.archivada
                          ? Icons.inventory_2_outlined
                          : Icons.shield_outlined,
                      size: 19,
                      color: temporada.archivada
                          ? TemaSquadra.plata
                          : TemaSquadra.coral,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(datos.equipo, style: textos.labelLarge),
                    ),
                    const Icon(Icons.arrow_forward, size: 19),
                  ],
                ),
                const SizedBox(height: 12),
                Text(datos.nombre, style: textos.headlineMedium),
                Text(datos.sede, style: textos.bodyMedium),
                const Divider(height: 24),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 8,
                  runSpacing: 4,
                  children: [
                    Text('${fecha(datos.inicio)} – ${fecha(datos.fin)}'),
                    Text(
                      '${temporada.nombreCargo} · ${temporada.nombreRol}',
                      style: textos.labelLarge?.copyWith(
                        color: TemaSquadra.hielo,
                      ),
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
