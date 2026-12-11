import 'dart:js_interop';

@JS('location.pathname')
external String get _ruta;
@JS('location.hash')
external String get _hash;
@JS('history.replaceState')
external void _reemplazar(JSAny? estado, String titulo, String url);

/// «Crea tu equipo» en la landing abre /alta. Se lee una vez y la dirección
/// pasa a /entrar: si no, al cerrar sesión volvería a salir la inscripción.
bool tomarAlta() {
  if (!_ruta.endsWith('/alta')) return false;
  _reemplazar(null, '', '/entrar$_hash');
  return true;
}

@JS('location.assign')
external void _ir(String url);

/// La marca de la pantalla de acceso lleva a la landing, que vive en la raíz.
void volverALanding() => _ir('/');
