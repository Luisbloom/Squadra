import 'package:flutter/material.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/tema/tema_squadra.dart';

/// Lo que enseña la carta. Nada de dinero: deber o tener a favor no dice nada
/// de un jugador y la plantilla la ve todo el equipo.
class DatosCarta {
  const DatosCarta({required this.nombre, required this.posicion, this.dorsal});

  final String nombre;

  /// Abreviatura de tres letras: POR, CIE, ALA, PIV o el cargo (ENT, RES…).
  final String posicion;
  final int? dorsal;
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
  const CartaJugador(this.datos, {super.key, this.ancho = 150});

  final DatosCarta datos;
  final double ancho;

  static const _base = Size(150, 212);

  @override
  Widget build(BuildContext context) {
    // Todas iguales, en plata, hasta que haya estadísticas de juego.
    const claro = Color(0xFFFFFFFF), medio = Color(0xFFCFD5DD);
    const oscuro = Color(0xFF8F98A5), tinta = Color(0xFF22262C);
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
                          left: 10,
                          top: 16,
                          width: 48,
                          child: Column(
                            children: [
                              FittedBox(
                                child: Text(
                                  datos.posicion,
                                  style: const TextStyle(fontSize: 28),
                                ),
                              ),
                              const SizedBox(height: 5),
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
                          right: 10,
                          top: 12,
                          width: 82,
                          height: 82,
                          child: CustomPaint(
                            painter: _Silueta(
                              camiseta: Color.lerp(oscuro, tinta, .45)!,
                              dorsal: datos.dorsal,
                            ),
                          ),
                        ),
                        Positioned(
                          left: 14,
                          right: 14,
                          top: 98,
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
                          top: 131,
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

/// Busto con camiseta y dorsal, mientras no haya fotos de perfil.
class _Silueta extends CustomPainter {
  const _Silueta({required this.camiseta, required this.dorsal});
  final Color camiseta;
  final int? dorsal;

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
    if (dorsal case final numero?) {
      final texto = TextPainter(
        text: TextSpan(
          text: '$numero',
          style: TextStyle(
            fontFamily: TemaSquadra.marcador,
            fontWeight: FontWeight.w600,
            fontSize: w * .26,
            color: const Color(0x73000000),
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      texto.paint(
        canvas,
        Offset((w - texto.width) / 2, w - texto.height * .92),
      );
    }
  }

  @override
  bool shouldRepaint(_Silueta anterior) =>
      anterior.camiseta != camiseta || anterior.dorsal != dorsal;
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
  List<MiembroEquipo> miembros,
) => [
  for (final m in miembros)
    (
      m,
      DatosCarta(
        nombre: m.nombre,
        posicion: abreviaturaPosicion(m.posicion, m.cargo),
        dorsal: m.dorsal,
      ),
    ),
];
