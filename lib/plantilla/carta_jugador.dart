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
  });

  final String nombre;

  /// Abreviatura de tres letras: POR, CIE, ALA, PIV o el cargo (ENT, RES…).
  final String posicion;
  final int? dorsal;
  final Uint8List? escudo;
  final String? usuarioId, fotoRevision;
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
    // Todas iguales, en plata, hasta que haya estadísticas de juego.
    const claro = Color(0xFFFFFFFF), medio = Color(0xFFCFD5DD);
    const oscuro = Color(0xFF8F98A5), tinta = Color(0xFF22262C);
    final imagen = foto ?? fotoDeCarta(datos.usuarioId, datos.fotoRevision);
    final silueta = CustomPaint(
      painter: _Silueta(camiseta: Color.lerp(oscuro, tinta, .45)!),
    );
    return Semantics(
      label:
          '${datos.nombre}, ${nombrePosicion(datos.posicion)}'
          '${datos.dorsal == null ? '' : ', dorsal ${datos.dorsal}'}',
      excludeSemantics: true,
      child: SizedBox(
        width: ancho,
        height: ancho * _base.height / _base.width,
        child: FittedBox(
          child: SizedBox.fromSize(
            size: _base,
            child: DecoratedBox(
              decoration: const BoxDecoration(
                boxShadow: [
                  BoxShadow(
                    color: Color(0x73000000),
                    blurRadius: 18,
                    offset: Offset(0, 10),
                  ),
                ],
              ),
              child: ClipPath(
                clipper: const _Escudo(),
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
                                    border: Border.all(
                                      color: tinta,
                                      width: 1.5,
                                    ),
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
                      ],
                    ),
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
      ),
    ),
];
