@TestOn('vm')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/agenda/servicio_agenda.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test(
    'el SDK suscribe la temporada, distingue revisiones y retira el canal',
    () async {
      final servidor = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => servidor.close(force: true));
      final alta = Completer<Map<String, dynamic>>();
      late WebSocket socket;
      late String tema;
      var cerrado = false;
      servidor.listen((peticion) async {
        socket = await WebSocketTransformer.upgrade(peticion);
        socket.listen((datos) {
          final mensaje = jsonDecode(datos as String) as List;
          if (mensaje[3] != 'phx_join' && mensaje[3] != 'phx_leave') return;
          final respuesta = <String, dynamic>{};
          if (mensaje[3] == 'phx_join') {
            tema = mensaje[2] as String;
            final filtro =
                mensaje[4]['config']['postgres_changes'].single
                    as Map<String, dynamic>;
            respuesta['postgres_changes'] = [
              {...filtro, 'id': 42},
            ];
            alta.complete(filtro);
          }
          // El SDK puede despedirse cuando la prueba ya ha cerrado el socket.
          if (cerrado) return;
          socket.add(
            jsonEncode([
              ...mensaje.take(3),
              'phx_reply',
              {'status': 'ok', 'response': respuesta},
            ]),
          );
        });
      });
      final cliente = SupabaseClient(
        'http://127.0.0.1:${servidor.port}',
        'local',
      );
      addTearDown(cliente.dispose);
      await cliente.auth.setInitialSession(
        jsonEncode({
          'access_token': 'local',
          'refresh_token': 'local',
          'token_type': 'bearer',
          'expires_in': 3600,
          'user': {
            'id': 'jugador',
            'aud': 'authenticated',
            'created_at': '2026-01-01T00:00:00Z',
          },
        }),
      );
      final agenda = AgendaSupabase(cliente: cliente);
      await expectLater(
        agenda.vigilar('otra', 'liga'),
        emitsError(isA<SesionCaducada>()),
      );
      expect(cliente.getChannels(), isEmpty);
      final eventos = StreamIterator(agenda.vigilar('jugador', 'liga'));
      Future<EventoAgenda> siguiente() async {
        expect(
          await eventos.moveNext().timeout(const Duration(seconds: 5)),
          isTrue,
        );
        return eventos.current;
      }

      expect(await siguiente(), EventoAgenda.conectada);
      final filtro = await alta.future;
      expect(filtro['schema'], 'public');
      expect(filtro['table'], 'temporadas');
      expect(filtro['event'], 'UPDATE');
      expect(filtro['filter'], 'id=eq.liga');
      // 3 sigue a 2: solo cambió a1. De 3 a 5 falta un aviso: se relee todo.
      for (final (revision, actividad) in [
        (1, null),
        (1, null),
        (2, null),
        (3, 'a1'),
        (5, 'a2'),
      ]) {
        socket.add(
          jsonEncode([
            null,
            null,
            tema,
            'postgres_changes',
            {
              'ids': [42],
              'data': {
                'schema': 'public',
                'table': 'temporadas',
                'type': 'UPDATE',
                'columns': [
                  {'name': 'revision_agenda', 'type': 'int8'},
                ],
                'record': {
                  'revision_agenda': revision,
                  'ultima_actividad': actividad,
                },
                'old_record': <String, dynamic>{},
                'commit_timestamp': '2026-01-01T00:00:00Z',
              },
            },
          ]),
        );
      }
      socket.add(
        jsonEncode([
          null,
          null,
          tema,
          'system',
          {'status': 'error', 'message': 'Sin réplica'},
        ]),
      );
      expect(await siguiente(), EventoAgenda.revision);
      expect(await siguiente(), EventoAgenda.revision);
      expect(await siguiente(), const EventoAgenda.actividad('a1'));
      expect(await siguiente(), EventoAgenda.revision);
      expect(await siguiente(), EventoAgenda.desconectada);
      await eventos.cancel();
      expect(cliente.getChannels(), isEmpty);
      cerrado = true;
      await socket.close();
    },
  );
}
