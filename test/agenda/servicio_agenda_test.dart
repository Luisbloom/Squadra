@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/agenda/actividad.dart';
import 'package:squadra/agenda/servicio_agenda.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('las horas de la sede mantienen segundos y fracciones al editar', () {
    expect(normalizarHora('8:00'), '08:00');
    expect(normalizarHora('08:00:00'), '08:00');
    expect(normalizarHora('08:00:00.010000'), '08:00:00.01');
    expect(normalizarHora('19:22:13'), '19:22:13');
    expect(normalizarHora('24:00:00'), '24:00');
    expect(normalizarHora('24:01'), isNull);
    expect(normalizarHora('25:00'), isNull);
    expect(normalizarHora('23:60'), isNull);
  });

  test('el SDK pagina en orden, respeta la cuenta y envía los campos deportivos a las RPC', () async {
    final servidor = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => servidor.close(force: true));
    final lecturas = <Uri>[];
    final escrituras = <(String, Map<String, dynamic>)>[];
    servidor.listen((peticion) async {
      final respuesta = peticion.response;
      respuesta.headers.contentType = ContentType.json;
      if (peticion.method == 'GET') {
        lecturas.add(peticion.uri);
        final total = lecturas.length == 1 ? 100 : 1;
        respuesta.write(
          jsonEncode([
            for (var i = 0; i < total; i++)
              {
                'id': 'actividad-${lecturas.length}-$i',
                'autor_id': 'capitana',
                'titulo': 'Presión alta',
                'fecha': '2026-03-29',
                'hora_inicio': '04:10:00',
                'hora_fin': '05:05:01',
                'categoria': 'entrenamiento',
                'hora_convocatoria': '03:55:00',
                'pabellon': 'Norte',
                'direccion': 'Calle Río',
                'notas': 'Pista 4',
                'notas_equipamiento': 'Petos rojos',
                'lista_convocados': ['marcos'],
                'lista_espera': ['ana'],
                'titulares_partido': {'marcos': 'ala'},
                'asistencias': [],
              },
          ]),
        );
      } else {
        final funcion = peticion.uri.pathSegments.last;
        escrituras.add((
          funcion,
          jsonDecode(await utf8.decoder.bind(peticion).join())
              as Map<String, dynamic>,
        ));
        if (funcion == 'eliminar_actividad') {
          respuesta.statusCode = HttpStatus.noContent;
        } else {
          respuesta.write(jsonEncode('actividad-1-0'));
        }
      }
      await respuesta.close();
    });
    final cliente = SupabaseClient(
      'http://127.0.0.1:${servidor.port}',
      'local',
      authOptions: const AuthClientOptions(
        autoRefreshToken: false,
        authFlowType: AuthFlowType.implicit,
      ),
    );
    addTearDown(cliente.dispose);
    final agenda = AgendaSupabase(cliente: cliente);
    await expectLater(
      agenda.listar('capitana', 'liga'),
      throwsA(isA<SesionCaducada>()),
    );
    await cliente.auth.setInitialSession(
      jsonEncode({
        'access_token': 'local',
        'refresh_token': 'renovacion',
        'token_type': 'bearer',
        'expires_in': 3600,
        'user': {
          'id': 'responsable',
          'aud': 'authenticated',
          'created_at': '2026-01-01T00:00:00Z',
        },
      }),
    );
    final actividades = await agenda.listar('responsable', 'liga');
    expect(actividades, hasLength(101));
    expect(lecturas.map((u) => u.queryParameters['offset']), ['0', '100']);
    for (final uri in lecturas) {
      expect(uri.pathSegments.last, 'actividades');
      expect(uri.queryParameters['temporada_id'], 'eq.liga');
      expect(uri.queryParameters['select'], contains('titulares_partido'));
      expect(uri.queryParameters['select'], contains('lista_espera'));
      expect(
        uri.queryParameters['order'],
        'fecha.asc.nullslast,hora_inicio.asc.nullslast,id.asc.nullslast',
      );
    }
    final actividad = actividades.first;
    expect(actividad.convocados, {'marcos'});
    expect(actividad.espera, ['ana']);
    expect(actividad.titulares, {'marcos': 'ala'});
    expect(actividad.respuestas, isEmpty);
    expect(actividad.autorId, 'capitana');
    await expectLater(
      agenda.guardar('otra', 'liga', actividad, editar: true),
      throwsA(isA<SesionCaducada>()),
    );
    await agenda.guardar('responsable', 'liga', actividad, editar: true);
    await agenda.eliminar('responsable', 'liga', actividad.id);
    expect(escrituras.map((e) => e.$1), [
      'guardar_actividad',
      'eliminar_actividad',
    ]);
    expect(escrituras.first.$2, {
      'p_temporada': 'liga',
      'p_id': 'actividad-1-0',
      'p_editar': true,
      'p_titulo': 'Presión alta',
      'p_fecha': '2026-03-29',
      'p_hora_inicio': '04:10',
      'p_hora_fin': '05:05:01',
      'p_categoria': 'entrenamiento',
      'p_pabellon': 'Norte',
      'p_direccion': 'Calle Río',
      'p_hora_convocatoria': '03:55',
      'p_notas': 'Pista 4',
      'p_notas_equipamiento': 'Petos rojos',
    });
    expect(escrituras.last.$2, {
      'p_temporada': 'liga',
      'p_id': 'actividad-1-0',
    });
  });
}
