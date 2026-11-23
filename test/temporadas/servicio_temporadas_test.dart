@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('el SDK consulta la membresía, ordena por inicio y envía los parámetros de las RPC', () async {
    final servidor = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => servidor.close(force: true));
    const fila = {
      'id': 'liga',
      'nombre': 'Liga sur',
      'nombre_equipo': 'Sala Sur',
      'sede': 'Córdoba',
      'fecha_inicio': '2026-09-01',
      'fecha_fin': '2027-06-30',
      'descripcion': null,
      'archivada_el': null,
      'miembros': [
        {'cargo': 'responsable'},
      ],
    };
    final consultas = <Uri>[];
    final escrituras = <(String, Map<String, dynamic>)>[];
    servidor.listen((peticion) async {
      peticion.response.headers.contentType = ContentType.json;
      if (peticion.method == 'GET') {
        consultas.add(peticion.uri);
        final id = peticion.uri.queryParameters['id'];
        peticion.response.write(jsonEncode(id == 'eq.ajena' ? [] : [fila]));
      } else {
        final cuerpo = await utf8.decoder.bind(peticion).join();
        final funcion = peticion.uri.pathSegments.last;
        escrituras.add((funcion, jsonDecode(cuerpo) as Map<String, dynamic>));
        if (funcion == 'crear_temporada') {
          peticion.response.write(jsonEncode('liga'));
        } else {
          peticion.response.statusCode = HttpStatus.noContent;
        }
      }
      await peticion.response.close();
    });
    final cliente = SupabaseClient(
      'http://127.0.0.1:${servidor.port}',
      'publicable-local',
      authOptions: const AuthClientOptions(
        autoRefreshToken: false,
        authFlowType: AuthFlowType.implicit,
      ),
    );
    addTearDown(cliente.dispose);
    final temporadas = TemporadasSupabase(cliente: cliente);
    await expectLater(temporadas.listar('ana'), throwsA(isA<SesionCaducada>()));
    await cliente.auth.setInitialSession(
      jsonEncode({
        'access_token': 'sesion-local',
        'refresh_token': 'renovacion-local',
        'token_type': 'bearer',
        'expires_in': 3600,
        'user': {
          'id': 'ana',
          'email': 'ana@example.test',
          'aud': 'authenticated',
          'created_at': '2026-01-01T00:00:00Z',
        },
      }),
    );
    final lista = await temporadas.listar('ana');
    final temporada = await temporadas.leer('ana', 'liga');
    expect(lista.single.id, 'liga');
    expect(temporada.esResponsable, isTrue);
    expect(temporada.datos.equipo, 'Sala Sur');
    expect(temporada.datos.inicio, DateTime(2026, 9));
    expect(consultas.first.path, '/rest/v1/temporadas');
    expect(
      consultas.first.queryParameters['order'],
      startsWith('fecha_inicio.asc'),
    );
    expect(
      consultas.first.queryParameters['select'],
      contains('miembros!inner(cargo)'),
    );
    expect(
      consultas.every(
        (u) => u.queryParameters['miembros.usuario_id'] == 'eq.ana',
      ),
      isTrue,
    );
    expect(consultas.last.queryParameters['id'], 'eq.liga');
    await expectLater(
      temporadas.leer('ana', 'ajena'),
      throwsA(
        isA<ErrorCuenta>().having(
          (e) => e.mensaje,
          'motivo',
          contains('no está disponible'),
        ),
      ),
    );
    await expectLater(
      temporadas.crear('otra', temporada.datos),
      throwsA(isA<SesionCaducada>()),
    );
    expect(await temporadas.crear('ana', temporada.datos), 'liga');
    await temporadas.editar('ana', 'liga', temporada.datos);
    await temporadas.archivar('ana', 'liga', true);
    await temporadas.archivar('ana', 'liga', false);
    const campos = {
      'p_nombre': 'Liga sur',
      'p_nombre_equipo': 'Sala Sur',
      'p_sede': 'Córdoba',
      'p_fecha_inicio': '2026-09-01',
      'p_fecha_fin': '2027-06-30',
      'p_descripcion': null,
    };
    expect(escrituras.map((e) => e.$1), [
      'crear_temporada',
      'editar_temporada',
      'archivar_temporada',
      'archivar_temporada',
    ]);
    expect(escrituras[0].$2, campos);
    expect(escrituras[1].$2, {'p_temporada': 'liga', ...campos});
    expect(escrituras[2].$2, {'p_temporada': 'liga', 'p_archivar': true});
    expect(escrituras[3].$2, {'p_temporada': 'liga', 'p_archivar': false});
  });
}
