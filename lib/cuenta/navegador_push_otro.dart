// Fuera del navegador no hay Web Push (la APK usará FCM).
bool get pushAdmitido => false;
bool get pushDenegado => false;
Future<String> suscripcionActual() async => '';
Future<String> suscribirPush(String clave) =>
    throw UnsupportedError('Los avisos web solo existen en el navegador.');
Future<void> cancelarPush() async {}
