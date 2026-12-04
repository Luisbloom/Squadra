import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:share_plus/share_plus.dart';
import 'package:squadra/plantilla/carta_jugador.dart';
import 'package:squadra/tema/tema_squadra.dart';

/// Comparte la imagen con el menú del sistema; en un navegador sin él, la
/// descarga.
Future<void> compartirImagen(Uint8List png) async {
  await SharePlus.instance.share(
    ShareParams(
      files: [
        XFile.fromData(
          png,
          mimeType: 'image/png',
          name: 'mi-carta-squadra.png',
        ),
      ],
      fileNameOverrides: const ['mi-carta-squadra.png'],
      text: 'Mi carta en Squadra',
      downloadFallbackEnabled: true,
    ),
  );
}

/// Póster 4:5 (1080 × 1350 al exportar) con la carta y la temporada.
class PosterCarta extends StatelessWidget {
  const PosterCarta({
    super.key,
    required this.datos,
    required this.equipo,
    required this.temporada,
    this.foto,
  });

  static const tamano = Size(360, 450);

  final DatosCarta datos;
  final String equipo, temporada;
  final ImageProvider? foto;

  @override
  Widget build(BuildContext context) {
    final stats = datos.estadisticas;
    final oro = (stats?.mvps ?? 0) > 0;
    final brillo = oro ? TemaSquadra.acento : const Color(0xFF9AA6B8);
    return SizedBox.fromSize(
      size: tamano,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            center: const Alignment(0, -.25),
            radius: .9,
            colors: [
              Color.lerp(TemaSquadra.pistaNoche, brillo, .28)!,
              TemaSquadra.pistaNoche,
              TemaSquadra.barraNoche,
            ],
            stops: const [0, .6, 1],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 18, 24, 16),
          child: DefaultTextStyle(
            style: const TextStyle(color: TemaSquadra.tinta, height: 1),
            child: Column(
              children: [
                Row(
                  children: [
                    const Text(
                      'SQUADRA',
                      style: TextStyle(
                        fontFamily: TemaSquadra.marcador,
                        fontSize: 26,
                        letterSpacing: 2,
                        color: TemaSquadra.acento,
                      ),
                    ),
                    const Spacer(),
                    if (oro)
                      const Text(
                        '★ MVP',
                        style: TextStyle(
                          fontFamily: TemaSquadra.marcador,
                          fontSize: 22,
                          color: TemaSquadra.acento,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: Center(
                    child: CartaJugador(datos, ancho: 200, foto: foto),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  equipo.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: TemaSquadra.marcador,
                    fontSize: 24,
                    letterSpacing: 1,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  temporada,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
                    color: TemaSquadra.tenue,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _Cifra('PJ', stats?.partidos ?? 0, brillo),
                    _Cifra('G', stats?.goles ?? 0, brillo),
                    _Cifra('A', stats?.asistencias ?? 0, brillo),
                    _Cifra('MVP', stats?.mvps ?? 0, brillo),
                  ],
                ),
                const SizedBox(height: 10),
                const Text(
                  'squadra.lmpablos.com',
                  style: TextStyle(fontSize: 10, color: TemaSquadra.tenue),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Cifra extends StatelessWidget {
  const _Cifra(this.sigla, this.valor, this.color);

  final String sigla;
  final int valor;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(
        '$valor',
        style: TextStyle(
          fontFamily: TemaSquadra.marcador,
          fontSize: 34,
          color: color,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
      Text(
        sigla,
        style: const TextStyle(
          fontFamily: TemaSquadra.marcador,
          fontSize: 14,
          color: TemaSquadra.tenue,
        ),
      ),
    ],
  );
}

/// Vista previa del póster y botón para compartirlo.
class DialogoCompartirCarta extends StatefulWidget {
  const DialogoCompartirCarta({
    super.key,
    required this.datos,
    required this.equipo,
    required this.temporada,
    this.foto,
    this.compartir = compartirImagen,
  });

  final DatosCarta datos;
  final String equipo, temporada;
  final ImageProvider? foto;
  final Future<void> Function(Uint8List png) compartir;

  @override
  State<DialogoCompartirCarta> createState() => _DialogoCompartirCartaState();
}

class _DialogoCompartirCartaState extends State<DialogoCompartirCarta> {
  final _lienzo = GlobalKey();
  bool _ocupado = false;
  String? _error;

  Future<void> _compartir() async {
    setState(() {
      _ocupado = true;
      _error = null;
    });
    try {
      final limite =
          _lienzo.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      // 360 × 450 lógicos × 3 = 1080 × 1350, el formato vertical de Instagram.
      final imagen = await limite.toImage(pixelRatio: 3);
      final datos = await imagen.toByteData(format: ui.ImageByteFormat.png);
      imagen.dispose();
      await widget.compartir(datos!.buffer.asUint8List());
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'No se pudo preparar la imagen. Reinténtalo.');
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Compartir tu carta'),
    content: SizedBox(
      width: 300,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 12,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: FittedBox(
              child: RepaintBoundary(
                key: _lienzo,
                child: PosterCarta(
                  datos: widget.datos,
                  equipo: widget.equipo,
                  temporada: widget.temporada,
                  foto: widget.foto,
                ),
              ),
            ),
          ),
          if (_error case final error?)
            Semantics(
              liveRegion: true,
              child: Text(
                error,
                style: const TextStyle(color: TemaSquadra.error),
              ),
            ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cerrar'),
      ),
      FilledButton.icon(
        onPressed: _ocupado ? null : _compartir,
        icon: const Icon(Icons.ios_share),
        label: const Text('Compartir imagen'),
      ),
    ],
  );
}
