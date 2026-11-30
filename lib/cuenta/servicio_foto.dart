import 'dart:typed_data';

import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract interface class ServicioFoto {
  Future<String?> revision(String cuenta);
  Future<String> guardar(String cuenta, Uint8List jpeg);
  Future<void> quitar(String cuenta);
  Future<Uint8List> leer(String usuarioId, String revision);
}

class FotosSupabase implements ServicioFoto {
  FotosSupabase({SupabaseClient? cliente})
    : _cliente = cliente ?? Supabase.instance.client;

  final SupabaseClient _cliente;
  StorageFileApi get _archivos => _cliente.storage.from('fotos-perfil');

  void _comprobarCuenta(String cuenta) {
    if (_cliente.auth.currentUser?.id != cuenta) throw const SesionCaducada();
  }

  @override
  Future<String?> revision(String cuenta) async {
    _comprobarCuenta(cuenta);
    final perfil = await _cliente
        .from('perfiles')
        .select('foto_revision')
        .eq('id', cuenta)
        .single();
    _comprobarCuenta(cuenta);
    return perfil['foto_revision'] as String?;
  }

  @override
  Future<String> guardar(String cuenta, Uint8List jpeg) async {
    _comprobarCuenta(cuenta);
    if (jpeg.length > 96 * 1024 ||
        jpeg.length < 4 ||
        jpeg[0] != 0xff ||
        jpeg[1] != 0xd8 ||
        jpeg[jpeg.length - 2] != 0xff ||
        jpeg.last != 0xd9) {
      throw const ErrorCuenta('Elige una foto JPEG de hasta 96 KiB.');
    }
    await _archivos.uploadBinary(
      '$cuenta.jpg',
      jpeg,
      fileOptions: const FileOptions(
        upsert: true,
        contentType: 'image/jpeg',
        cacheControl: '0',
      ),
    );
    final actual = await revision(cuenta);
    if (actual == null) throw const ErrorCuenta('La foto se ha retirado.');
    return actual;
  }

  @override
  Future<void> quitar(String cuenta) async {
    _comprobarCuenta(cuenta);
    await _archivos.remove(['$cuenta.jpg']);
    _comprobarCuenta(cuenta);
  }

  @override
  Future<Uint8List> leer(String usuarioId, String revision) async {
    final cuenta = _cliente.auth.currentUser?.id;
    if (cuenta == null) throw const SesionCaducada();
    // Storage puede conservar una respuesta anterior tras sustituir o quitar
    // el archivo. La ficha del equipo determina la revisión visible ahora.
    final perfil = await _cliente
        .from('perfiles')
        .select('foto_revision')
        .eq('id', usuarioId)
        .maybeSingle();
    _comprobarCuenta(cuenta);
    if (perfil?['foto_revision'] != revision) {
      throw const StorageException('Esta foto ya no está disponible.');
    }
    final bytes = await _archivos.download(
      '$usuarioId.jpg',
      cacheNonce: revision,
    );
    _comprobarCuenta(cuenta);
    return bytes;
  }
}
