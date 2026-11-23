import 'package:flutter/material.dart';
import 'package:squadra/tema/marco_club.dart';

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
