@TestOn('vm')
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test(
    'el código es corto, se lee escrito de cualquier forma y vale el antiguo',
    () {
      final codigo = nuevoCodigoInvitacion();
      expect(codigo, matches(RegExp(r'^[A-HJKMNP-Z2-9]{8}$')));
      expect(nuevoCodigoInvitacion(), isNot(codigo));
      final visible = mostrarCodigoInvitacion(codigo);
      expect(visible, '${codigo.substring(0, 4)}-${codigo.substring(4)}');
      for (final escrito in [
        codigo,
        visible,
        ' ${visible.toLowerCase()} ',
        '${codigo.substring(0, 4)} ${codigo.substring(4)}',
        enlaceInvitacion(codigo),
      ]) {
        expect(leerCodigoInvitacion(escrito), codigo, reason: escrito);
      }
      expect(leerCodigoInvitacion(codigo.substring(0, 7)), isNull);
      expect(leerCodigoInvitacion('K7QM-2XP0'), isNull); // el 0 no existe
      const antiguo = 'A1A1A1A1-1234-4567-87AB-0123456789AB';
      expect(leerCodigoInvitacion(antiguo), antiguo.toLowerCase());
    },
  );

  test(
    'el SDK conecta el código, la temporada y el cargo con sus RPC',
    () async {
      final servidor = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => servidor.close(force: true));
      final lecturas = <Uri>[];
      final escrituras = <(String, Map<String, dynamic>)>[];
      servidor.listen((peticion) async {
        final respuesta = peticion.response;
        respuesta.headers.contentType = ContentType.json;
        final recurso = peticion.uri.pathSegments.last;
        if (peticion.method == 'GET') {
          lecturas.add(peticion.uri);
          respuesta.write(
            jsonEncode(
              recurso == 'miembros'
                  ? [
                      {
                        'usuario_id': 'nico',
                        'cargo': 'capitan',
                        'perfiles': {
                          'nombre_visible': 'Nico',
                          'foto_revision': 'foto-1',
                        },
                      },
                    ]
                  : [
                      {
                        'id': 'invitacion',
                        'correo': 'nico@example.test',
                        'cargo': 'capitan',
                        'estado': 'aceptada',
                        'caduca_el': '2026-11-27T18:00:00Z',
                      },
                    ],
            ),
          );
        } else {
          escrituras.add((
            recurso,
            jsonDecode(await utf8.decoder.bind(peticion).join())
                as Map<String, dynamic>,
          ));
          if (recurso == 'crear_invitacion' ||
              recurso == 'aceptar_invitacion') {
            respuesta.write(
              jsonEncode(recurso == 'crear_invitacion' ? 'invitacion' : 'liga'),
            );
          } else {
            respuesta.statusCode = HttpStatus.noContent;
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
      final equipo = EquipoSupabase(cliente: cliente);
      final codigo = nuevoCodigoInvitacion();
      await expectLater(
        equipo.aceptar('nico', codigo),
        throwsA(isA<SesionCaducada>()),
      );
      Future<void> iniciar(String id) async {
        await cliente.auth.setInitialSession(
          jsonEncode({
            'access_token': 'sesion-local',
            'refresh_token': 'renovacion-local',
            'token_type': 'bearer',
            'expires_in': 3600,
            'user': {
              'id': id,
              'aud': 'authenticated',
              'created_at': '2026-01-01T00:00:00Z',
            },
          }),
        );
      }

      await iniciar('hugo');
      expect(
        await equipo.crear(
          'hugo',
          'liga',
          ' NICO@example.test ',
          'capitan',
          codigo,
        ),
        'invitacion',
      );
      await iniciar('nico');
      expect(await equipo.aceptar('nico', ' ${codigo.toUpperCase()} '), 'liga');
      expect((await equipo.miembros('nico', 'liga')).single, (
        usuarioId: 'nico',
        nombre: 'Nico',
        cargo: 'capitan',
        posicion: null,
        dorsal: null,
        puesto: null,
        eliminado: false,
        fotoRevision: 'foto-1',
      ));
      await iniciar('hugo');
      final invitacion = (await equipo.invitaciones('hugo', 'liga')).single;
      expect(invitacion.estado, 'aceptada');
      expect(invitacion.caducaEl.toUtc(), DateTime.utc(2026, 11, 27, 18));
      await equipo.cambiarCargo('hugo', 'liga', 'nico', 'jugador');
      await equipo.revocar('hugo', 'liga', 'otra');
      expect(lecturas.map((u) => u.pathSegments.last), [
        'miembros',
        'estado_invitaciones',
      ]);
      expect(
        lecturas.every((u) => u.queryParameters['temporada_id'] == 'eq.liga'),
        isTrue,
      );
      expect(escrituras.map((e) => e.$1), [
        'crear_invitacion',
        'aceptar_invitacion',
        'cambiar_cargo',
        'revocar_invitacion',
      ]);
      expect(escrituras[0].$2, {
        'p_temporada': 'liga',
        'p_correo': 'nico@example.test',
        'p_cargo': 'capitan',
        'p_codigo': codigo,
      });
      expect(escrituras[1].$2, {'p_codigo': codigo});
      expect(escrituras[2].$2, {
        'p_temporada': 'liga',
        'p_usuario': 'nico',
        'p_cargo': 'jugador',
      });
      expect(escrituras[3].$2, {'p_temporada': 'liga', 'p_invitacion': 'otra'});
    },
  );
}
