import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:squadra/temporadas/servicio_secciones.dart';

/// Temporada y sección abiertas. `seccion` null es la portada.
typedef Ubicacion = ({String temporada, SeccionTemporada? seccion});

/// En la web, cada pantalla tiene su dirección (`/entrar`, `/temporadas`,
/// `/temporada/<id>/<seccion>`, `/mi-cuenta`…) y su título de pestaña, y al
/// recargar se vuelve a ella. La raíz `/` es la landing (web/arranque.js).
abstract final class UbicacionWeb {
  static Ubicacion? _pendiente;
  static String? _invitacion;
  static bool _perfil = false;

  static const rutaPerfil = '/mi-perfil';

  /// La última dirección escrita, para volver a ella al cerrar una pantalla.
  static ({String ruta, String? titulo})? actual;

  /// Lee la URL con la que se cargó la página. Se llama en `main`, antes de
  /// que Flutter pueda reescribirla.
  static void iniciar() {
    if (!kIsWeb) return;
    final ruta = PlatformDispatcher.instance.defaultRouteName;
    _pendiente = leer(ruta);
    _invitacion = leerInvitacion(ruta);
    // /mi-cuenta fue la dirección de los primeros días.
    _perfil = const [
      rutaPerfil,
      '/mi-cuenta',
    ].contains(Uri.tryParse(ruta)?.path);
  }

  /// Si la página se cargó en Mi cuenta, una sola vez.
  static bool tomarPerfil() {
    final perfil = _perfil;
    _perfil = false;
    return perfil;
  }

  /// Escribe [ruta] en la dirección (sin añadir historial) y pone el título.
  static void ir(String ruta, {String? titulo}) {
    if (!kIsWeb) return;
    actual = (ruta: ruta, titulo: titulo);
    SystemNavigator.routeInformationUpdated(
      uri: Uri(path: ruta),
      replace: true,
    );
    SystemChrome.setApplicationSwitcherDescription(
      ApplicationSwitcherDescription(
        label: titulo == null ? 'Squadra' : '$titulo · Squadra',
      ),
    );
  }

  /// El código del enlace de invitación (`#/unirse/<código>`), una sola vez.
  static String? tomarInvitacion() {
    final codigo = _invitacion;
    _invitacion = null;
    if (codigo != null) guardar(null);
    return codigo;
  }

  static String? leerInvitacion(String ruta) {
    final partes = Uri.tryParse(ruta)?.pathSegments ?? const [];
    return partes.length == 2 && partes[0] == 'unirse' && partes[1].isNotEmpty
        ? partes[1]
        : null;
  }

  /// La ubicación con la que se cargó la página, una sola vez.
  static Ubicacion? tomar() {
    final ubicacion = _pendiente;
    _pendiente = null;
    return ubicacion;
  }

  static void guardar(String? temporada, [SeccionTemporada? seccion]) => ir(
    ruta(temporada, seccion),
    titulo: temporada == null
        ? 'Mis temporadas'
        : seccion?.etiqueta ?? 'Inicio',
  );

  static String ruta(String? temporada, [SeccionTemporada? seccion]) =>
      temporada == null
      ? '/temporadas'
      : '/temporada/$temporada${seccion == null ? '' : '/${tramo(seccion)}'}';

  /// La sección en la dirección con el nombre que se ve: «Tesorería» es
  /// `tesoreria` y «Plantilla» `plantilla` (no los nombres internos).
  static String tramo(SeccionTemporada seccion) => seccion.etiqueta
      .toLowerCase()
      .replaceAll('á', 'a')
      .replaceAll('é', 'e')
      .replaceAll('í', 'i')
      .replaceAll('ó', 'o')
      .replaceAll('ú', 'u');

  /// Lee `/temporada/<id>[/<seccion>]`; cualquier otra cosa es null.
  static Ubicacion? leer(String ruta) {
    final partes = Uri.tryParse(ruta)?.pathSegments ?? const [];
    if (partes.length < 2 || partes.length > 3 || partes[0] != 'temporada') {
      return null;
    }
    if (!RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(partes[1])) return null;
    final seccion = partes.length == 3
        // También el nombre interno, el de los enlaces antiguos (/balance…).
        ? SeccionTemporada.values
              .where((s) => tramo(s) == partes[2] || s.name == partes[2])
              .firstOrNull
        : null;
    return (temporada: partes[1], seccion: seccion);
  }
}
