import 'dart:js_interop';

@JS('location.search')
external String get _busqueda;
@JS('location.pathname')
external String get _ruta;
@JS('location.hash')
external String get _hash;
@JS('history.replaceState')
external void _reemplazar(JSAny? estado, String titulo, String url);

/// «Crea tu equipo» en la landing deja `?alta` en la dirección. Se lee una
/// vez y se quita: si no, al cerrar sesión volvería a salir la inscripción y
/// al recargar se saltaría la landing.
bool tomarAlta() {
  if (_busqueda != '?alta') return false;
  _reemplazar(null, '', '$_ruta$_hash');
  return true;
}

@JS('location.assign')
external void _ir(String url);

/// La marca de la pantalla de acceso lleva a la landing, como su logo lleva a
/// la portada. Sin sesión ni parámetros, index.html enseña la landing.
void volverALanding() => _ir('./');
