@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _AlmacenPrueba extends GotrueAsyncStorage {
  final valores = <String, String>{};
  @override
  Future<String?> getItem({required String key}) async => valores[key];
  @override
  Future<void> setItem({required String key, required String value}) async =>
      valores[key] = value;
  @override
  Future<void> removeItem({required String key}) async => valores.remove(key);
}

void main() {
  test('el SDK intercambia el enlace PKCE, restaura la nueva clave al reabrir y guarda el cambio', () async {
    final almacen = _AlmacenPrueba();
    final servidor = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final llamadas = <String>[];
    final peticiones = <String, Map<String, dynamic>>{};
    Uri? recuperacion;
    const usuario = {
      'id': 'persona-prueba',
      'email': 'persona@example.test',
      'aud': 'authenticated',
      'created_at': '2026-01-01T00:00:00Z',
    };
    final datosSesion = {
      'access_token': 'sesion-de-prueba',
      'token_type': 'bearer',
      'expires_in': 3600,
      'refresh_token': 'renovacion-de-prueba',
      'user': usuario,
    };
    servidor.listen((peticion) async {
      final ruta = peticion.uri.path;
      final cuerpo = await utf8.decoder.bind(peticion).join();
      llamadas.add('${peticion.method} $ruta');
      if (jsonDecode(cuerpo.isEmpty ? 'null' : cuerpo)
          case final Map<String, dynamic> datos) {
        peticiones[ruta] = datos;
      }
      peticion.response.headers.contentType = ContentType.json;
      if (ruta == '/auth/v1/recover') recuperacion = peticion.uri;
      peticion.response.write(
        jsonEncode(switch (ruta) {
          '/auth/v1/token' => datosSesion,
          '/auth/v1/user' => usuario,
          _ => {},
        }),
      );
      await peticion.response.close();
    });
    addTearDown(() => servidor.close(force: true));
    SupabaseClient crearCliente() {
      final cliente = SupabaseClient(
        'http://127.0.0.1:${servidor.port}',
        'publicable-de-prueba',
        authOptions: AuthClientOptions(
          autoRefreshToken: false,
          authFlowType: AuthFlowType.pkce,
          pkceAsyncStorage: almacen,
        ),
      );
      addTearDown(cliente.dispose);
      return cliente;
    }

    final antes = CuentaSupabase(
      cliente: crearCliente(),
      almacenamiento: almacen,
    );
    await antes.pedirEnlace('persona@example.test');
    expect(
      recuperacion!.queryParameters['redirect_to'],
      'squadra://auth/callback',
    );
    expect(peticiones['/auth/v1/recover']?['code_challenge'], isNotEmpty);

    // Un proceso nuevo recibe el enlace. El widget se suscribe después del intercambio.
    final receptor = crearCliente();
    await receptor.auth.getSessionFromUrl(
      Uri.parse('squadra://auth/callback?code=prueba-local'),
    );
    var servicio = CuentaSupabase(cliente: receptor, almacenamiento: almacen);
    expect((await servicio.observarSesion().first)?.recuperando, isTrue);
    expect(peticiones['/auth/v1/token']?['code_verifier'], isNotEmpty);
    expect(peticiones['/auth/v1/token']?['auth_code'], 'prueba-local');

    // Simula la restauración de la sesión guardada por supabase_flutter.
    final reabierto = crearCliente();
    await reabierto.auth.setInitialSession(jsonEncode(datosSesion));
    servicio = CuentaSupabase(cliente: reabierto, almacenamiento: almacen);
    final sesion = await servicio.observarSesion().first;
    expect(sesion?.recuperando, isTrue);
    await servicio.cambiarClave(sesion!.id, 'nueva-de-prueba');
    expect(peticiones['/auth/v1/user']?['password'], 'nueva-de-prueba');
    expect((await servicio.observarSesion().first)?.recuperando, isFalse);
    // La consulta del segundo paso acompaña a cada cambio de sesión.
    expect(llamadas.where((l) => !l.endsWith('/rpc/estado_segundo_paso')), [
      'POST /auth/v1/recover',
      'POST /auth/v1/token',
      'PUT /auth/v1/user',
    ]);
  });

  test(
    'una sesión restaurada ya vencida y sin renovación se rechaza al abrir',
    () async {
      final almacen = _AlmacenPrueba();
      final cliente = SupabaseClient(
        'http://127.0.0.1:1',
        'clave-de-prueba',
        authOptions: AuthClientOptions(
          autoRefreshToken: false,
          pkceAsyncStorage: almacen,
        ),
      );
      addTearDown(cliente.dispose);
      String segmento(Map<String, Object> datos) =>
          base64Url.encode(utf8.encode(jsonEncode(datos))).replaceAll('=', '');
      final cabecera = segmento({'alg': 'HS256', 'typ': 'JWT'});
      final contenido = segmento({'exp': 1, 'sub': 'persona-prueba'});
      await cliente.auth.setInitialSession(
        jsonEncode({
          'access_token': '$cabecera.$contenido.cHJ1ZWJh',
          'token_type': 'bearer',
          'user': {'id': 'persona-prueba', 'email': 'persona@example.test'},
        }),
      );
      final cuenta = CuentaSupabase(cliente: cliente, almacenamiento: almacen);
      await expectLater(
        cuenta.observarSesion().first,
        throwsA(isA<SesionCaducada>()),
      );
    },
  );

  test('los errores de enlace, de credenciales y de sesión tienen acciones distintas', () {
    final vencido = interpretarErrorCuenta(
      const AuthException(
        'Email link expired',
        statusCode: 'otp_expired',
        code: 'access_denied',
      ),
    );
    expect(vencido.mensaje, contains('otro enlace'));
    expect(
      interpretarErrorCuenta(
        const AuthException('Invalid login', code: 'invalid_credentials'),
      ).mensaje,
      contains('incorrectos'),
    );
    expect(
      interpretarErrorCuenta(
        const PostgrestException(message: 'Expired JWT', code: 'PGRST303'),
      ),
      isA<SesionCaducada>(),
    );
  });
}
