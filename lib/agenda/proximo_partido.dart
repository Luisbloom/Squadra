import 'package:flutter/material.dart';
import 'package:squadra/agenda/actividad.dart';
import 'package:squadra/tema/marco_club.dart';
import 'package:squadra/tema/pista.dart';
import 'package:squadra/tema/tema_squadra.dart';

/// La actividad que toca ahora: el próximo partido si lo hay; si no, la
/// siguiente actividad. `null` si ya no queda ninguna.
Actividad? proximaActividad(List<Actividad> actividades, DateTime ahora) {
  DateTime momento(Actividad a) {
    final partes = a.inicio.split(':');
    return DateTime(
      a.fecha.year,
      a.fecha.month,
      a.fecha.day,
      int.parse(partes[0]) % 24,
      int.parse(partes[1]),
    );
  }

  final pendientes =
      actividades.where((a) => !momento(a).isBefore(ahora)).toList()
        ..sort((a, b) => momento(a).compareTo(momento(b)));
  return pendientes
          .where((a) => a.categoria == CategoriaActividad.partido)
          .firstOrNull ??
      pendientes.firstOrNull;
}

/// «Hoy», «Mañana» o «Faltan 5 días».
String cuentaAtras(DateTime fecha, DateTime ahora) {
  final dias = DateTime(
    fecha.year,
    fecha.month,
    fecha.day,
  ).difference(DateTime(ahora.year, ahora.month, ahora.day)).inDays;
  return switch (dias) {
    <= 0 => 'Hoy',
    1 => 'Mañana',
    _ => 'Faltan $dias días',
  };
}

const _dias = [
  'lunes',
  'martes',
  'miércoles',
  'jueves',
  'viernes',
  'sábado',
  'domingo',
];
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

/// Tarjeta de la próxima cita con el aire de un marcador de partido.
class ProximoPartido extends StatelessWidget {
  const ProximoPartido({
    super.key,
    required this.actividad,
    required this.equipo,
    required this.ahora,
    this.compacto = false,
    this.imagen,
  });

  /// Foto de fondo en `recursos/imagenes`; sin ella, la pista dibujada.
  final String? imagen;
  final Actividad actividad;
  final String equipo;
  final DateTime ahora;

  /// Versión estrecha para el panel lateral del portátil.
  final bool compacto;

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    final partido = actividad.categoria == CategoriaActividad.partido;
    final rival = partido
        ? RegExp(
            r'(?:contra|vs\.?|frente a)\s+(.+)$',
            caseSensitive: false,
          ).firstMatch(actividad.titulo)?.group(1)
        : null;
    final fecha = actividad.fecha;
    final dia =
        '${_dias[fecha.weekday - 1]} ${fecha.day} ${_meses[fecha.month - 1]}';
    final lugar = actividad.pabellon ?? actividad.direccion;
    final hora = Transform(
      // Cifras inclinadas, como las de un marcador.
      transform: Matrix4.skewX(-.12),
      alignment: Alignment.center,
      child: Text(
        actividad.inicio,
        style: textos.displaySmall?.copyWith(
          fontSize: compacto ? 36 : 52,
          color: TemaSquadra.destacado,
          fontFeatures: TemaSquadra.cifras,
        ),
      ),
    );
    return Semantics(
      container: true,
      label:
          '${partido ? 'Próximo partido' : 'Próxima actividad'}: '
          '${actividad.titulo}, $dia a las ${actividad.inicio}'
          '${lugar == null ? '' : ' en $lugar'}. ${cuentaAtras(fecha, ahora)}.',
      excludeSemantics: true,
      child: _Fondo(
        imagen: imagen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      partido ? 'Próximo partido' : 'Próxima actividad',
                      style: textos.titleSmall?.copyWith(
                        color: TemaSquadra.linea.withValues(alpha: .8),
                      ),
                    ),
                  ),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: TemaSquadra.accion,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3,
                      ),
                      child: Text(
                        cuentaAtras(fecha, ahora),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: TemaSquadra.sobreAccion,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (rival != null)
                Row(
                  children: [
                    Expanded(
                      child: _Equipo(
                        nombre: equipo,
                        propio: true,
                        compacto: compacto,
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: hora,
                    ),
                    Expanded(
                      child: _Equipo(
                        nombre: rival,
                        propio: false,
                        compacto: compacto,
                      ),
                    ),
                  ],
                )
              else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  spacing: 16,
                  children: [
                    hora,
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          actividad.titulo,
                          style: textos.headlineSmall?.copyWith(
                            color: TemaSquadra.linea,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              const SizedBox(height: 10),
              Text(
                [
                  '${dia[0].toUpperCase()}${dia.substring(1)}',
                  ?lugar,
                ].join(' en '),
                textAlign: rival != null ? TextAlign.center : TextAlign.start,
                style: textos.bodyLarge?.copyWith(color: TemaSquadra.linea),
              ),
              if (actividad.convocatoria case final cita?)
                Text(
                  'Convocatoria a las $cita',
                  textAlign: rival != null ? TextAlign.center : TextAlign.start,
                  style: textos.bodyMedium?.copyWith(
                    color: TemaSquadra.linea.withValues(alpha: .8),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Escudo y nombre. El propio lleva la marca de Squadra; el rival, sus
/// iniciales.
class _Equipo extends StatelessWidget {
  const _Equipo({
    required this.nombre,
    required this.propio,
    this.compacto = false,
  });
  final String nombre;
  final bool propio, compacto;

  @override
  Widget build(BuildContext context) {
    final iniciales = nombre
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty && p[0] == p[0].toUpperCase())
        .take(2)
        .map((p) => p[0])
        .join();
    return Column(
      spacing: 8,
      children: [
        Container(
          width: compacto ? 46 : 64,
          height: compacto ? 46 : 64,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: propio ? TemaSquadra.accion : TemaSquadra.linea,
            border: Border.all(color: TemaSquadra.linea, width: 3),
          ),
          alignment: Alignment.center,
          child: propio
              ? MarcaSquadra(
                  tamano: compacto ? 26 : 36,
                  color: TemaSquadra.sobreAccion,
                )
              : Text(
                  iniciales,
                  style: TextStyle(
                    fontFamily: TemaSquadra.titular,
                    fontSize: compacto ? 18 : 24,
                    color: TemaSquadra.pistaProfunda,
                  ),
                ),
        ),
        Text(
          nombre,
          textAlign: TextAlign.center,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: compacto ? 14 : 16,
            fontWeight: FontWeight.w700,
            color: TemaSquadra.linea,
          ),
        ),
      ],
    );
  }
}

class _Fondo extends StatelessWidget {
  const _Fondo({required this.imagen, required this.child});
  final String? imagen;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (imagen == null) return FondoPista(radio: 16, child: child);
    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Stack(
        children: [
          Positioned.fill(
            child: Image.asset(
              'recursos/imagenes/$imagen.jpg',
              fit: BoxFit.cover,
              alignment: const Alignment(.6, -.3),
              excludeFromSemantics: true,
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    TemaSquadra.pistaNoche.withValues(alpha: .96),
                    TemaSquadra.pistaNoche.withValues(alpha: .78),
                    TemaSquadra.pistaNoche.withValues(alpha: .35),
                  ],
                  stops: const [0, .55, 1],
                ),
              ),
            ),
          ),
          const Positioned.fill(
            child: CustomPaint(painter: PintorPista(opacidad: .1)),
          ),
          child,
        ],
      ),
    );
  }
}
