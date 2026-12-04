import 'dart:math';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:squadra/comun/paginas.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/documentos/documento.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const bucketDocumentos = 'documentos-temporada';

abstract interface class ServicioDocumentos {
  /// Solo los documentos con el archivo y los datos ya guardados.
  Future<List<Documento>> listar(String cuenta, String temporada);

  /// Reserva la ficha, sube el archivo y la confirma. Repetir con el mismo
  /// [id] continúa la subida sin duplicar nada.
  Future<void> subir(
    String cuenta,
    String temporada, {
    required String id,
    required String titulo,
    required CategoriaDocumento categoria,
    required ArchivoElegido archivo,
    required void Function(double) alAvanzar,
  });

  Future<void> editar(
    String cuenta,
    String temporada,
    String id,
    String titulo,
    CategoriaDocumento categoria,
  );

  /// Enlace temporal para abrir o descargar el archivo.
  Future<Uri> enlace(String cuenta, Documento documento);

  /// Retira un documento o descarta una subida a medias.
  Future<void> eliminar(String cuenta, String temporada, String id);
}

class DocumentosSupabase implements ServicioDocumentos {
  DocumentosSupabase({SupabaseClient? cliente})
    : _cliente = cliente ?? Supabase.instance.client;
  final SupabaseClient _cliente;

  void _comprobarCuenta(String cuenta) {
    if (_cliente.auth.currentUser?.id != cuenta) throw const SesionCaducada();
  }

  @override
  Future<List<Documento>> listar(String cuenta, String temporada) async {
    _comprobarCuenta(cuenta);
    final filas = await leerTodo(
      (desde, hasta) => _cliente
          .from('documentos')
          .select(
            'id,autor_id,titulo,categoria,ruta,tipo_mime,tamano_bytes,subido_el',
          )
          .eq('temporada_id', temporada)
          .order('subido_el', ascending: false)
          .order('id')
          .range(desde, hasta),
    );
    _comprobarCuenta(cuenta);
    return [
      for (final fila in filas)
        Documento(
          id: fila['id'] as String,
          autorId: fila['autor_id'] as String,
          titulo: fila['titulo'] as String,
          categoria: CategoriaDocumento.deClave(fila['categoria'] as String),
          ruta: fila['ruta'] as String,
          tipoMime: fila['tipo_mime'] as String,
          tamano: (fila['tamano_bytes'] as num).toInt(),
          subidoEl: DateTime.parse(fila['subido_el'] as String).toLocal(),
        ),
    ];
  }

  @override
  Future<void> subir(
    String cuenta,
    String temporada, {
    required String id,
    required String titulo,
    required CategoriaDocumento categoria,
    required ArchivoElegido archivo,
    required void Function(double) alAvanzar,
  }) async {
    _comprobarCuenta(cuenta);
    final tipo = tipoDocumento(archivo);
    final ruta = await _cliente.rpc(
      'preparar_documento',
      params: {
        'p_temporada': temporada,
        'p_id': id,
        'p_titulo': titulo,
        'p_categoria': categoria.clave,
        'p_tipo_mime': tipo,
        'p_tamano_bytes': archivo.bytes.length,
      },
    ) as String;
    final sesion = _cliente.auth.currentSession;
    if (sesion == null) throw const SesionCaducada();
    // El SDK no informa del progreso: se sube con la misma petición que él
    // usa (POST al objeto, sin sobrescribir) contando los bytes enviados.
    final api = _cliente.storage.from(bucketDocumentos);
    final peticion =
        _PeticionConProgreso(
            Uri.parse('${api.url}/object/$bucketDocumentos/$ruta'),
            archivo.bytes,
            alAvanzar,
          )
          ..headers.addAll({
            ...api.headers,
            'Authorization': 'Bearer ${sesion.accessToken}',
            'Content-Type': tipo,
            'x-upsert': 'false',
          });
    final cliente = http.Client();
    try {
      final respuesta = await http.Response.fromStream(
        await cliente.send(peticion),
      );
      // Duplicado: un intento anterior ya subió el archivo. Denegado: la ficha
      // ya está confirmada o el cargo cambió. En ambos casos decide la
      // confirmación, que comprueba archivo y permisos en la base de datos.
      final cuerpo = respuesta.body;
      final decideConfirmar =
          const {403, 409}.contains(respuesta.statusCode) ||
          cuerpo.contains('"409"') ||
          cuerpo.contains('"403"');
      if (respuesta.statusCode >= 300 && !decideConfirmar) {
        throw ErrorCuenta(
          respuesta.statusCode == 413
              ? 'El archivo supera los 10 MB.'
              : 'No se pudo subir el archivo. Reintenta.',
        );
      }
    } on http.ClientException {
      throw const ErrorCuenta('Sin conexión durante la subida. Reintenta.');
    } finally {
      cliente.close();
    }
    _comprobarCuenta(cuenta);
    await _cliente.rpc(
      'confirmar_documento',
      params: {'p_temporada': temporada, 'p_id': id},
    );
  }

