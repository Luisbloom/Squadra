import 'package:supabase_flutter/supabase_flutter.dart';

class ErrorConfiguracion implements Exception {
  const ErrorConfiguracion(this.mensaje);

  final String mensaje;
}

class ConfiguracionSupabase {
  const ConfiguracionSupabase({
    this.url = const String.fromEnvironment('SUPABASE_URL'),
    this.clavePublicable = const String.fromEnvironment(
      'SUPABASE_PUBLISHABLE_KEY',
    ),
  });

  final String url;
  final String clavePublicable;

  void validar() {
    final uri = Uri.tryParse(url);
    // HTTP solo para el Supabase local de la demo (scripts/demo-local.ps1).
    final local = const {'localhost', '127.0.0.1', '::1'}.contains(uri?.host);
    if (uri == null ||
        !(uri.scheme == 'https' || (uri.scheme == 'http' && local)) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasQuery ||
        uri.hasFragment) {
      throw const ErrorConfiguracion(
        'Configura SUPABASE_URL con la URL HTTPS del proyecto y vuelve a compilar.',
      );
    }
    if (!RegExp(r'^sb_publishable_[a-zA-Z0-9_-]+$').hasMatch(clavePublicable)) {
      throw const ErrorConfiguracion(
        'Configura SUPABASE_PUBLISHABLE_KEY con la clave publicable del proyecto y vuelve a compilar.',
      );
    }
  }
}

Future<void> inicializarSupabase() async {
  const configuracion = ConfiguracionSupabase();
  configuracion.validar();
  try {
    await Supabase.initialize(
      url: configuracion.url.replaceFirst(RegExp(r'/+$'), ''),
      publishableKey: configuracion.clavePublicable,
    );
  } catch (_) {
    // El SDK crea el cliente antes de terminar de leer la sesión local.
    // Libera esa instancia parcial para que Reintentar repita el arranque.
    try {
      final instancia = Supabase.instance;
      if (instancia.isInitialized) await instancia.dispose();
    } on AssertionError {
      // En modo depuración, el getter exige que el cliente ya se haya creado.
    }
    rethrow;
  }
}
