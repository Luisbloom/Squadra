import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:squadra/cuenta/servicio_foto.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Cada sesión recibe una clave opaca. El caché de imágenes de Flutter puede
// compartir una descarga entre cartas sin almacenar credenciales en la clave.
final _clavesDeSesion = Expando<Object>();

ImageProvider? fotoDeCarta(String? usuarioId, String? revision) {
  if (usuarioId == null || revision == null) return null;
  final sesion = Supabase.instance.client.auth.currentSession;
  if (sesion == null) return null;
  final clave = _clavesDeSesion[sesion] ??= Object();
  return _Retrato(clave, usuarioId, revision);
}

class _Retrato extends ImageProvider<_Retrato> {
  const _Retrato(this.sesion, this.usuarioId, this.revision);

  final Object sesion;
  final String usuarioId, revision;

  @override
  Future<_Retrato> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(_Retrato key, ImageDecoderCallback decode) =>
      MultiFrameImageStreamCompleter(codec: _descargar(decode), scale: 1);

  Future<ui.Codec> _descargar(ImageDecoderCallback decode) async {
    try {
      final bytes = await FotosSupabase().leer(usuarioId, revision);
      return await decode(await ui.ImmutableBuffer.fromUint8List(bytes));
    } catch (_) {
      // Al volver a la plantilla, un fallo de red debe poder reintentarse.
      scheduleMicrotask(() => PaintingBinding.instance.imageCache.evict(this));
      rethrow;
    }
  }

  @override
  int get hashCode => Object.hash(sesion, usuarioId, revision);

  @override
  bool operator ==(Object other) =>
      other is _Retrato &&
      identical(other.sesion, sesion) &&
      other.usuarioId == usuarioId &&
      other.revision == revision;
}
