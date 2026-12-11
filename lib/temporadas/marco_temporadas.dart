import 'package:squadra/tema/tema_squadra.dart';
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

/// Abre [pantalla] como ventana emergente sobre la pantalla actual, que se
/// sigue viendo detrás oscurecida. Con [lateral], como panel que entra por la
/// derecha en portátil y desde abajo en móvil. [pantalla] debe usar
/// `MarcoClub(panel: true)` (y `lateral: true` en el segundo caso).
Future<T?> abrirPanel<T>(
  BuildContext context,
  Widget pantalla, {
  bool lateral = false,
}) {
  final amplio = MediaQuery.sizeOf(context).width >= anchoAmplio;
  return Navigator.of(context).push<T>(
    PageRouteBuilder<T>(
      opaque: false,
      barrierColor: const Color(0xB8080A0D),
      barrierLabel: 'Cerrar',
      transitionDuration: duracionClub(context),
      reverseTransitionDuration: duracionClub(context),
      pageBuilder: (_, _, _) => pantalla,
      transitionsBuilder: (_, animacion, _, child) {
        final curva = CurvedAnimation(
          parent: animacion,
          curve: Curves.easeOutCubic,
        );
        if (lateral) {
          return SlideTransition(
            position: Tween(
              begin: amplio ? const Offset(1, 0) : const Offset(0, 1),
              end: Offset.zero,
            ).animate(curva),
            child: child,
          );
        }
        // Ventana: se funde y crece un poco desde el centro.
        return FadeTransition(
          opacity: curva,
          child: ScaleTransition(
            scale: Tween(begin: .96, end: 1.0).animate(curva),
            child: child,
          ),
        );
      },
    ),
  );
}

class ErrorLecturaTemporada extends StatelessWidget {
  const ErrorLecturaTemporada(
    this.mensaje, {
    super.key,
    required this.reintentar,
    this.volver,
  });
  final String mensaje;
  final VoidCallback reintentar;

  /// Salida a la lista, para cuando reintentar no arregla nada (p. ej. un
  /// enlace a una temporada a la que ya no se pertenece).
  final VoidCallback? volver;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 20),
    child: Column(
      spacing: 12,
      children: [
        ExcludeSemantics(
          child: Container(
            width: 72,
            height: 72,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: TemaSquadra.negativo.withValues(alpha: .18),
            ),
            child: const Text(
              '!',
              style: TextStyle(
                fontFamily: TemaSquadra.marcador,
                fontWeight: FontWeight.w600,
                fontSize: 44,
                color: TemaSquadra.negativo,
              ),
            ),
          ),
        ),
        Semantics(
          liveRegion: true,
          child: Text(mensaje, textAlign: TextAlign.center),
        ),
        FilledButton.icon(
          onPressed: reintentar,
          icon: const Icon(Icons.refresh),
          label: const Text('Reintentar'),
        ),
        if (volver case final volver?)
          TextButton.icon(
            onPressed: volver,
            icon: const Icon(Icons.arrow_back),
            label: const Text('Volver a mis temporadas'),
          ),
      ],
    ),
  );
}
