import 'package:flutter/material.dart';
import 'package:squadra/tema/marco_club.dart';
import 'package:squadra/tema/pista.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/resumen_temporada.dart' show anchoResumen;

Future<T?> abrirPantallaTemporada<T>(BuildContext context, Widget pantalla) =>
    Navigator.of(context).push<T>(
      PageRouteBuilder<T>(
        transitionDuration: duracionClub(context),
        reverseTransitionDuration: duracionClub(context),
        pageBuilder: (_, _, _) => pantalla,
        // Entra deslizándose desde la banda, como un jugador que sale al campo.
        transitionsBuilder: (_, animacion, _, child) {
          final curva = CurvedAnimation(
            parent: animacion,
            curve: Curves.easeOutCubic,
          );
          return FadeTransition(
            opacity: curva,
            child: SlideTransition(
              position: Tween(
                begin: const Offset(.06, 0),
                end: Offset.zero,
              ).animate(curva),
              child: child,
            ),
          );
        },
      ),
    );

class MarcoTemporadas extends StatelessWidget {
  const MarcoTemporadas({
    super.key,
    required this.titulo,
    required this.child,
    this.subtitulo,
    this.detalle,
    this.alPerfil,
    this.alVolver,
    this.barraInferior,
    this.lateral,
    this.accion,
    this.imagen = 'temporadas',
    this.derecha,
    this.superior,
  });

  /// Franja a todo el ancho entre la cabecera y las columnas.
  final Widget? superior;

  /// Resumen a la derecha en pantallas muy anchas (portátil y escritorio).
  final Widget? derecha;

  /// Fotografía de la cabecera, en `recursos/imagenes`.
  final String imagen;
  final String titulo;
  final String? subtitulo;

  /// Datos bajo el título, sobre la pista.
  final Widget? detalle;
  final Widget child;
  final VoidCallback? alPerfil;
  final VoidCallback? alVolver;
  final Widget? barraInferior;

  /// Navegación de secciones a la izquierda en pantallas amplias.
  final Widget? lateral;

  /// Acción de la barra superior cuando no se muestra «Mi perfil».
  final Widget? accion;

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    final amplio = MediaQuery.sizeOf(context).width >= anchoAmplio;
    final margen = amplio ? 32.0 : 16.0;
    final cabecera = FondoFoto(
      imagen: imagen,
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1440),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                margen - 8,
                0,
                margen,
                amplio ? 28 : 16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  CabeceraSquadra(
                    alVolver: alVolver,
                    etiquetaVolver: 'Volver a mis temporadas',
                    accion: alPerfil == null
                        ? accion
                        : TextButton.icon(
                            onPressed: alPerfil,
                            style: TextButton.styleFrom(
                              foregroundColor: TemaSquadra.linea,
                            ),
                            icon: const Icon(Icons.person_outline),
                            label: const Text('Mi perfil'),
                          ),
                  ),
                  SizedBox(height: amplio ? 28 : 16),
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 6,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(
                            titulo,
                            style:
                                (amplio
                                        ? textos.displaySmall?.copyWith(
                                            fontSize: 56,
                                          )
                                        : textos.headlineLarge)
                                    ?.copyWith(color: TemaSquadra.linea),
                          ),
                        ),
                        if (subtitulo != null)
                          Text(
                            subtitulo!,
                            style: textos.titleMedium?.copyWith(
                              color: TemaSquadra.linea.withValues(alpha: .88),
                            ),
                          ),
                        if (detalle != null) ...[
                          const SizedBox(height: 6),
                          DefaultTextStyle.merge(
                            style: const TextStyle(color: TemaSquadra.linea),
                            child: IconTheme.merge(
                              data: const IconThemeData(
                                color: TemaSquadra.acentoPista,
                              ),
                              child: detalle!,
                            ),
                          ),
                        ],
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
    final columnas = amplio && lateral != null
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 210, child: lateral),
              const SizedBox(width: 28),
              Expanded(child: child),
              if (derecha != null &&
                  MediaQuery.sizeOf(context).width >= anchoResumen) ...[
                const SizedBox(width: 28),
                SizedBox(width: 340, child: derecha),
              ],
            ],
          )
        : child;
    final contenido = Padding(
      padding: EdgeInsets.fromLTRB(margen, 24, margen, 40),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (superior != null) ...[superior!, const SizedBox(height: 24)],
          columnas,
        ],
      ),
    );
    return Scaffold(
      bottomNavigationBar: amplio ? null : barraInferior,
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            cabecera,
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1440),
                child: contenido,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ErrorLecturaTemporada extends StatelessWidget {
  const ErrorLecturaTemporada(
    this.mensaje, {
    super.key,
    required this.reintentar,
  });
  final String mensaje;
  final VoidCallback reintentar;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Semantics(liveRegion: true, child: Text(mensaje)),
      TextButton.icon(
        onPressed: reintentar,
        icon: const Icon(Icons.refresh),
        label: const Text('Reintentar'),
      ),
    ],
  );
}
