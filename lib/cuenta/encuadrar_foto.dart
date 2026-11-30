import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:squadra/cuenta/servicio_cuenta.dart';

const _maximoEntrada = 16 * 1024 * 1024;
const _ladoSalida = 384;
const _maximoSalida = 96 * 1024;

Future<Uint8List?> elegirFotoDePerfil(BuildContext context) =>
    elegirImagenEquipo(context, titulo: 'Elegir foto para la carta');

Future<Uint8List?> elegirImagenEquipo(
  BuildContext context, {
  required String titulo,
}) async {
  try {
    final archivo = await FilePicker.pickFile(
      dialogTitle: titulo,
      type: FileType.custom,
      allowedExtensions: ['jpg', 'jpeg', 'png', 'webp'],
    );
    if (archivo == null || !context.mounted) return null;
    final fichero = archivo.xFile;
    _validarPeso(await fichero.length());
    final bytes = await fichero.readAsBytes();
    if (!context.mounted) return null;
    return await encuadrarFotoDePerfil(context, bytes);
  } on ErrorCuenta {
    rethrow;
  } catch (_) {
    throw const ErrorCuenta(
      'No se pudo abrir la foto. Prueba con otra imagen.',
    );
  }
}

Future<Uint8List?> encuadrarFotoDePerfil(
  BuildContext context,
  Uint8List bytes,
) async {
  final imagen = await prepararFotoDePerfil(bytes);
  try {
    if (!context.mounted) return null;
    final ruta = DialogRoute<Rect>(
      context: context,
      builder: (_) => _EditorEncuadre(imagen),
    );
    final recorte = await Navigator.of(context, rootNavigator: true).push(ruta);
    // El diálogo aún puede pintar la imagen durante su animación de salida.
    await ruta.completed;
    if (recorte == null || !context.mounted) return null;
    return await comprimirFotoDePerfil(imagen, recorte);
  } on ErrorCuenta {
    rethrow;
  } catch (_) {
    throw const ErrorCuenta(
      'No se pudo preparar la foto. Prueba con otra imagen.',
    );
  } finally {
    imagen.dispose();
  }
}

void _validarPeso(int peso) {
  if (peso > _maximoEntrada) {
    throw const ErrorCuenta('Elige una foto de hasta 16 MB.');
  }
}

/// Usa el decodificador de Flutter para orientar la imagen y limitar la memoria
/// del editor. Tanto la previsualización como el JPEG parten de estos píxeles.
Future<ui.Image> prepararFotoDePerfil(Uint8List bytes) async {
  _validarPeso(bytes.length);
  img.Decoder? lector;
  if (bytes.length >= 12) {
    if (bytes[0] == 0xff && bytes[1] == 0xd8 && bytes[2] == 0xff) {
      lector = img.JpegDecoder();
    } else if (listEquals(bytes.sublist(0, 8), [
      137,
      80,
      78,
      71,
      13,
      10,
      26,
      10,
    ])) {
      lector = img.PngDecoder();
    } else if (String.fromCharCodes(bytes, 0, 4) == 'RIFF' &&
        String.fromCharCodes(bytes, 8, 12) == 'WEBP') {
      lector = img.WebPDecoder();
    }
  }
  if (lector == null) {
    throw const ErrorCuenta('Elige una foto JPEG, PNG o WebP.');
  }
  ui.Codec? codec;
  try {
    final cabecera = lector.startDecode(bytes);
    if (cabecera == null || cabecera.width <= 0 || cabecera.height <= 0) {
      throw const ErrorCuenta('No se pudo leer la imagen. Elige otro archivo.');
    }
    final ancho = cabecera.width, alto = cabecera.height;
    if (ancho * alto > 64000000 || math.max(ancho, alto) > 16384) {
      throw const ErrorCuenta(
        'La resolución es demasiado grande. Reduce la foto antes de abrirla.',
      );
    }
    if (math.max(ancho, alto) <= 1536) {
      codec = await ui.instantiateImageCodec(bytes);
    } else {
      // El motor aplica la orientación EXIF al determinar el lado más largo.
      codec = await ui.instantiateImageCodecWithSize(
        await ui.ImmutableBuffer.fromUint8List(bytes),
        getTargetSize: (w, h) => w >= h
            ? const ui.TargetImageSize(width: 1536)
            : const ui.TargetImageSize(height: 1536),
      );
    }
    return (await codec.getNextFrame()).image;
  } on ErrorCuenta {
    rethrow;
  } catch (_) {
    throw const ErrorCuenta('No se pudo leer la imagen. Elige otro archivo.');
  } finally {
    codec?.dispose();
  }
}

