import 'dart:math';

import 'package:flutter/material.dart';
import 'package:squadra/tema/tema_squadra.dart';

/// Las líneas de una pista de fútbol sala: banda, medio campo, círculo
/// central y las dos áreas en D. Se dibujan en horizontal y se recortan al
/// tamaño de la cabecera, como si la cámara mirase una parte de la pista.
class PintorPista extends CustomPainter {
  const PintorPista({this.opacidad = .2});
  final double opacidad;

  @override
  void paint(Canvas canvas, Size size) {
    final trazo = Paint()
      ..color = TemaSquadra.linea.withValues(alpha: opacidad)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    // La pista mide 40 × 20 m; ocupa el alto y se centra a lo ancho.
    final alto = max(size.height * 1.15, 220.0);
    final escala = alto / 20;
    final ancho = 40 * escala;
    final origen = Offset((size.width - ancho) / 2, (size.height - alto) / 2);
    Offset m(double x, double y) => origen + Offset(x * escala, y * escala);

    canvas.drawRect(Rect.fromPoints(m(0, 0), m(40, 20)), trazo);
    canvas.drawLine(m(20, 0), m(20, 20), trazo);
    canvas.drawCircle(m(20, 10), 3 * escala, trazo);
    canvas.drawCircle(m(20, 10), 3, trazo..style = PaintingStyle.fill);
    trazo.style = PaintingStyle.stroke;
    for (final lado in [0.0, 40.0]) {
      final hacia = lado == 0 ? 1.0 : -1.0;
      // Área: dos cuartos de círculo de 6 m unidos por una recta de 3,16 m.
      final area = Path()
        ..moveTo(m(lado, 2.42).dx, m(lado, 2.42).dy)
        ..arcTo(
          Rect.fromCircle(center: m(lado, 8.42), radius: 6 * escala),
          -pi / 2,
          hacia * pi / 2,
          false,
        )
        ..lineTo(m(lado + hacia * 6, 11.58).dx, m(lado + hacia * 6, 11.58).dy)
        ..arcTo(
          Rect.fromCircle(center: m(lado, 11.58), radius: 6 * escala),
          hacia > 0 ? 0 : pi,
          hacia * pi / 2,
          false,
        );
      canvas.drawPath(area, trazo);
      canvas.drawCircle(
        m(lado + hacia * 6, 10),
        3,
        trazo..style = PaintingStyle.fill,
      );
      canvas.drawCircle(m(lado + hacia * 10, 10), 3, trazo);
      trazo.style = PaintingStyle.stroke;
      // Portería.
      canvas.drawRect(
        Rect.fromPoints(m(lado, 8.5), m(lado - hacia * 1, 11.5)),
        trazo,
      );
    }
  }

  @override
  bool shouldRepaint(PintorPista anterior) => anterior.opacidad != opacidad;
}

/// Superficie de pista: degradado azul con las líneas del campo detrás.
class FondoPista extends StatelessWidget {
  const FondoPista({super.key, required this.child, this.radio = 0});
  final Widget child;
  final double radio;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(radio),
    child: DecoratedBox(
      decoration: const BoxDecoration(gradient: TemaSquadra.degradadoPista),
      child: CustomPaint(painter: const PintorPista(), child: child),
    ),
  );
}

/// Cabecera con fotografía del club: la foto a sangre, un velo azul de
/// pabellón para leer el texto y el borde inferior cortado en diagonal con
/// una franja granate. Al cambiar de foto, la nueva entra fundiéndose.
class FondoFoto extends StatelessWidget {
  const FondoFoto({
    super.key,
    required this.imagen,
    required this.child,
    this.alineacion = const Alignment(.4, -.2),
  });

  /// Nombre del archivo en `recursos/imagenes`, sin extensión.
  final String imagen;
  final Widget child;
  final Alignment alineacion;

  static const corte = 36.0;

  @override
  Widget build(BuildContext context) {
    final sinMovimiento = MediaQuery.disableAnimationsOf(context);
    return ClipPath(
      clipper: const _CorteDiagonal(),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedSwitcher(
              duration: sinMovimiento
                  ? Duration.zero
                  : const Duration(milliseconds: 450),
              child: Image.asset(
                'recursos/imagenes/$imagen.jpg',
                key: ValueKey(imagen),
                fit: BoxFit.cover,
                alignment: alineacion,
                width: double.infinity,
                height: double.infinity,
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) =>
                    const ColoredBox(color: TemaSquadra.pistaProfunda),
              ),
            ),
          ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [
                    TemaSquadra.pistaNoche.withValues(alpha: .97),
                    TemaSquadra.pistaProfunda.withValues(alpha: .82),
                    TemaSquadra.pistaProfunda.withValues(alpha: .28),
                  ],
                  stops: const [0, .5, 1],
                ),
              ),
            ),
          ),
          const Positioned.fill(child: CustomPaint(painter: _FranjaGranate())),
          Padding(
            padding: const EdgeInsets.only(bottom: corte),
            child: child,
          ),
        ],
      ),
    );
  }
}

class _CorteDiagonal extends CustomClipper<Path> {
  const _CorteDiagonal();

  @override
  Path getClip(Size size) => Path()
    ..lineTo(size.width, 0)
    ..lineTo(size.width, size.height - FondoFoto.corte)
    ..lineTo(0, size.height)
    ..close();

  @override
  bool shouldReclip(_CorteDiagonal anterior) => false;
}

class _FranjaGranate extends CustomPainter {
  const _FranjaGranate();

  @override
  void paint(Canvas canvas, Size size) {
    final banda = Path()
      ..moveTo(0, size.height - 7)
      ..lineTo(size.width, size.height - FondoFoto.corte - 7)
      ..lineTo(size.width, size.height - FondoFoto.corte)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(banda, Paint()..color = TemaSquadra.granate);
  }

  @override
  bool shouldRepaint(_FranjaGranate anterior) => false;
}
