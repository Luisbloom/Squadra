import 'dart:async';

import 'package:squadra/agenda/actividad.dart';
import 'package:squadra/comun/identificador.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum EventoAgenda { conectada, desconectada, revision }

abstract interface class ServicioAgenda {
  Future<Map<String, String>> plantilla(String cuenta, String temporada);
  Future<void> participar(
    String cuenta,
    String temporada,
    String actividad,
    bool valor, {
    String? convocado,
    String? sustituye,
  });
  Future<void> moverEnEspera(
    String cuenta,
    String temporada,
    String actividad,
    String jugador, {
    required bool subir,
  });
  Stream<EventoAgenda> vigilar(String cuenta, String temporada);
  Future<List<Actividad>> listar(String cuenta, String temporada);
  Future<void> guardar(
    String cuenta,
    String temporada,
    Actividad actividad, {
    required bool editar,
  });
  Future<void> eliminar(String cuenta, String temporada, String id);
}

class AgendaSupabase implements ServicioAgenda {
  AgendaSupabase({SupabaseClient? cliente})
    : _cliente = cliente ?? Supabase.instance.client;

  final SupabaseClient _cliente;

  @override
  Future<Map<String, String>> plantilla(String cuenta, String temporada) async {
    final equipo = await EquipoSupabase(cliente: _cliente)
        .miembros(cuenta, temporada);
    return {for (final miembro in equipo) miembro.usuarioId: miembro.nombre};
  }

  @override
  Future<void> participar(
    String cuenta,
    String temporada,
    String actividad,
    bool valor, {
    String? convocado,
    String? sustituye,
  }) async {
    _comprobarCuenta(cuenta);
    await _cliente.rpc(
      'cambiar_participacion',
      params: {
        'p_temporada': temporada,
        'p_actividad': actividad,
        'p_valor': valor,
        'p_convocado': convocado,
        'p_sustituye': sustituye,
      },
    );
    _comprobarCuenta(cuenta);
  }

  @override
  Future<void> moverEnEspera(
    String cuenta,
    String temporada,
    String actividad,
    String jugador, {
    required bool subir,
  }) async {
    _comprobarCuenta(cuenta);
    await _cliente.rpc(
      'mover_en_espera',
      params: {
        'p_temporada': temporada,
        'p_actividad': actividad,
        'p_jugador': jugador,
        'p_subir': subir,
      },
    );
    _comprobarCuenta(cuenta);
  }

  void _comprobarCuenta(String cuenta) {
    if (_cliente.auth.currentUser?.id != cuenta) throw const SesionCaducada();
  }

  @override
  Stream<EventoAgenda> vigilar(String cuenta, String temporada) {
    if (_cliente.auth.currentUser?.id != cuenta) {
      return Stream.error(const SesionCaducada());
    }
    late final StreamController<EventoAgenda> eventos;
    late final RealtimeChannel canal;
    int? revision;
    void emitir(EventoAgenda evento) {
      if (eventos.hasListener && _cliente.auth.currentUser?.id == cuenta) {
        eventos.add(evento);
      }
    }

    eventos = StreamController(
      onListen: () {
        canal = _cliente.channel(
          'agenda-$temporada-${nuevoIdentificador()}',
          opts: const RealtimeChannelConfig(replicationReady: true),
        );
        canal
            .onPostgresChanges(
              event: PostgresChangeEvent.update,
              schema: 'public',
              table: 'temporadas',
              filter: PostgresChangeFilter(
                type: PostgresChangeFilterType.eq,
                column: 'id',
                value: temporada,
              ),
              callback: (cambio) {
                final siguiente = cambio.newRecord['revision_agenda'];
                if (siguiente is int && revision != siguiente) {
                  revision = siguiente;
                  emitir(EventoAgenda.revision);
                }
              },
            )
            .onSystemEvents((mensaje) {
              // La réplica puede quedar lista después de la respuesta al join.
              if (mensaje is Map && mensaje['status'] == 'ok') {
                emitir(EventoAgenda.conectada);
              }
            })
            .subscribe((estado, _) {
              if (estado == RealtimeSubscribeStatus.subscribed) {
                revision = null;
                emitir(EventoAgenda.conectada);
              } else {
                emitir(EventoAgenda.desconectada);
              }
            });
      },
      onCancel: () async {
        await _cliente.removeChannel(canal);
      },
    );
    return eventos.stream;
  }

