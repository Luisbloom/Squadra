import 'package:flutter/material.dart';
import 'package:squadra/tema/tema_squadra.dart';

/// Aplica el color de una sección a todo lo que hay dentro: botones,
/// selecciones, progreso y foco. Así cada hoja se reconoce por su color.
class ColorSeccion extends StatelessWidget {
  const ColorSeccion({super.key, required this.color, required this.child});
  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    // El texto sobre el color de sección es oscuro: todos son colores vivos.
    const sobre = Color(0xFF0E1013);
    return Theme(
      data: tema.copyWith(
        colorScheme: tema.colorScheme.copyWith(
          primary: color,
          onPrimary: sobre,
          secondary: color,
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: tema.filledButtonTheme.style?.copyWith(
            backgroundColor: WidgetStateProperty.resolveWith(
              (e) => e.contains(WidgetState.disabled)
                  ? TemaSquadra.control
                  : color,
            ),
            foregroundColor: const WidgetStatePropertyAll(sobre),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: tema.textButtonTheme.style?.copyWith(
            foregroundColor: WidgetStatePropertyAll(color),
          ),
        ),
        progressIndicatorTheme: tema.progressIndicatorTheme.copyWith(
          color: color,
        ),
        chipTheme: tema.chipTheme.copyWith(
          selectedColor: Color.alphaBlend(
            color.withValues(alpha: .12),
            TemaSquadra.superficie,
          ),
          side: WidgetStateBorderSide.resolveWith(
            (estados) => BorderSide(
              color: estados.contains(WidgetState.selected)
                  ? color
                  : TemaSquadra.control,
            ),
          ),
          labelStyle: tema.chipTheme.labelStyle?.copyWith(
            color: TemaSquadra.tinta,
          ),
        ),
      ),
      child: child,
    );
  }
}

/// La carpeta del entrenador: tablero gris con su pinza y, dentro, la hoja
/// cuadriculada con una franja del color de la sección.
class CarpetaEntrenador extends StatelessWidget {
  const CarpetaEntrenador({
    super.key,
    required this.color,
    required this.child,
  });

  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      Container(
        margin: const EdgeInsets.only(top: 14),
        padding: const EdgeInsets.fromLTRB(12, 34, 12, 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [TemaSquadra.pista, TemaSquadra.pistaProfunda],
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x80000000),
              blurRadius: 30,
              offset: Offset(0, 16),
            ),
          ],
        ),
        child: HojaCuadriculada(color: color, child: child),
      ),
      // La pinza metálica que sujeta la hoja.
      Positioned(
        top: 0,
        left: 0,
        right: 0,
        child: Center(
          child: Container(
            width: 150,
            height: 40,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFD6D9DE), Color(0xFF868B93)],
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x80000000),
                  blurRadius: 8,
                  offset: Offset(0, 4),
                ),
              ],
            ),
          ),
        ),
      ),
    ],
  );
}

/// Hoja de papel oscuro con cuadrícula y la franja de color arriba.
class HojaCuadriculada extends StatelessWidget {
  const HojaCuadriculada({
    super.key,
    required this.color,
    required this.child,
    this.relleno = const EdgeInsets.fromLTRB(18, 18, 18, 22),
  });

  final Color color;
  final Widget child;
  final EdgeInsets relleno;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(8),
    // Material y no DecoratedBox: las listas pintan su toque sobre él.
    child: Material(
      color: TemaSquadra.superficie,
      shape: Border(top: BorderSide(color: color, width: 5)),
      child: CustomPaint(
        painter: const _Cuadricula(),
        child: Padding(padding: relleno, child: child),
      ),
    ),
  );
}

class _Cuadricula extends CustomPainter {
  const _Cuadricula();

  @override
  void paint(Canvas canvas, Size size) {
    final trazo = Paint()
      ..color = const Color(0x09FFFFFF)
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 22) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), trazo);
    }
    for (var y = 0.0; y < size.height; y += 22) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), trazo);
    }
  }

  @override
  bool shouldRepaint(_Cuadricula anterior) => false;
}

/// Bloque de la portada al estilo del menú de un juego de fútbol: esquinas
/// opuestas cortadas y el color de su sección en degradado.
class MosaicoPortada extends StatelessWidget {
  const MosaicoPortada({
    super.key,
    required this.color,
    required this.titulo,
    required this.child,
    this.subtitulo,
    this.accion,
    this.alPulsar,
    this.fondo,
    this.foto,
    this.encuadre = Alignment.center,
    this.tinta = TemaSquadra.linea,
    this.mayusculas = true,
  });

  /// Las secciones van en mayúsculas; un nombre propio, como lo escribió su autor.
  final bool mayusculas;

  /// Color del texto: claro sobre colores vivos, oscuro sobre el dorado.
  final Color tinta;

  final Color color;
  final String titulo;
  final String? subtitulo;
  final String? accion;
  final VoidCallback? alPulsar;

