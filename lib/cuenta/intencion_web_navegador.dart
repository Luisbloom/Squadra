import 'dart:js_interop';

@JS('location.assign')
external void _ir(String url);

/// La marca de la pantalla de acceso lleva a la landing, que vive en la raíz.
void volverALanding() => _ir('/');
