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
