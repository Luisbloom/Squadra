import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SesionCuenta {
  const SesionCuenta(
    this.id,
    this.correo, {
    this.recuperando = false,
    this.faltaCodigo = false,
    this.conApp = true,
    this.conCorreo = false,
  });

  final String id;
  final String correo;
  final bool recuperando;

  /// La cuenta tiene una app de verificación y aún no se ha escrito el código:
  /// el servidor rechaza todo hasta entonces.
  final bool faltaCodigo;

  /// Métodos que la cuenta acepta para el segundo paso.
  final bool conApp;
  final bool conCorreo;
}

class ErrorCuenta implements Exception {
  const ErrorCuenta(this.mensaje);

  final String mensaje;
}

class SesionCaducada extends ErrorCuenta {
  const SesionCaducada() : super('Tu sesión ha caducado. Vuelve a entrar.');
}

abstract interface class ServicioCuenta {
  /// La primera emisión incluye la sesión restaurada.
  Stream<SesionCuenta?> observarSesion();
  Future<void> entrar(String correo, String clave);
  Future<void> entrarConGoogle();
  Future<bool> registrar(String nombre, String correo, String clave);
  Future<void> pedirEnlace(String correo);
  Future<void> cambiarClave(String id, String clave);
  Future<String> leerNombre(String id);
  Future<void> guardarNombre(String id, String nombre);
  Future<void> salir();

  /// Confirma el código de 6 cifras de la app de verificación.
  Future<void> confirmarCodigo(String codigo);

  /// Envía un código al correo de la cuenta. Con [perdiLaApp], al confirmarlo
  /// se quita la app de verificación (móvil perdido).
  Future<void> enviarCodigoCorreo({required bool perdiLaApp});

  /// Confirma el código del correo y abre la sesión.
  Future<void> confirmarCodigoCorreo(String codigo);

  /// Borra la cuenta (RGPD) y cierra la sesión en este dispositivo.
  Future<void> eliminarCuenta(String id);
}

class CuentaSupabase implements ServicioCuenta {
  CuentaSupabase({SupabaseClient? cliente, GotrueAsyncStorage? almacenamiento})
    : _cliente = cliente ?? Supabase.instance.client,
      _almacenamiento = almacenamiento ?? SharedPreferencesGotrueAsyncStorage();

  final SupabaseClient _cliente;
  final GotrueAsyncStorage _almacenamiento;
  String? _cambiandoClaveDe;
  static const _marcaRecuperacion = 'squadra.cuenta.recuperacion';

  static String get destinoCorreo =>
      kIsWeb ? Uri.base.resolve('.').toString() : 'squadra://auth/callback';

  @override
  Stream<SesionCuenta?> observarSesion() => _cliente.auth.onAuthStateChange
      .where((cambio) {
        // updateUser emite antes de que termine de guardarse el cambio local.
        return cambio.event != AuthChangeEvent.userUpdated ||
            cambio.session?.user.id != _cambiandoClaveDe;
      })
      .asyncMap((cambio) async {
        final sesion = cambio.session;
        if (sesion == null) {
          if (cambio.event == AuthChangeEvent.signedOut) {
            await _almacenamiento.removeItem(key: _marcaRecuperacion);
            if (cambio.signOutReason == SignOutReason.sessionExpired ||
                cambio.signOutReason == SignOutReason.sessionMissing) {
              throw const SesionCaducada();
            }
          }
          return null;
        }
        final id = sesion.user.id;
        if (cambio.event == AuthChangeEvent.passwordRecovery) {
          await _almacenamiento.setItem(key: _marcaRecuperacion, value: id);
        }
        if (sesion.isExpired) {
          // El SDK comparte la renovación con su restauración en segundo plano.
          final actual = await _cliente.auth.getSession();
          if (actual == null ||
              actual.isExpired && actual.refreshToken == null) {
            throw const SesionCaducada();
          }
        }
        final pendiente = await _almacenamiento.getItem(
          key: _marcaRecuperacion,
        );
        final estado = await _estadoSegundoPaso();
        return SesionCuenta(
          id,
          sesion.user.email ?? '',
          recuperando: pendiente == id,
          faltaCodigo: estado.falta,
          conApp: estado.app,
          conCorreo: estado.correo,
        );
      });

