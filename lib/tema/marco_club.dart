import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:squadra/tema/tema_squadra.dart';

Duration duracionClub(BuildContext context) =>
    MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.accessibleNavigationOf(context)
    ? Duration.zero
    : const Duration(milliseconds: 220);

/// Superficie translúcida que limita el desenfoque al interior del panel.
class VidrioClub extends StatelessWidget {
  const VidrioClub({
    super.key,
    required this.child,
    this.color,
    this.radio = 16,
  });

  final Widget child;
  final Color? color;
  final double radio;
  static final _desenfoque = ImageFilter.blur(sigmaX: 12, sigmaY: 12);

  @override
  Widget build(BuildContext context) {
    final esquinas = BorderRadius.circular(radio);
    final contrasteAlto = MediaQuery.highContrastOf(context);
    return ClipRRect(
      borderRadius: esquinas,
      child: BackdropFilter(
        filter: _desenfoque,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: contrasteAlto
                ? TemaSquadra.noche
                : color ?? const Color(0xB9101C36),
            borderRadius: esquinas,
            border: Border.all(
              color: contrasteAlto
                  ? TemaSquadra.plata
                  : const Color(0x52E3EAFF),
            ),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Marco común de acceso y perfil, sobre la fotografía del partido.
class MarcoClub extends StatelessWidget {
  const MarcoClub({
    super.key,
    this.imagen = 'acceso',
    required this.titulo,
    required this.child,
    this.descripcion,
    this.alVolver,
    this.etiquetaVolver = 'Volver al club',
  });

  final String imagen;
  final String titulo;
  final String? descripcion;
  final Widget child;
  final VoidCallback? alVolver;
  final String etiquetaVolver;

  @override
  Widget build(BuildContext context) {
    final teclado = MediaQuery.viewInsetsOf(context).bottom > 0;
    final ancho = MediaQuery.sizeOf(context).width;
    final amplio = ancho >= 780;
    final margen = amplio ? (ancho * .065).clamp(42.0, 120.0) : 16.0;
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'recursos/imagenes/$imagen.webp',
            fit: BoxFit.cover,
            alignment: amplio ? Alignment.center : const Alignment(.78, .2),
            excludeFromSemantics: true,
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0x99091226),
                  Color(0x180C1325),
                  Color(0x80091021),
                ],
                stops: [0, .45, 1],
              ),
            ),
          ),
          SafeArea(
            child: LayoutBuilder(
              builder: (context, limites) {
                final (arriba, abajo, aire) = switch ((teclado, amplio)) {
                  (true, _) => (8.0, 12.0, 8.0),
                  (false, true) => (28.0, 36.0, 32.0),
                  (false, false) => (14.0, 20.0, 56.0),
                };
                return SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: EdgeInsets.fromLTRB(margen, arriba, margen, abajo),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: (limites.maxHeight - arriba - abajo).clamp(
                        0,
                        double.infinity,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _Cabecera(
                          alVolver: alVolver,
                          etiquetaVolver: etiquetaVolver,
                        ),
                        Padding(
                          padding: EdgeInsets.only(top: aire),
                          child: Align(
                            alignment: amplio
                                ? Alignment.centerLeft
                                : Alignment.center,
                            child: _Formulario(
                              titulo: titulo,
                              descripcion: descripcion,
                              amplio: amplio,
                              child: child,
                            ),
                          ),
                        ),
                        if (amplio) const SizedBox.shrink(),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _Cabecera extends StatelessWidget {
  const _Cabecera({required this.alVolver, required this.etiquetaVolver});

  final VoidCallback? alVolver;
  final String etiquetaVolver;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      if (alVolver != null) ...[
        IconButton.filledTonal(
          tooltip: etiquetaVolver,
          onPressed: alVolver,
          style: IconButton.styleFrom(
            minimumSize: const Size.square(48),
            backgroundColor: const Color(0xBD101C36),
            foregroundColor: TemaSquadra.blanco,
          ),
          icon: const Icon(Icons.arrow_back),
        ),
        const SizedBox(width: 12),
      ],
      Image.asset(
        'recursos/imagenes/escudo.png',
        width: 36,
        height: 42,
        excludeFromSemantics: true,
      ),
      const SizedBox(width: 9),
      Flexible(
        child: Text('Squadra', style: Theme.of(context).textTheme.titleLarge),
      ),
    ],
  );
}

class _Formulario extends StatelessWidget {
  const _Formulario({
    required this.titulo,
    required this.descripcion,
    required this.amplio,
    required this.child,
  });

  final String titulo;
  final String? descripcion;
  final bool amplio;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    final duracion = duracionClub(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 470),
      child: VidrioClub(
        child: Padding(
          padding: EdgeInsets.all(amplio ? 32 : 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TweenAnimationBuilder<double>(
                key: ValueKey(titulo),
                tween: Tween(
                  begin: duracion == Duration.zero ? 1 : .65,
                  end: 1,
                ),
                duration: duracion,
                builder: (_, opacidad, texto) =>
                    Opacity(opacity: opacidad, child: texto),
                child: Semantics(
                  header: true,
                  child: Text(titulo, style: textos.headlineLarge),
                ),
              ),
              if (descripcion != null) ...[
                const SizedBox(height: 8),
                Text(
                  descripcion!,
                  style: textos.bodyMedium?.copyWith(color: TemaSquadra.plata),
                ),
              ],
              const SizedBox(height: 24),
              child,
            ],
          ),
        ),
      ),
    );
  }
}