  @override
  Future<List<Actividad>> listar(String cuenta, String temporada) async {
    const limite = 100;
    final actividades = <Actividad>[];
    for (var desde = 0; ; desde += limite) {
      _comprobarCuenta(cuenta);
      final pagina = await _cliente
          .from('actividades')
          .select(
            'id,autor_id,titulo,fecha,hora_inicio,hora_fin,categoria,pabellon,direccion,hora_convocatoria,notas,notas_equipamiento,lista_convocados,lista_espera,titulares_partido,asistencias(usuario_id,asiste)',
          )
          .eq('temporada_id', temporada)
          .order('fecha', ascending: true)
          .order('hora_inicio', ascending: true)
          .order('id', ascending: true)
          .range(desde, desde + limite - 1);
      _comprobarCuenta(cuenta);
      for (final fila in pagina) {
        String? hora(String columna) => fila[columna] == null
            ? null
            : normalizarHora(fila[columna] as String);
        final asistencia = (fila['asistencias'] as List? ?? const [])
            .cast<Map>();
        actividades.add(
          Actividad(
            id: fila['id'] as String,
            autorId: fila['autor_id'] as String,
            titulares: Map<String, String>.from(
              fila['titulares_partido'] as Map,
            ),
            respuestas: {
              for (final fila in asistencia)
                if (fila['asiste'] is bool)
                  fila['usuario_id'] as String: fila['asiste'] as bool,
            },
            convocados: (fila['lista_convocados'] as List)
                .cast<String>()
                .toSet(),
            espera: (fila['lista_espera'] as List? ?? const []).cast<String>(),
            titulo: fila['titulo'] as String,
            fecha: DateTime.parse(fila['fecha'] as String),
            inicio: hora('hora_inicio')!,
            fin: hora('hora_fin'),
            convocatoria: hora('hora_convocatoria'),
            categoria: CategoriaActividad.values.byName(
              fila['categoria'] as String,
            ),
            pabellon: fila['pabellon'] as String?,
            direccion: fila['direccion'] as String?,
            equipamiento: fila['notas_equipamiento'] as String?,
            notas: fila['notas'] as String?,
          ),
        );
      }
      if (pagina.length < limite) return actividades;
    }
  }

  @override
  Future<void> guardar(
    String cuenta,
    String temporada,
    Actividad actividad, {
    required bool editar,
  }) async {
    _comprobarCuenta(cuenta);
    await _cliente.rpc(
      'guardar_actividad',
      params: {
        'p_temporada': temporada,
        'p_id': actividad.id,
        'p_editar': editar,
        'p_titulo': actividad.titulo,
        'p_fecha': actividad.fecha.toIso8601String().split('T').first,
        'p_hora_inicio': actividad.inicio,
        'p_hora_fin': actividad.fin,
        'p_categoria': actividad.categoria.name,
        'p_pabellon': actividad.pabellon,
        'p_direccion': actividad.direccion,
        'p_hora_convocatoria': actividad.convocatoria,
        'p_notas': actividad.notas,
        'p_notas_equipamiento': actividad.equipamiento,
      },
    );
    _comprobarCuenta(cuenta);
  }

  @override
  Future<void> eliminar(String cuenta, String temporada, String id) async {
    _comprobarCuenta(cuenta);
    await _cliente.rpc(
      'eliminar_actividad',
      params: {'p_temporada': temporada, 'p_id': id},
    );
    _comprobarCuenta(cuenta);
  }
}

ErrorCuenta interpretarErrorAgenda(Object causa) {
  if (causa is PostgrestException &&
      const {
        'Ya hay 14 convocados.',
        'Solo puedes convocar a quien haya marcado Voy.',
        'Ese jugador ya no está convocado.',
        'Ese jugador ya no está en la lista de espera.',
        'La actividad ya no existe.',
        'La fecha de la actividad debe estar dentro de la temporada.',
      }.contains(causa.message)) {
    return ErrorCuenta(causa.message);
  }
  return interpretarErrorTemporada(causa);
}
