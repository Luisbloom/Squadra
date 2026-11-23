import 'package:flutter/material.dart';
import 'package:squadra/agenda/actividad.dart';
import 'package:squadra/agenda/proximo_partido.dart';
import 'package:squadra/agenda/servicio_agenda.dart';
import 'package:squadra/balance/balance.dart';
import 'package:squadra/comun/fecha.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/gastos/gasto.dart';
import 'package:squadra/gastos/reparto.dart';
import 'package:squadra/gastos/servicio_gastos.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';
import 'package:squadra/temporadas/servicio_secciones.dart';

/// A partir de este ancho la ficha muestra el resumen a la derecha.
const anchoResumen = 1200.0;

typedef _Datos = (List<Actividad>, List<Gasto>, List<MiembroEquipo>);

/// Panel lateral del portátil: lo que un miembro quiere ver de un vistazo
/// sea cual sea la sección abierta.
class ResumenTemporada extends StatefulWidget {
  const ResumenTemporada({
    super.key,
    required this.cuenta,
    required this.temporada,
    required this.alIr,
    this.servicioAgenda,
    this.servicioGastos,
    this.servicioEquipo,
  });

  final String cuenta;
  final Temporada temporada;
  final ValueChanged<SeccionTemporada> alIr;
  final ServicioAgenda? servicioAgenda;
  final ServicioGastos? servicioGastos;
  final ServicioEquipo? servicioEquipo;

  @override
  State<ResumenTemporada> createState() => _ResumenTemporadaState();
}

class _ResumenTemporadaState extends State<ResumenTemporada> {
  late final Future<_Datos> _datos = _leer();

  Future<_Datos> _leer() async {
    final id = widget.temporada.id;
    final gastos = (widget.servicioGastos ?? GastosSupabase()).listar(
      widget.cuenta,
      id,
    )..ignore();
    final miembros = (widget.servicioEquipo ?? EquipoSupabase()).miembros(
      widget.cuenta,
      id,
    )..ignore();
    final agenda = await (widget.servicioAgenda ?? AgendaSupabase()).listar(
      widget.cuenta,
      id,
    );
    return (agenda, await gastos, await miembros);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<_Datos>(
    future: _datos,
    builder: (context, respuesta) {
      if (respuesta.connectionState != ConnectionState.done) {
        return const LinearProgressIndicator(
          semanticsLabel: 'Cargando el resumen',
        );
      }
      // El resumen es secundario: si falla, la sección principal ya avisa.
      if (respuesta.hasError) return const SizedBox.shrink();
      final (agenda, gastos, miembros) = respuesta.requireData;
      final ahora = DateTime.now();
      final cita = proximaActividad(agenda, ahora);
      final nombres = {for (final m in miembros) m.usuarioId: m.nombre};
      final mio = calcularBalance(
        gastos,
        nombres.keys,
      ).where((f) => f.usuarioId == widget.cuenta).firstOrNull;
      final recientes = [...gastos]..sort((a, b) => b.fecha.compareTo(a.fecha));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          if (cita != null)
            ProximoPartido(
              actividad: cita,
              equipo: widget.temporada.datos.equipo,
              ahora: ahora,
              compacto: true,
            ),
          // Las cifras de la temporada, como el marcador de un pabellón.
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.55,
            children: [
              _Cifra(
                '${agenda.where((a) => a.categoria == CategoriaActividad.partido).length}',
                'Partidos',
              ),
              _Cifra(
                '${agenda.where((a) => a.categoria == CategoriaActividad.entrenamiento).length}',
                'Entrenamientos',
              ),
              _Cifra(euros(gastos.fold(0, (s, g) => s + g.importe)), 'Gastado'),
              _Cifra('${miembros.length}', 'Miembros'),
            ],
          ),
          if (mio != null)
            _Bloque(
              titulo: 'Tu saldo',
              accion: 'Ver balance',
              alAccion: () => widget.alIr(SeccionTemporada.balance),
              child: _MiSaldo(
                saldo: mio.saldo,
                total: gastos.fold(0, (s, g) => s + g.importe),
              ),
            ),
          _Bloque(
            titulo: 'Plantilla',
            accion: 'Ver equipo',
            alAccion: () => widget.alIr(SeccionTemporada.miembros),
            child: _Plantilla(miembros: miembros, cuenta: widget.cuenta),
          ),
          _Bloque(
            titulo: 'Últimos gastos',
            accion: 'Ver todos',
            alAccion: () => widget.alIr(SeccionTemporada.gastos),
            child: recientes.isEmpty
                ? Text(
                    'Aún no hay gastos.',
                    style: Theme.of(context).textTheme.bodySmall,
                  )
                : Column(
                    spacing: 10,
                    children: [
                      for (final g in recientes.take(3))
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    g.concepto,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    'Pagó ${nombres[g.pagadorId] ?? 'antiguo miembro'}, '
                                    '${fechaCorta(g.fecha)}',
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              euros(g.importe),
                              style: const TextStyle(
                                fontFamily: TemaSquadra.titular,
                                fontSize: 18,
                                color: TemaSquadra.destacado,
                                fontFeatures: TemaSquadra.cifras,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
          ),
        ],
      );
    },
  );
}

class _Bloque extends StatelessWidget {
  const _Bloque({
    required this.titulo,
    required this.accion,
    required this.alAccion,
    required this.child,
  });

