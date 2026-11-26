import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:squadra/cuenta/encuadrar_foto.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'el recorte exportado corresponde a la región de la vista previa',
    () async {
      final original = img.Image(width: 160, height: 80, numChannels: 4);
      img.fill(original, color: img.ColorRgba8(255, 0, 0, 255));
      img.fillRect(
        original,
        x1: 80,
        y1: 0,
        x2: 159,
        y2: 79,
        color: img.ColorRgba8(0, 255, 0, 255),
      );
      final foto = await prepararFotoDePerfil(img.encodePng(original));
      addTearDown(foto.dispose);
      final jpeg = await comprimirFotoDePerfil(
        foto,
        const ui.Rect.fromLTWH(80, 0, 80, 80),
      );
      final salida = img.decodeJpg(jpeg)!;
      expect((salida.width, salida.height), (384, 384));
      expect(salida.getPixel(190, 190).g, greaterThan(245));
      expect(salida.getPixel(190, 190).r, lessThan(10));
    },
  );

  test('conserva orientación de cámara y elimina los metadatos', () async {
    final original = img.Image(width: 1728, height: 864);
    original.exif.imageIfd.orientation = 6;
    original.exif.imageIfd.make = 'Cámara privada';
    final foto = await prepararFotoDePerfil(img.encodeJpg(original));
    addTearDown(foto.dispose);
    expect((foto.width, foto.height), (768, 1536));
    final jpeg = await comprimirFotoDePerfil(
      foto,
      const ui.Rect.fromLTWH(0, 0, 768, 768),
    );
    final salida = img.decodeJpg(jpeg)!;
    expect(salida.exif.imageIfd.orientation, isNull);
    expect(salida.exif.imageIfd.make, isNull);
  });

  test(
    'aun con ruido limita el JPEG a 96 KiB y compone el fondo transparente',
    () async {
      final original = img.Image(width: 384, height: 384, numChannels: 4);
      final random = Random(9);
      for (final pixel in original) {
        if (pixel.y < 32) continue;
        pixel.setRgba(
          random.nextInt(256),
          random.nextInt(256),
          random.nextInt(256),
          255,
        );
      }
      final foto = await prepararFotoDePerfil(img.encodePng(original));
      addTearDown(foto.dispose);
      final jpeg = await comprimirFotoDePerfil(
        foto,
        const ui.Rect.fromLTWH(0, 0, 384, 384),
      );
      expect(jpeg.length, lessThanOrEqualTo(96 * 1024));
      final fondo = img.decodeJpg(jpeg)!.getPixel(12, 12);
      expect(fondo.r, closeTo(229, 3));
      expect(fondo.g, closeTo(231, 3));
      expect(fondo.b, closeTo(235, 3));
    },
  );

  test('rechaza archivos corruptos y pesados antes del editor', () async {
    await expectLater(
      prepararFotoDePerfil(Uint8List(32)),
      throwsA(isA<ErrorCuenta>()),
    );
    await expectLater(
      prepararFotoDePerfil(Uint8List(16 * 1024 * 1024 + 1)),
      throwsA(isA<ErrorCuenta>()),
    );
  });
}