  /// Capa detrás del contenido, por ejemplo una foto con su velo.
  final Widget? fondo;

  /// Foto de `recursos/imagenes` bajo un velo del color del bloque, que sigue
  /// diciendo de qué sección es. [encuadre] elige qué parte se ve.
  final String? foto;
  final Alignment encuadre;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final oscuro = Color.lerp(color, TemaSquadra.pistaNoche, .7)!;
    return Semantics(
      button: alPulsar != null,
      label: [titulo, ?subtitulo].join('. '),
      child: ClipPath(
        clipper: const _EsquinasCortadas(),
        child: Material(
          color: Colors.transparent,
          child: Ink(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [color, oscuro],
                stops: const [0, .85],
              ),
            ),
            child: InkWell(
              onTap: alPulsar,
              child: Stack(
                fit: StackFit.passthrough,
                children: [
                  if (foto case final ruta?)
                    Positioned.fill(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.asset(
                            ruta,
                            fit: BoxFit.cover,
                            alignment: encuadre,
                            excludeFromSemantics: true,
                            // Las fotos miden 1400 px: basta con decodificarlas
                            // a la mitad para un bloque.
                            cacheWidth: 700,
                          ),
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  color.withValues(alpha: .93),
                                  oscuro.withValues(alpha: .72),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (fondo != null) Positioned.fill(child: fondo!),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                    child: LayoutBuilder(
                      builder: (context, limites) {
                        final natural = !limites.hasBoundedHeight;
                        final cabecera = Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              mayusculas ? titulo.toUpperCase() : titulo,
                              maxLines: natural ? null : 1,
                              overflow: natural
                                  ? TextOverflow.visible
                                  : TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: TemaSquadra.marcador,
                                fontWeight: FontWeight.w600,
                                fontSize: 32,
                                height: 1.05,
                                color: tinta,
                              ),
                            ),
                            if (subtitulo != null)
                              Text(
                                subtitulo!,
                                maxLines: natural ? null : 2,
                                overflow: natural
                                    ? TextOverflow.visible
                                    : TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14,
                                  color: tinta.withValues(alpha: .85),
                                ),
                              ),
                          ],
                        );
                        final abrir = accion == null
                            ? null
                            : Text(
                                '$accion ›',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                  color: tinta,
                                ),
                              );
                        if (natural) {
                          return Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            spacing: 8,
                            children: [
                              cabecera,
                              child,
                              if (abrir != null)
                                Align(
                                  alignment: Alignment.centerRight,
                                  child: abrir,
                                ),
                            ],
                          );
                        }
                        return ClipRect(
                          child: CustomMultiChildLayout(
                            delegate: _RepartoMosaico(),
                            children: [
                              LayoutId(id: _Pieza.cabecera, child: cabecera),
                              LayoutId(id: _Pieza.contenido, child: child),
                              if (abrir != null)
                                LayoutId(id: _Pieza.accion, child: abrir),
                            ],
                          ),
                        );
                      },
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

enum _Pieza { cabecera, contenido, accion }

/// Coloca la cabecera arriba y la acción abajo a la derecha, cada una a su
/// tamaño, y da al contenido el alto que queda entre ellas.
class _RepartoMosaico extends MultiChildLayoutDelegate {
  _RepartoMosaico();

  @override
  void performLayout(Size tamano) {
    // Sin límite de alto: lo que no quepa lo recorta el ClipRect.
    final suelto = BoxConstraints(maxWidth: tamano.width);
    final cabecera = layoutChild(
      _Pieza.cabecera,
      BoxConstraints.tightFor(width: tamano.width),
    );
    positionChild(_Pieza.cabecera, Offset.zero);
    var abajo = tamano.height;
    if (hasChild(_Pieza.accion)) {
      final accion = layoutChild(_Pieza.accion, suelto);
      abajo -= accion.height;
      positionChild(
        _Pieza.accion,
        Offset(tamano.width - accion.width, tamano.height - accion.height),
      );
    }
    final arriba = cabecera.height + 8;
    layoutChild(
      _Pieza.contenido,
      BoxConstraints.tightFor(
        width: tamano.width,
        height: (abajo - arriba).clamp(0, tamano.height),
      ),
    );
    positionChild(_Pieza.contenido, Offset(0, arriba));
  }

  @override
  bool shouldRelayout(_RepartoMosaico anterior) => false;
}

class _EsquinasCortadas extends CustomClipper<Path> {
  const _EsquinasCortadas();

  @override
  Path getClip(Size t) {
    const c = 24.0;
    return Path()
      ..moveTo(0, 0)
      ..lineTo(t.width - c, 0)
      ..lineTo(t.width, c)
      ..lineTo(t.width, t.height)
      ..lineTo(c, t.height)
      ..lineTo(0, t.height - c)
      ..close();
  }

  @override
  bool shouldReclip(_EsquinasCortadas anterior) => false;
}
