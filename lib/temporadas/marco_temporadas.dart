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
    this.imagen = 'temporadas',
    required this.titulo,
    required this.child,
    this.subtitulo,
    this.alPerfil,
    this.alVolver,
  });

  final String imagen;
  final String titulo;
  final String? subtitulo;
  final Widget child;
  final VoidCallback? alPerfil;
  final VoidCallback? alVolver;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, limites) {
          final amplio = limites.maxWidth >= 760;
          final margen = amplio
              ? ((limites.maxWidth - 1160) / 2).clamp(36.0, double.infinity)
              : 18.0;
          final textos = Theme.of(context).textTheme;
          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Stack(
                  children: [
                    Positioned.fill(
                      child: Image.asset(
                        'recursos/imagenes/$imagen.webp',
                        fit: BoxFit.cover,
                        alignment: Alignment.centerRight,
                        excludeFromSemantics: true,
                      ),
                    ),
                    const Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [
                              Color(0xED0A1226),
                              Color(0xD60A1226),
                              Color(0x320A1226),
                            ],
                            stops: [0, .43, .9],
                          ),
                        ),
                      ),
                    ),
                    const Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              Colors.transparent,
                              TemaSquadra.noche,
                            ],
                            stops: [0, .58, 1],
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        margen,
                        amplio ? 20 : 10,
                        margen,
                        22,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            runSpacing: 4,
                            spacing: 12,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (alVolver != null)
                                    IconButton(
                                      tooltip: 'Volver a mis temporadas',
                                      onPressed: alVolver,
                                      icon: const Icon(Icons.arrow_back),
                                    ),
                                  Image.asset(
                                    'recursos/imagenes/escudo.png',
                                    width: 30,
                                    height: 38,
                                    excludeFromSemantics: true,
                                  ),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      'Squadra',
                                      style: textos.titleLarge,
                                    ),
                                  ),
                                ],
                              ),
                              if (alPerfil != null)
                                VidrioClub(
                                  radio: 24,
                                  child: TextButton.icon(
                                    onPressed: alPerfil,
                                    icon: const Icon(Icons.person_outline),
                                    label: const Text('Mi perfil'),
                                  ),
                                ),
                            ],
                          ),
                          SizedBox(height: amplio ? 64 : 38),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 840),
                            child: Semantics(
                              header: true,
                              child: Text(
                                titulo,
                                style: textos.headlineLarge?.copyWith(
                                  fontSize: amplio ? 68 : 46,
                                ),
                              ),
                            ),
                          ),
                          if (subtitulo != null) ...[
                            const SizedBox(height: 8),
                            Text(subtitulo!, style: textos.titleMedium),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: EdgeInsets.fromLTRB(margen, 12, margen, 40),
                  child: child,
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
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
