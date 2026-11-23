import 'dart:math';

import 'package:flutter/material.dart';
import 'package:squadra/tema/tema_squadra.dart';

Duration duracionClub(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 220);

/// Marca de Squadra: el pentágono central de un balón dentro de su contorno.
class MarcaSquadra extends StatelessWidget {
  const MarcaSquadra({super.key, this.tamano = 28});
  final double tamano;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(
      size: Size.square(tamano),
      painter: const _PintorMarca(),
    ),
  );
}

class _PintorMarca extends CustomPainter {
  const _PintorMarca();

  @override
  void paint(Canvas canvas, Size size) {
    final escala = size.width / 28;
    final centro = Offset(size.width / 2, size.height / 2);
    canvas.drawCircle(
      centro,
      12.5 * escala,
      Paint()
        ..color = TemaSquadra.acento
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * escala,
    );
    final pentagono = Path();
    for (var i = 0; i < 5; i++) {
      final angulo = -pi / 2 + i * 2 * pi / 5;
      final punto = centro + Offset(cos(angulo), sin(angulo)) * 5.6 * escala;
      i == 0
          ? pentagono.moveTo(punto.dx, punto.dy)
          : pentagono.lineTo(punto.dx, punto.dy);
    }
    canvas.drawPath(pentagono..close(), Paint()..color = TemaSquadra.acento);
  }

  @override
  bool shouldRepaint(_PintorMarca oldDelegate) => false;
}

/// Marca y nombre, con el botón de volver cuando la pantalla lo necesita.
class CabeceraSquadra extends StatelessWidget {
  const CabeceraSquadra({
    super.key,
    this.alVolver,
    this.etiquetaVolver = 'Volver',
    this.accion,
  });

  final VoidCallback? alVolver;
  final String etiquetaVolver;
  final Widget? accion;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 56,
    child: Row(
      children: [
        if (alVolver != null)
          IconButton(
            tooltip: etiquetaVolver,
            onPressed: alVolver,
            icon: const Icon(Icons.arrow_back),
          )
        else
          const SizedBox(width: 4),
        const MarcaSquadra(),
        const SizedBox(width: 10),
        const Flexible(
          child: Text(
            'Squadra',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              letterSpacing: -.2,
              color: TemaSquadra.tinta,
            ),
          ),
        ),
        const Spacer(),
        ?accion,
      ],
    ),
  );
}

/// Marco común de los formularios: cabecera, título y una columna legible.
class MarcoClub extends StatelessWidget {
  const MarcoClub({
    super.key,
    required this.titulo,
    required this.child,
    this.descripcion,
    this.alVolver,
    this.etiquetaVolver = 'Volver',
  });

  final String titulo;
  final String? descripcion;
  final Widget child;
  final VoidCallback? alVolver;
  final String etiquetaVolver;

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    final amplio = MediaQuery.sizeOf(context).width >= 780;
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CabeceraSquadra(
                    alVolver: alVolver,
                    etiquetaVolver: etiquetaVolver,
                  ),
                  SizedBox(height: amplio ? 48 : 24),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(titulo, style: textos.headlineLarge),
                        ),
                        if (descripcion != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            descripcion!,
                            style: textos.bodyMedium?.copyWith(
                              color: TemaSquadra.tenue,
                            ),
                          ),
                        ],
                        const SizedBox(height: 24),
                        child,
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Etiqueta pequeña junto a un valor: cargo, estado o aviso.
class PastillaSquadra extends StatelessWidget {
  const PastillaSquadra(this.texto, {super.key});
  final String texto;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: TemaSquadra.acentoSuave,
      borderRadius: BorderRadius.circular(11),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      child: Text(
        texto,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: TemaSquadra.acentoTinta,
        ),
      ),
    ),
  );
}
