import 'package:flutter/material.dart';
import 'package:squadra/tema/marco_club.dart';
import 'package:squadra/tema/tema_squadra.dart';

Future<T?> abrirPantallaTemporada<T>(BuildContext context, Widget pantalla) =>
    Navigator.of(context).push<T>(
      PageRouteBuilder<T>(
        transitionDuration: duracionClub(context),
        reverseTransitionDuration: duracionClub(context),
        pageBuilder: (_, _, _) => pantalla,
        transitionsBuilder: (_, animacion, _, child) =>
            FadeTransition(opacity: animacion, child: child),
      ),
    );

class MarcoTemporadas extends StatelessWidget {
  const MarcoTemporadas({
    super.key,
    required this.titulo,
    required this.child,
    this.subtitulo,
    this.alPerfil,
    this.alVolver,
    this.barraInferior,
    this.accion,
  });

  /// Acción de la barra superior cuando no se muestra «Mi perfil».
  final Widget? accion;

  final Widget? barraInferior;
  final String titulo;
  final String? subtitulo;
  final Widget child;
  final VoidCallback? alPerfil;
  final VoidCallback? alVolver;

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    return Scaffold(
      bottomNavigationBar: barraInferior,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 40),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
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
                              foregroundColor: TemaSquadra.tinta,
                            ),
                            icon: const Icon(Icons.person_outline),
                            label: const Text('Mi perfil'),
                          ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 12, 4, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(
                          header: true,
                          child: Text(titulo, style: textos.headlineMedium),
                        ),
                        if (subtitulo != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            subtitulo!,
                            style: textos.bodySmall?.copyWith(fontSize: 14),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    child: child,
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