  final String titulo, accion;
  final VoidCallback alAccion;
  final Widget child;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 6, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    titulo,
                    style: Theme.of(context).textTheme.headlineSmall
                        ?.copyWith(fontSize: 20),
                  ),
                ),
              ),
              TextButton(onPressed: alAccion, child: Text(accion)),
            ],
          ),
          Padding(padding: const EdgeInsets.only(right: 10), child: child),
        ],
      ),
    ),
  );
}

class _MiSaldo extends StatelessWidget {
  const _MiSaldo({required this.saldo, required this.total});
  final int saldo, total;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(estadoSaldo(saldo), style: Theme.of(context).textTheme.bodySmall),
      Text(
        euros(saldo.abs()),
        style: TextStyle(
          fontFamily: TemaSquadra.titular,
          fontSize: 34,
          height: 1.1,
          color: saldo > 0
              ? TemaSquadra.destacado
              : saldo < 0
              ? TemaSquadra.acento
              : TemaSquadra.tinta,
          fontFeatures: TemaSquadra.cifras,
        ),
      ),
      Text(
        'De ${euros(total)} gastados en la temporada.',
        style: Theme.of(context).textTheme.bodySmall,
      ),
    ],
  );
}

class _Plantilla extends StatelessWidget {
  const _Plantilla({required this.miembros, required this.cuenta});
  final List<MiembroEquipo> miembros;
  final String cuenta;

  @override
  Widget build(BuildContext context) {
    final visibles = miembros.take(6).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        // Caras solapadas, como un grupo en la foto de equipo.
        SizedBox(
          height: 40,
          width: 40 + 28.0 * (visibles.length - 1).clamp(0, 5),
          child: Stack(
            children: [
              for (final (i, m) in visibles.indexed)
                Positioned(
                  left: i * 28.0,
                  child: CircleAvatar(
                    radius: 20,
                    backgroundColor: TemaSquadra.superficie,
                    child: CircleAvatar(
                      radius: 17,
                      backgroundColor: TemaSquadra.tonoPersona(m.usuarioId).$1,
                      foregroundColor: TemaSquadra.tonoPersona(m.usuarioId).$2,
                      child: ExcludeSemantics(
                        child: Text(
                          m.nombre.characters.firstOrNull?.toUpperCase() ?? '·',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Text(
          [
            for (final m in visibles)
              m.usuarioId == cuenta ? '${m.nombre} (tú)' : m.nombre,
          ].join(', '),
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        Text(
          miembros.length == 1 ? '1 miembro' : '${miembros.length} miembros',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }
}

class _Cifra extends StatelessWidget {
  const _Cifra(this.valor, this.etiqueta);
  final String valor, etiqueta;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: TemaSquadra.superficie,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: TemaSquadra.borde),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              valor,
              style: const TextStyle(
                fontFamily: TemaSquadra.titular,
                fontSize: 30,
                height: 1.1,
                color: TemaSquadra.tinta,
                fontFeatures: TemaSquadra.cifras,
              ),
            ),
          ),
          Text(
            etiqueta,
            style: const TextStyle(fontSize: 13, color: TemaSquadra.tenue),
          ),
        ],
      ),
    ),
  );
}