  // La app solo decide qué pantalla mostrar: quien manda es el servidor, que
  // rechaza toda petición sin el código aunque aquí no se pudiera leer.
  Future<({bool falta, bool app, bool correo})> _estadoSegundoPaso() async {
    try {
      final estado = await _cliente.rpc<Map<String, dynamic>?>(
        'estado_segundo_paso',
      );
      if (estado != null) {
        return (
          falta: estado['falta'] == true,
          app: estado['app'] == true,
          correo: estado['correo'] == true,
        );
      }
    } catch (_) {
      // Sin red: se decide con lo que dice el token (solo la app).
    }
    try {
      final nivel = _cliente.auth.mfa.getAuthenticatorAssuranceLevel();
      final falta =
          nivel.currentLevel == AuthenticatorAssuranceLevels.aal1 &&
          nivel.nextLevel == AuthenticatorAssuranceLevels.aal2;
      return (falta: falta, app: falta, correo: false);
    } on AuthException {
      return (falta: false, app: false, correo: false);
    }
  }

  Future<Map<String, dynamic>> _segundoPaso(Map<String, String> cuerpo) async {
    try {
      final respuesta = await _cliente.functions.invoke(
        'segundo-paso',
        body: cuerpo,
      );
      return Map<String, dynamic>.from(respuesta.data as Map);
    } on FunctionException catch (e) {
      final detalle = e.details;
      throw ErrorCuenta(
        detalle is Map && detalle['error'] is String
            ? detalle['error'] as String
            : 'No se pudo completar. Vuelve a intentarlo.',
      );
    }
  }

  @override
  Future<void> enviarCodigoCorreo({required bool perdiLaApp}) =>
      _segundoPaso({'accion': perdiLaApp ? 'perdi_la_app' : 'enviar'});

  @override
  Future<void> confirmarCodigoCorreo(String codigo) async {
    await _segundoPaso({'accion': 'confirmar', 'codigo': codigo});
    // Renovar avisa a la puerta, que vuelve a preguntar al servidor.
    await _cliente.auth.refreshSession();
  }

  @override
  Future<void> confirmarCodigo(String codigo) async {
    final factores = await _cliente.auth.mfa.listFactors();
    if (factores.totp.isEmpty) {
      throw const ErrorCuenta('No hay ninguna app de verificación activa.');
    }
    try {
      await _cliente.auth.mfa.challengeAndVerify(
        factorId: factores.totp.first.id,
        code: codigo,
      );
    } on AuthException {
      throw const ErrorCuenta(
        'Código incorrecto o caducado. Prueba con el siguiente.',
      );
    }
  }

  @override
  Future<void> entrar(String correo, String clave) async {
    await _cliente.auth.signInWithPassword(email: correo, password: clave);
  }

  @override
  Future<void> entrarConGoogle() async {
    final abierto = await _cliente.auth.signInWithOAuth(
      OAuthProvider.google,
      redirectTo: destinoCorreo,
    );
    if (!abierto) {
      throw const ErrorCuenta('No se pudo abrir Google. Vuelve a intentarlo.');
    }
  }

  @override
  Future<bool> registrar(String nombre, String correo, String clave) async {
    final respuesta = await _cliente.auth.signUp(
      email: correo,
      password: clave,
      data: {'nombre_visible': nombre},
      emailRedirectTo: destinoCorreo,
    );
    return respuesta.session != null;
  }

  @override
  Future<void> pedirEnlace(String correo) =>
      _cliente.auth.resetPasswordForEmail(correo, redirectTo: destinoCorreo);

  void _comprobarCuenta(String id) {
    if (_cliente.auth.currentSession?.user.id != id) {
      throw const SesionCaducada();
    }
  }