  @override
  Future<void> editar(
    String cuenta,
    String temporada,
    String id,
    String titulo,
    CategoriaDocumento categoria,
  ) async {
    _comprobarCuenta(cuenta);
    await _cliente.rpc(
      'editar_documento',
      params: {
        'p_temporada': temporada,
        'p_id': id,
        'p_titulo': titulo,
        'p_categoria': categoria.clave,
      },
    );
  }

  @override
  Future<Uri> enlace(String cuenta, Documento documento) async {
    _comprobarCuenta(cuenta);
    final url = await _cliente.storage
        .from(bucketDocumentos)
        .createSignedUrl(documento.ruta, 60);
    return Uri.parse(url);
  }

  @override
  Future<void> eliminar(String cuenta, String temporada, String id) async {
    _comprobarCuenta(cuenta);
    final params = {'p_temporada': temporada, 'p_id': id};
    // Ocultar, borrar el archivo y cerrar: si algo falla entre medias, se
    // puede repetir y nunca queda visible una ficha sin archivo.
    final ruta = await _cliente.rpc(
      'iniciar_retirada_documento',
      params: params,
    ) as String;
    await _cliente.storage.from(bucketDocumentos).remove([ruta]);
    await _cliente.rpc('terminar_retirada_documento', params: params);
  }
}

/// Envía el cuerpo por trozos y avisa a medida que el cliente los consume.
// shortcut: en web el navegador recibe el cuerpo entero de golpe y el progreso
// salta al final; si hace falta progreso real en web, subir por TUS.
class _PeticionConProgreso extends http.BaseRequest {
  _PeticionConProgreso(Uri url, this._bytes, this._alAvanzar)
    : super('POST', url) {
    contentLength = _bytes.length;
  }
  final Uint8List _bytes;
  final void Function(double) _alAvanzar;

  @override
  http.ByteStream finalize() {
    super.finalize();
    return http.ByteStream(_trozos());
  }

  Stream<List<int>> _trozos() async* {
    const trozo = 64 * 1024;
    for (var desde = 0; desde < _bytes.length; desde += trozo) {
      final hasta = min(desde + trozo, _bytes.length);
      yield Uint8List.sublistView(_bytes, desde, hasta);
      _alAvanzar(hasta / _bytes.length);
    }
  }
}

ErrorCuenta interpretarErrorDocumento(Object causa) {
  if (causa is PostgrestException &&
      const {
        'Esta reserva ya corresponde a otro archivo.',
        'Falta subir el archivo.',
        'El formato o el tamaño del archivo no coinciden con la reserva.',
        'El documento no está disponible.',
        'No se encuentra el documento.',
        'El documento está en proceso de retirada.',
      }.contains(causa.message)) {
    return ErrorCuenta(causa.message);
  }
  if (causa is StorageException) {
    return const ErrorCuenta(
      'No se pudo acceder al archivo. Comprueba la conexión y reintenta.',
    );
  }
  return interpretarErrorTemporada(causa);
}
