import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/plantilla/foto_carta.dart';
import 'package:squadra/tema/tema_squadra.dart';

/// Lo que enseña la carta. Nada de dinero: deber o tener a favor no dice nada
/// de un jugador y la plantilla la ve todo el equipo.
class DatosCarta {
  const DatosCarta({
    required this.nombre,
    required this.posicion,
    this.dorsal,
    this.usuarioId,
    this.fotoRevision,
    this.escudo,
    this.estadisticas,
  });

  final String nombre;

  /// Abreviatura de tres letras: POR, CIE, ALA, PIV o el cargo (ENT, RES…).
  final String posicion;
  final int? dorsal;
  final Uint8List? escudo;
  final String? usuarioId, fotoRevision;
  final EstadisticasCarta? estadisticas;
}

/// El nombre entero de una abreviatura de [abreviaturaPosicion].
String nombrePosicion(String abreviatura) => switch (abreviatura) {
  'POR' => 'Portero',
  'CIE' => 'Cierre',
  'ALA' => 'Ala',
  'PIV' => 'Pívot',
  'RES' => 'Responsable',
  'ENT' => 'Entrenador',
  'CAP' => 'Capitán',
  'NUE' => 'Nuevo fichaje',
  _ => 'Jugador',
};

/// Carta de jugador al estilo de los cromos de fútbol. Se dibuja siempre a
/// 150 × 212 y se escala entera, así ninguna pieza se descuadra.
class CartaJugador extends StatelessWidget {
  const CartaJugador(this.datos, {super.key, this.ancho = 150, this.foto});

  final DatosCarta datos;
  final double ancho;
  final ImageProvider? foto;

  static const _base = Size(150, 212);

  @override
  Widget build(BuildContext context) {
    // En plata; quien ha sido MVP alguna vez pasa a oro.
    final stats = datos.estadisticas;
    final oro = (stats?.mvps ?? 0) > 0;
    final claro = oro ? const Color(0xFFFFF4CF) : const Color(0xFFFFFFFF);
    final medio = oro ? const Color(0xFFE8C25A) : const Color(0xFFCFD5DD);
    final oscuro = oro ? const Color(0xFFA9822A) : const Color(0xFF8F98A5);
    const tinta = Color(0xFF22262C);
    final jugados = stats != null && stats.partidos > 0;
    final imagen = foto ?? fotoDeCarta(datos.usuarioId, datos.fotoRevision);
    final silueta = CustomPaint(
      painter: _Silueta(camiseta: Color.lerp(oscuro, tinta, .45)!),
    );
    return Semantics(
      label: [
        '${datos.nombre}, ${nombrePosicion(datos.posicion)}'
            '${datos.dorsal == null ? '' : ', dorsal ${datos.dorsal}'}',
        if (jugados)
          '${stats.partidos} ${stats.partidos == 1 ? 'partido' : 'partidos'}, '
              '${stats.goles} goles, ${stats.asistencias} asistencias',
        if (oro) 'MVP ${stats!.mvps == 1 ? 'una vez' : '${stats.mvps} veces'}',
        if (stats?.mvpUltimo ?? false) 'MVP del último partido',
      ].join(', '),
      excludeSemantics: true,
      child: SizedBox(
        width: ancho,
        height: ancho * _base.height / _base.width,
        child: FittedBox(
          child: SizedBox.fromSize(
            size: _base,
            // La sombra sigue el escudo; una caja asomaba por las esquinas.
            child: PhysicalShape(
              clipper: const _Escudo(),
              color: medio,
              elevation: 12,
              clipBehavior: Clip.antiAlias,
              shadowColor: const Color(0xFF000000),
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [claro, medio, oscuro, medio],
                    stops: const [0, .3, .7, 1],
                  ),
                ),
                child: DefaultTextStyle(
                  style: TextStyle(
                    color: tinta,
                    fontFamily: TemaSquadra.marcador,
                    fontWeight: FontWeight.w600,
                    height: 1,
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        left: 7,
                        top: 19,
                        width: 35,
                        child: Column(
                          children: [
                            FittedBox(
                              child: Text(
                                datos.posicion,
                                style: const TextStyle(fontSize: 28),
                              ),
                            ),
                            if (datos.dorsal case final numero?)
                              FittedBox(
                                child: Text(
                                  '$numero',
                                  style: const TextStyle(fontSize: 34),
                                ),
                              ),
                            const SizedBox(height: 5),
                            if (datos.escudo case final imagen?)
                              Image.memory(
                                imagen,
                                width: 20,
                                height: 20,
                                fit: BoxFit.contain,
                              )
                            else
                              Container(
                                width: 20,
                                height: 20,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(color: tinta, width: 1.5),
                                ),
                                child: const Text(
                                  'SQ',
                                  style: TextStyle(fontSize: 10),
                                ),
                              ),
                          ],
                        ),
                      ),
                      Positioned(
                        right: 7,
                        top: 17,
                        width: 98,
                        height: 98,
                        child: imagen == null
                            ? silueta
                            : ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image(
                                  image: imagen,
                                  fit: BoxFit.cover,
                                  frameBuilder: (_, child, frame, _) =>
                                      frame == null ? silueta : child,
                                  errorBuilder: (_, _, _) => silueta,
                                ),
                              ),
                      ),
                      Positioned(
                        left: 14,
                        right: 14,
                        top: 124,
                        height: 27,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border.symmetric(
                              horizontal: BorderSide(
                                color: tinta.withValues(alpha: .25),
                              ),
                            ),
                          ),
                          child: Center(
                            child: Text(
                              datos.nombre.toUpperCase(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 22),
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        left: 14,
                        right: 14,
                        top: 159,
                        child: _Puesto(datos, tinta),
                      ),
                      if (jugados)
                        Positioned(
                          left: 18,
                          right: 18,
                          top: 175,
                          height: 18,
                          child: FittedBox(
                            child: Row(
                              spacing: 10,
                              children: [
                                _Cifra('PJ', stats.partidos),
                                _Cifra('G', stats.goles),
                                _Cifra('A', stats.asistencias),
                              ],
                            ),
                          ),
                        ),
                      if (stats?.mvpUltimo ?? false)
                        const Positioned(
                          right: 4,
                          top: 10,
                          width: 46,
                          height: 20,
                          child: FittedBox(child: _DistintivoMvp()),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Una estadística de la carta: la cifra grande y su sigla al lado.
class _Cifra extends StatelessWidget {
  const _Cifra(this.sigla, this.valor);
  final String sigla;
  final int valor;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.baseline,
    textBaseline: TextBaseline.alphabetic,
    children: [
      Text(
        '$valor',
        style: const TextStyle(fontSize: 17, fontFeatures: TemaSquadra.cifras),
      ),
      const SizedBox(width: 2),
      Text(
        sigla,
        style: const TextStyle(
          fontFamily: 'Barlow',
          fontWeight: FontWeight.w800,
          fontSize: 8,
        ),
      ),
    ],
  );
}

/// Insignia dorada del MVP del último partido.
class _DistintivoMvp extends StatelessWidget {
  const _DistintivoMvp();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: const Color(0xFF1A1405),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: TemaSquadra.acento, width: 1.5),
    ),
    child: const Padding(
      padding: EdgeInsets.fromLTRB(4, 2, 6, 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.star, size: 11, color: TemaSquadra.acento),
          SizedBox(width: 2),
          Text(
            'MVP',
            style: TextStyle(fontSize: 12, color: TemaSquadra.acento),
          ),
        ],
      ),
    ),
  );
}

