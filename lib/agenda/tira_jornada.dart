import 'package:flutter/material.dart';
import 'package:squadra/agenda/actividad.dart';
import 'package:squadra/tema/tema_squadra.dart';

/// Una cita de la tira: la actividad y, si mezcla temporadas, de cuál es.
typedef CitaJornada = ({Actividad actividad, String? temporada, String id});

/// Las citas de hoy en adelante, ordenadas por fecha y hora.
List<CitaJornada> citasPendientes(List<CitaJornada> citas, DateTime ahora) {
  final hoy = DateTime(ahora.year, ahora.month, ahora.day);
  String clave(CitaJornada c) =>
      '${c.actividad.fecha.toIso8601String()} ${c.actividad.inicio}';
  return [
    for (final c in citas)
      if (!c.actividad.fecha.isBefore(hoy)) c,
  ]..sort((a, b) => clave(a).compareTo(clave(b)));
}

const _dias = ['lun', 'mar', 'mié', 'jue', 'vie', 'sáb', 'dom'];
const _meses = [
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

/// Fila deslizable de próximas citas, como la tira de partidos de una liga.
class TiraJornada extends StatelessWidget {
  const TiraJornada({super.key, required this.citas, this.alPulsar});

  final List<CitaJornada> citas;
  final ValueChanged<CitaJornada>? alPulsar;

  @override
  Widget build(BuildContext context) {
    if (citas.isEmpty) return const SizedBox.shrink();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            for (final cita in citas)
              _Cita(
                cita: cita,
                alPulsar: alPulsar == null ? null : () => alPulsar!(cita),
              ),
          ],
        ),
      ),
    );
  }
}

class _Cita extends StatelessWidget {
  const _Cita({required this.cita, this.alPulsar});
  final CitaJornada cita;
  final VoidCallback? alPulsar;

  @override
  Widget build(BuildContext context) {
    final a = cita.actividad;
    final partido = a.categoria == CategoriaActividad.partido;
    final dia =
        '${_dias[a.fecha.weekday - 1]} ${a.fecha.day} '
        '${_meses[a.fecha.month - 1]}';
    final color = partido ? TemaSquadra.accion : TemaSquadra.colorAgenda;
    return Material(
      color: TemaSquadra.superficie,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: TemaSquadra.borde),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: alPulsar,
        child: Container(
          width: 184,
          decoration: BoxDecoration(
            border: Border(top: BorderSide(color: color, width: 4)),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 4,
                  children: [
                    Text(
                      dia,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: TemaSquadra.tenue,
                      ),
                    ),
                    Text(
                      a.categoria.etiqueta,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: partido ? color : TemaSquadra.icono,
                      ),
                    ),
                  ],
                ),
                Text(
                  a.inicio,
                  style: TextStyle(
                    fontFamily: TemaSquadra.marcador,
                    fontWeight: FontWeight.w600,
                    fontSize: 36,
                    height: 1,
                    color: color,
                    fontFeatures: TemaSquadra.cifras,
                  ),
                ),
                Text(
                  a.titulo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: TemaSquadra.tinta,
                  ),
                ),
                if (cita.temporada ?? a.pabellon case final linea?)
                  Text(
                    linea,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: TemaSquadra.tenue,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
