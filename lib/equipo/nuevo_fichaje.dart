import 'dart:math';

import 'package:flutter/material.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/plantilla/carta_jugador.dart';
import 'package:squadra/tema/marco_club.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';

typedef _Fichaje = ({String temporada, DatosCarta carta});

/// Al aceptar una invitación, tu carta se abre como un sobre de un juego de
/// fútbol antes de entrar en la temporada.
class NuevoFichaje extends StatefulWidget {
  const NuevoFichaje({
    super.key,
    required this.usuarioId,
    required this.temporadaId,
    this.servicioTemporadas,
    this.servicioEquipo,
  });

  final String usuarioId, temporadaId;
  final ServicioTemporadas? servicioTemporadas;
  final ServicioEquipo? servicioEquipo;

  @override
  State<NuevoFichaje> createState() => _NuevoFichajeState();
}

class _NuevoFichajeState extends State<NuevoFichaje> {
  late final Future<_Fichaje> _fichaje = _leer();

  Future<_Fichaje> _leer() async {
    final miembros = (widget.servicioEquipo ?? EquipoSupabase()).miembros(
      widget.usuarioId,
      widget.temporadaId,
    )..ignore();
    final Temporada temporada =
        await (widget.servicioTemporadas ?? TemporadasSupabase()).leer(
          widget.usuarioId,
          widget.temporadaId,
        );
    final yo = (await miembros)
        .where((m) => m.usuarioId == widget.usuarioId)
        .firstOrNull;
    return (
      temporada: temporada.datos.nombre,
      carta: DatosCarta(
        escudo: temporada.escudo,
        nombre: yo?.nombre ?? 'Tú',
        posicion: abreviaturaPosicion(
          yo?.posicion,
          yo?.cargo ?? temporada.cargo,
        ),
        dorsal: yo?.dorsal,
        usuarioId: yo?.usuarioId,
        fotoRevision: yo?.fotoRevision,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final duracion = duracionClub(context) == Duration.zero
        ? Duration.zero
        : const Duration(milliseconds: 900);
    return Scaffold(
      // La foto del vestuario (le dan su camiseta) bajo el foco morado.
      // El cuerpo del Scaffold llega holgado: sin esto, el fondo mide lo que el contenido.
      body: SizedBox.expand(
        child: DecoratedBox(
          decoration: const BoxDecoration(
            image: DecorationImage(
              image: AssetImage('recursos/imagenes/invitaciones.jpg'),
              fit: BoxFit.cover,
              alignment: Alignment(.2, 0),
            ),
          ),
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: RadialGradient(
                center: Alignment(0, -.1),
                radius: 1.1,
                colors: [
                  Color(0xCC5B3FD6),
                  Color(0xE62A1D63),
                  Color(0xF50B0D10),
                ],
                stops: [0, .4, 1],
              ),
            ),
            child: CustomPaint(
              painter: const _Rayos(),
              child: SafeArea(
                child: FutureBuilder<_Fichaje>(
                  future: _fichaje,
                  builder: (context, respuesta) {
                    // Si no se pudo leer, la carta sale igual con tu sitio vacío.
                    final fichaje =
                        respuesta.data ??
                        (
                          temporada: '',
                          carta: const DatosCarta(
                            nombre: 'Tú',
                            posicion: 'NUE',
                          ),
                        );
                    final listo =
                        respuesta.connectionState == ConnectionState.done;
                    return LayoutBuilder(
                      builder: (context, caja) {
                        // La carta se lleva el alto que dejan títulos y botón.
                        final double ancho = min(
                          min(380, caja.maxWidth - 64),
                          max(150, (caja.maxHeight - 300) * 150 / 212),
                        );
                        return SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
                          child: ConstrainedBox(
                            constraints: BoxConstraints(
                              minHeight: max(0, caja.maxHeight - 48),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Column(
                                  children: [
                                    if (fichaje.temporada.isNotEmpty)
                                      Text(
                                        fichaje.temporada.toUpperCase(),
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          fontFamily: TemaSquadra.marcador,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 24,
                                          color: Color(0xFFCBBCFF),
                                        ),
                                      ),
                                    Semantics(
                                      header: true,
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 640,
                                        ),
                                        child: const FittedBox(
                                          child: Text(
                                            '¡NUEVO FICHAJE!',
                                            style: TextStyle(
                                              fontFamily: TemaSquadra.marcador,
                                              fontWeight: FontWeight.w600,
                                              fontSize: 88,
                                              height: 1,
                                              color: TemaSquadra.linea,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 24,
                                  ),
                                  child: listo
                                      // Gira desde el dorso y crece, como al abrir un sobre.
                                      ? TweenAnimationBuilder<double>(
                                          tween: Tween(begin: 0, end: 1),
                                          duration: duracion,
                                          curve: Curves.easeOutBack,
                                          builder: (context, t, carta) =>
                                              Transform(
                                                alignment: Alignment.center,
                                                transform: Matrix4.identity()
                                                  ..setEntry(3, 2, .0015)
                                                  ..rotateY(
                                                    (1 - t.clamp(0.0, 1.0)) *
                                                        pi,
                                                  )
                                                  ..scaleByDouble(
                                                    .4 + .6 * t,
                                                    .4 + .6 * t,
                                                    1,
                                                    1,
                                                  ),
                                                child: carta,
                                              ),
                                          child: CartaJugador(
                                            fichaje.carta,
                                            ancho: ancho,
                                          ),
                                        )
                                      : SizedBox(height: ancho * 212 / 150),
                                ),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 420,
                                  ),
                                  child: SizedBox(
                                    width: double.infinity,
                                    child: FilledButton(
                                      style: FilledButton.styleFrom(
                                        backgroundColor:
                                            TemaSquadra.colorPlantilla,
                                        foregroundColor: const Color(
                                          0xFF0E1013,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 18,
                                        ),
                                      ),
                                      onPressed: () => Navigator.pop(context),
                                      child: const Text('Entrar al vestuario'),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Rayos de luz desde el centro, como al abrir un sobre de cartas.
class _Rayos extends CustomPainter {
  const _Rayos();

  @override
  void paint(Canvas canvas, Size size) {
    final centro = Offset(size.width / 2, size.height * .45);
    final radio = size.longestSide;
    final pintura = Paint()..color = const Color(0x0FFFFFFF);
    for (var i = 0; i < 20; i++) {
      final a = i * 2 * pi / 20;
      canvas.drawPath(
        Path()
          ..moveTo(centro.dx, centro.dy)
          ..lineTo(centro.dx + cos(a) * radio, centro.dy + sin(a) * radio)
          ..lineTo(
            centro.dx + cos(a + .1) * radio,
            centro.dy + sin(a + .1) * radio,
          )
          ..close(),
        pintura,
      );
    }
  }

  @override
  bool shouldRepaint(_Rayos anterior) => false;
}