/// Debajo del nombre, el puesto con todas sus letras.
class _Puesto extends StatelessWidget {
  const _Puesto(this.datos, this.tinta);
  final DatosCarta datos;
  final Color tinta;

  @override
  Widget build(BuildContext context) => Text(
    nombrePosicion(datos.posicion).toUpperCase(),
    maxLines: 1,
    textAlign: TextAlign.center,
    style: TextStyle(
      fontFamily: 'Barlow',
      fontWeight: FontWeight.w800,
      fontSize: 12,
      letterSpacing: .8,
      color: tinta.withValues(alpha: .85),
    ),
  );
}

/// Escudo con las esquinas superiores recortadas y la punta baja poco marcada.
class _Escudo extends CustomClipper<Path> {
  const _Escudo();

  @override
  Path getClip(Size t) => Path()
    ..moveTo(t.width * .14, 0)
    ..lineTo(t.width * .86, 0)
    ..lineTo(t.width, t.height * .07)
    ..lineTo(t.width, t.height * .9)
    ..lineTo(t.width / 2, t.height)
    ..lineTo(0, t.height * .9)
    ..lineTo(0, t.height * .07)
    ..close();

  @override
  bool shouldReclip(_Escudo anterior) => false;
}

/// Busto con camiseta mientras se carga el retrato o si el perfil no tiene foto.
class _Silueta extends CustomPainter {
  const _Silueta({required this.camiseta});
  final Color camiseta;

  @override
  void paint(Canvas canvas, Size t) {
    final w = t.width;
    canvas.drawCircle(
      Offset(w / 2, w * .32),
      w * .17,
      Paint()..color = const Color(0x2EFFFFFF),
    );
    final cuerpo = Path()
      ..moveTo(w * .14, w)
      ..cubicTo(w * .14, w * .68, w * .3, w * .57, w * .5, w * .57)
      ..cubicTo(w * .7, w * .57, w * .86, w * .68, w * .86, w)
      ..close();
    canvas.drawPath(cuerpo, Paint()..color = camiseta);
    canvas.drawPath(
      Path()
        ..moveTo(w * .4, w * .59)
        ..lineTo(w * .5, w * .7)
        ..lineTo(w * .6, w * .59),
      Paint()
        ..color = const Color(0x59000000)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );
  }

  @override
  bool shouldRepaint(_Silueta anterior) => anterior.camiseta != camiseta;
}

/// Tres letras para la carta: la posición en la pista o, si no la tiene, el cargo.
String abreviaturaPosicion(String? posicion, String cargo) =>
    switch (posicion) {
      'portero' => 'POR',
      'cierre' => 'CIE',
      'ala' => 'ALA',
      'pivot' => 'PIV',
      _ => switch (cargo) {
        'responsable' => 'RES',
        'entrenador' => 'ENT',
        'capitan' => 'CAP',
        _ => 'JUG',
      },
    };

/// Las cartas de todos los miembros, en el orden de [miembros].
List<(MiembroEquipo, DatosCarta)> cartasDelEquipo(
  List<MiembroEquipo> miembros, {
  Uint8List? escudo,
  Map<String, EstadisticasCarta> estadisticas = const {},
}) => [
  for (final m in miembros)
    (
      m,
      DatosCarta(
        nombre: m.nombre,
        escudo: escudo,
        posicion: abreviaturaPosicion(m.posicion, m.cargo),
        dorsal: m.dorsal,
        usuarioId: m.usuarioId,
        fotoRevision: m.fotoRevision,
        estadisticas: estadisticas[m.usuarioId],
      ),
    ),
];
