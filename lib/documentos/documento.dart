import 'dart:typed_data';

import 'package:squadra/cuenta/servicio_cuenta.dart';

enum CategoriaDocumento {
  reservaPista('reserva_pista', 'Reserva de pista'),
  reglamento('reglamento', 'Reglamento'),
  recibo('recibo', 'Recibo'),
  fotoEquipamiento('foto_equipamiento', 'Foto de equipamiento'),
  otro('otro', 'Otro');

  const CategoriaDocumento(this.clave, this.etiqueta);
  final String clave, etiqueta;

  static CategoriaDocumento deClave(String clave) =>
      values.firstWhere((c) => c.clave == clave, orElse: () => otro);
}

class Documento {
  const Documento({
    required this.id,
    required this.autorId,
    required this.titulo,
    required this.categoria,
    required this.ruta,
    required this.tipoMime,
    required this.tamano,
    required this.subidoEl,
  });

  final String id, autorId, titulo, ruta, tipoMime;
  final CategoriaDocumento categoria;

  /// Bytes.
  final int tamano;
  final DateTime subidoEl;
}

typedef ArchivoElegido = ({String nombre, Uint8List bytes});

/// Mismo límite que el bucket `documentos-temporada`.
const tamanoMaximoDocumento = 10 * 1024 * 1024;

const _tipos = {
  'pdf': 'application/pdf',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'png': 'image/png',
};
const extensionesDocumento = ['pdf', 'jpg', 'jpeg', 'png'];

/// Tipo MIME del archivo, o un error si el formato o el tamaño no valen.
String tipoDocumento(ArchivoElegido archivo) {
  final punto = archivo.nombre.lastIndexOf('.');
  final tipo = punto < 0
      ? null
      : _tipos[archivo.nombre.substring(punto + 1).toLowerCase()];
  if (tipo == null) {
    throw const ErrorCuenta('Solo se admiten archivos PDF, JPEG o PNG.');
  }
  if (archivo.bytes.isEmpty) throw const ErrorCuenta('El archivo está vacío.');
  if (archivo.bytes.length > tamanoMaximoDocumento) {
    throw const ErrorCuenta('El archivo supera los 10 MB.');
  }
  return tipo;
}

/// Título propuesto: el nombre del archivo sin extensión.
String tituloDeArchivo(String nombre) {
  final punto = nombre.lastIndexOf('.');
  return (punto > 0 ? nombre.substring(0, punto) : nombre)
      .replaceAll(RegExp(r'[_-]+'), ' ')
      .trim();
}

String etiquetaTipo(String tipoMime) => switch (tipoMime) {
  'application/pdf' => 'PDF',
  'image/jpeg' => 'JPG',
  'image/png' => 'PNG',
  _ => '?',
};

String tamanoLegible(int bytes) {
  if (bytes < 1024 * 1024) return '${(bytes / 1024).ceil()} KB';
  final mb = (bytes / (1024 * 1024)).toStringAsFixed(1);
  return '${mb.replaceAll('.', ',')} MB';
}
