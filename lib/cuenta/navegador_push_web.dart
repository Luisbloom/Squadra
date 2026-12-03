import 'dart:js_interop';

// Funciones de web/avisos_push.js.
@JS('squadraPush.admitido')
external bool? get _admitido;
@JS('squadraPush.permisoDenegado')
external bool _denegado();
@JS('squadraPush.actual')
external JSPromise<JSString> _actual();
@JS('squadraPush.suscribir')
external JSPromise<JSString> _suscribir(JSString clave);
@JS('squadraPush.cancelar')
external JSPromise<JSAny?> _cancelar();

bool get pushAdmitido => _admitido ?? false;
bool get pushDenegado => pushAdmitido && _denegado();
Future<String> suscripcionActual() async => (await _actual().toDart).toDart;
Future<String> suscribirPush(String clave) async =>
    (await _suscribir(clave.toJS).toDart).toDart;
Future<void> cancelarPush() async {
  await _cancelar().toDart;
}
