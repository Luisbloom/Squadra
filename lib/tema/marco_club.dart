import 'dart:math';

import 'package:flutter/material.dart';
import 'package:squadra/tema/pista.dart';
import 'package:squadra/tema/tema_squadra.dart';

Duration duracionClub(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 260);

/// A partir de este ancho la app se organiza como en un portátil.
const anchoAmplio = 900.0;

/// Marca de Squadra: el pentágono central de un balón dentro de su contorno.
class MarcaSquadra extends StatelessWidget {
  const MarcaSquadra({
    super.key,
    this.tamano = 30,
    this.color = TemaSquadra.acento,
  });
  final double tamano;
  final Color color;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: CustomPaint(size: Size.square(tamano), painter: _PintorMarca(color)),
  );
}

class _PintorMarca extends CustomPainter {
  const _PintorMarca(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final escala = size.width / 28;
    final centro = Offset(size.width / 2, size.height / 2);
    canvas.drawCircle(
      centro,
      12.5 * escala,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2 * escala,
    );
    final pentagono = Path();
    for (var i = 0; i < 5; i++) {
      final angulo = -pi / 2 + i * 2 * pi / 5;
      final punto = centro + Offset(cos(angulo), sin(angulo)) * 5.8 * escala;
      i == 0
          ? pentagono.moveTo(punto.dx, punto.dy)
          : pentagono.lineTo(punto.dx, punto.dy);
    }
    canvas.drawPath(pentagono..close(), Paint()..color = color);
  }

  @override
  bool shouldRepaint(_PintorMarca anterior) => anterior.color != color;
}

/// Marca y nombre, con el botón de volver cuando la pantalla lo necesita.
/// [sobrePista] usa blanco para leerse sobre el azul de la pista.
class CabeceraSquadra extends StatelessWidget {
  const CabeceraSquadra({
    super.key,
    this.alVolver,
    this.etiquetaVolver = 'Volver',
    this.accion,
    this.sobrePista = true,
  });

  final VoidCallback? alVolver;
  final String etiquetaVolver;
  final Widget? accion;
  final bool sobrePista;

  @override
  Widget build(BuildContext context) {
    final color = sobrePista ? TemaSquadra.linea : TemaSquadra.tinta;
    return IconButtonTheme(
      data: IconButtonThemeData(
        style: IconButton.styleFrom(
          foregroundColor: color,
          minimumSize: const Size.square(44),
        ),
      ),
      child: SizedBox(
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
            MarcaSquadra(
              color: sobrePista ? TemaSquadra.linea : TemaSquadra.acento,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Squadra',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: TemaSquadra.titular,
                  fontSize: 24,
                  letterSpacing: .4,
                  color: color,
                ),
              ),
            ),
            ?accion,
          ],
        ),
      ),
    );
  }
}

/// Marco común del acceso y los formularios. En portátil, la pista a la
/// izquierda y el formulario a la derecha; en móvil, la pista arriba.
class MarcoClub extends StatelessWidget {
  const MarcoClub({
    super.key,
    required this.titulo,
    required this.child,
    this.descripcion,
    this.alVolver,
    this.etiquetaVolver = 'Volver',
    this.imagen = 'acceso',
  });

  /// Fotografía de la pista, en `recursos/imagenes`.
  final String imagen;
  final String titulo;
  final String? descripcion;
  final Widget child;
  final VoidCallback? alVolver;
  final String etiquetaVolver;

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    final amplio = MediaQuery.sizeOf(context).width >= anchoAmplio;
    final teclado = MediaQuery.viewInsetsOf(context).bottom > 0;
    final cabecera = CabeceraSquadra(
      alVolver: alVolver,
      etiquetaVolver: etiquetaVolver,
    );
    final titular = Semantics(
      header: true,
      child: Text(
        titulo,
        style: (amplio ? textos.displaySmall : textos.headlineLarge)?.copyWith(
          color: TemaSquadra.linea,
          fontSize: amplio ? 64 : null,
        ),
      ),
    );
    final subtitulo = descripcion == null
        ? null
        : Text(
            descripcion!,
            style: textos.bodyLarge?.copyWith(
              color: TemaSquadra.linea.withValues(alpha: .86),
            ),
          );
    final formulario = Padding(
      padding: EdgeInsets.fromLTRB(20, amplio ? 48 : 24, 20, 32),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: child,
        ),
      ),
    );

    if (amplio) {
      return Scaffold(
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 5,
              child: FondoFoto(
                imagen: imagen,
                child: SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(28, 12, 48, 24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        cabecera,
                        const Spacer(),
                        titular,
                        if (subtitulo != null) ...[
                          const SizedBox(height: 12),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 520),
                            child: subtitulo,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              flex: 4,
              child: SafeArea(
                child: LayoutBuilder(
                  builder: (context, limites) => SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: limites.maxHeight),
                      child: Center(child: formulario),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }
    return Scaffold(
      body: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FondoFoto(
              imagen: imagen,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(12, 0, 20, teclado ? 16 : 28),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      cabecera,
                      // Con el teclado cerrado la pista gana presencia.
                      SizedBox(
                        height: teclado
                            ? 4
                            : max(28, MediaQuery.sizeOf(context).height * .14),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 8,
                          children: [titular, ?subtitulo],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            SafeArea(top: false, child: formulario),
          ],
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
      borderRadius: BorderRadius.circular(12),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      child: Text(
        texto,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: TemaSquadra.acentoTinta,
        ),
      ),
    ),
  );
}