void _pintar(Canvas canvas, Rect destino, ui.Image foto, Rect recorte) {
  canvas.drawRect(destino, Paint()..color = const Color(0xffe5e7eb));
  canvas.drawImageRect(
    foto,
    recorte,
    destino,
    Paint()..filterQuality = FilterQuality.medium,
  );
}

Future<Uint8List> comprimirFotoDePerfil(ui.Image foto, Rect recorte) async {
  final grabador = ui.PictureRecorder();
  _pintar(
    Canvas(grabador),
    const Rect.fromLTWH(0, 0, _ladoSalida * 1.0, _ladoSalida * 1.0),
    foto,
    recorte,
  );
  final dibujo = grabador.endRecording();
  ui.Image? miniatura;
  try {
    miniatura = await dibujo.toImage(_ladoSalida, _ladoSalida);
    final rgba = await miniatura.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (rgba == null) {
      throw const ErrorCuenta('No se pudo guardar el encuadre.');
    }
    return await compute(
      _codificarJpeg,
      rgba.buffer.asUint8List(rgba.offsetInBytes, rgba.lengthInBytes),
    );
  } finally {
    miniatura?.dispose();
    dibujo.dispose();
  }
}

Uint8List _codificarJpeg(Uint8List rgba) {
  final imagen = img.Image.fromBytes(
    width: _ladoSalida,
    height: _ladoSalida,
    bytes: rgba.buffer,
    bytesOffset: rgba.offsetInBytes,
    numChannels: 4,
  );
  for (final calidad in [84, 72, 56, 40]) {
    final jpeg = img.encodeJpg(
      imagen,
      quality: calidad,
      chroma: img.JpegChroma.yuv420,
    );
    if (jpeg.length <= _maximoSalida) return jpeg;
  }
  throw const ErrorCuenta(
    'No se pudo comprimir la foto. Prueba con otra imagen.',
  );
}

class _EditorEncuadre extends StatefulWidget {
  const _EditorEncuadre(this.foto);
  final ui.Image foto;

  @override
  State<_EditorEncuadre> createState() => _EditorEncuadreState();
}

class _EditorEncuadreState extends State<_EditorEncuadre> {
  double _zoom = 1, _zoomInicial = 1;
  late Offset _centro = Offset(widget.foto.width / 2, widget.foto.height / 2);
  Offset _ancla = Offset.zero;

  double get _lado => math.min(widget.foto.width, widget.foto.height) / _zoom;
  Rect get _recorte =>
      Rect.fromCenter(center: _centro, width: _lado, height: _lado);

  void _encuadrar(double zoom, Offset Function(double lado) centro) {
    setState(() {
      _zoom = zoom.clamp(1.0, 4.0);
      final mitad = _lado / 2;
      final punto = centro(_lado);
      _centro = Offset(
        punto.dx.clamp(mitad, widget.foto.width - mitad),
        punto.dy.clamp(mitad, widget.foto.height - mitad),
      );
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Encuadrar foto'),
    scrollable: true,
    content: SizedBox(
      width: 300,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: Builder(
              builder: (vista) => GestureDetector(
                onScaleStart: (gesto) {
                  final lado = vista.size!.width;
                  _zoomInicial = _zoom;
                  _ancla =
                      _recorte.topLeft + gesto.localFocalPoint * (_lado / lado);
                },
                onScaleUpdate: (gesto) {
                  final lado = vista.size!.width;
                  _encuadrar(
                    _zoomInicial * gesto.scale,
                    (nuevoLado) =>
                        _ancla +
                        (Offset(lado / 2, lado / 2) - gesto.localFocalPoint) *
                            (nuevoLado / lado),
                  );
                },
                child: Semantics(
                  image: true,
                  label: 'Vista previa del retrato',
                  child: CustomPaint(painter: _Retrato(widget.foto, _recorte)),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Text('Arrastra la imagen para ajustar el encuadre.'),
          Row(
            children: [
              const Icon(Icons.zoom_out),
              Expanded(
                child: Slider(
                  value: _zoom,
                  min: 1,
                  max: 4,
                  semanticFormatterCallback: (zoom) =>
                      'Zoom ${zoom.toStringAsFixed(1)}',
                  onChanged: (zoom) => _encuadrar(zoom, (_) => _centro),
                ),
              ),
              const Icon(Icons.zoom_in),
            ],
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _recorte),
        child: const Text('Usar foto'),
      ),
    ],
  );
}

class _Retrato extends CustomPainter {
  const _Retrato(this.foto, this.recorte);
  final ui.Image foto;
  final Rect recorte;

  @override
  void paint(Canvas canvas, Size size) =>
      _pintar(canvas, Offset.zero & size, foto, recorte);
  @override
  bool shouldRepaint(_Retrato anterior) =>
      anterior.recorte != recorte || anterior.foto != foto;
}