  @override
  Future<void> cambiarClave(String id, String clave) async {
    _comprobarCuenta(id);
    _cambiandoClaveDe = id;
    try {
      await _cliente.auth.updateUser(UserAttributes(password: clave));
      _comprobarCuenta(id);
      await _almacenamiento.removeItem(key: _marcaRecuperacion);
    } finally {
      _cambiandoClaveDe = null;
    }
  }

  @override
  Future<String> leerNombre(String id) async {
    _comprobarCuenta(id);
    final perfil = await _cliente
        .from('perfiles')
        .select('nombre_visible')
        .eq('id', id)
        .single();
    return perfil['nombre_visible'] as String;
  }

  @override
  Future<void> guardarNombre(String id, String nombre) async {
    _comprobarCuenta(id);
    await _cliente
        .from('perfiles')
        .update({'nombre_visible': nombre})
        .eq('id', id)
        .select('id')
        .single();
  }

  @override
  Future<void> salir() => _cliente.auth.signOut(scope: SignOutScope.local);

  @override
  Future<void> eliminarCuenta(String id) async {
    _comprobarCuenta(id);
    try {
      await _cliente.functions.invoke('eliminar-cuenta');
    } on FunctionException catch (error) {
      final detalle = error.details;
      if (error.status == 401) throw const SesionCaducada();
      throw ErrorCuenta(
        detalle is Map && detalle['error'] is String
            ? detalle['error'] as String
            : 'No se pudo eliminar la cuenta. Vuelve a intentarlo.',
      );
    }
    try {
      await salir();
    } catch (_) {
      // El servidor ya cerró las sesiones; el SDK borra la local igualmente.
    }
  }
}

ErrorCuenta interpretarErrorCuenta(Object error) {
  if (error is ErrorCuenta) return error;
  if (error is AuthSessionMissingException ||
      error is PostgrestException &&
          {'PGRST301', 'PGRST303'}.contains(error.code)) {
    return const SesionCaducada();
  }
  if (error is AuthException) {
    if (error is AuthPKCEGrantCodeExchangeError ||
        error.statusCode == 'otp_expired' ||
        error.code == 'access_denied' ||
        error.message.toLowerCase().contains('code verifier')) {
      return const ErrorCuenta(
        'Solicita otro enlace y ábrelo en el mismo navegador o dispositivo.',
      );
    }
    return switch (error.code) {
      'session_expired' ||
      'session_missing' ||
      'session_not_found' ||
      'bad_jwt' ||
      'invalid_jwt' ||
      'refresh_token_not_found' ||
      'refresh_token_already_used' => const SesionCaducada(),
      'invalid_credentials' => const ErrorCuenta(
        'El correo o la contraseña son incorrectos.',
      ),
      'email_not_confirmed' => const ErrorCuenta(
        'Confirma tu correo antes de entrar.',
      ),
      'user_already_exists' || 'email_exists' => const ErrorCuenta(
        'Ya hay una cuenta con ese correo. Prueba a entrar.',
      ),
      'weak_password' => const ErrorCuenta(
        'Elige una contraseña más segura, con letras, números y símbolos.',
      ),
      'same_password' => const ErrorCuenta(
        'Elige una contraseña distinta de la anterior.',
      ),
      'over_email_send_rate_limit' ||
      'over_request_rate_limit' => const ErrorCuenta(
        'Has hecho varios intentos. Espera un momento y vuelve a probar.',
      ),
      'otp_expired' ||
      'flow_state_expired' ||
      'flow_state_not_found' ||
      'bad_code_verifier' => const ErrorCuenta(
        'El enlace ya no es válido. Solicita otro y ábrelo en el mismo navegador o dispositivo.',
      ),
      _ => const ErrorCuenta(
        'No se pudo completar la solicitud. Comprueba la conexión y vuelve a intentarlo.',
      ),
    };
  }
  return const ErrorCuenta(
    'No se pudo completar la solicitud. Comprueba la conexión y vuelve a intentarlo.',
  );
}
