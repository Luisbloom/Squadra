import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:squadra/temporadas/servicio_secciones.dart';

/// Temporada y sección abiertas. `seccion` null es la portada.
typedef Ubicacion = ({String temporada, SeccionTemporada? seccion});

/// En la web, la temporada y la sección abiertas van en la URL
/// (`#/temporada/<id>/<seccion>`) para volver a ellas al recargar.
abstract final class UbicacionWeb {
  static Ubicacion? _pendiente;

  /// Lee la URL con la que se cargó la página. Se llama en `main`, antes de
  /// que Flutter pueda reescribirla.
  static void iniciar() {
    if (kIsWeb) _pendiente = leer(PlatformDispatcher.instance.defaultRouteName);
  }

  /// La ubicación con la que se cargó la página, una sola vez.
  static Ubicacion? tomar() {
    final ubicacion = _pendiente;
    _pendiente = null;
    return ubicacion;
  }

  static void guardar(String? temporada, [SeccionTemporada? seccion]) {
    if (!kIsWeb) return;
    SystemNavigator.routeInformationUpdated(
      uri: Uri(path: ruta(temporada, seccion)),
      replace: true,
    );
  }

  static String ruta(String? temporada, [SeccionTemporada? seccion]) =>
      temporada == null
      ? '/'
      : '/temporada/$temporada${seccion == null ? '' : '/${seccion.name}'}';

  /// Lee `/temporada/<id>[/<seccion>]`; cualquier otra cosa es null.
  static Ubicacion? leer(String ruta) {
    final partes = Uri.tryParse(ruta)?.pathSegments ?? const [];
    if (partes.length < 2 || partes.length > 3 || partes[0] != 'temporada') {
      return null;
    }
    if (!RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(partes[1])) return null;
    final seccion = partes.length == 3
        ? SeccionTemporada.values.where((s) => s.name == partes[2]).firstOrNull
        : null;
    return (temporada: partes[1], seccion: seccion);
  }
}
