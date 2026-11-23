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
          selectedColor: color.withValues(alpha: .22),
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
  });

  final Color color;
  final String titulo;
  final String? subtitulo;
  final String? accion;
  final VoidCallback? alPulsar;

  /// Capa detrás del contenido, por ejemplo una foto con su velo.
  final Widget? fondo;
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
                children: [
                  if (fondo != null) Positioned.fill(child: fondo!),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      // Todo es flexible: con letra muy grande cada pieza se
                      // recorta dentro del bloque en lugar de desbordarlo.
                      children: [
                        Flexible(
                          child: Text(
                            titulo.toUpperCase(),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: TemaSquadra.marcador,
                              fontWeight: FontWeight.w600,
                              fontSize: 32,
                              height: .95,
                              color: TemaSquadra.linea,
                            ),
                          ),
                        ),
                        if (subtitulo != null)
                          Flexible(
                            child: Text(
                              subtitulo!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14,
                                color: TemaSquadra.linea.withValues(alpha: .85),
                              ),
                            ),
                          ),
                        const SizedBox(height: 8),
                        Expanded(flex: 4, child: ClipRect(child: child)),
                        if (accion != null)
                          Flexible(
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: Text(
                                '$accion ›',
                                maxLines: 1,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                  color: TemaSquadra.linea,
                                ),
                              ),
                            ),
                          ),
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
