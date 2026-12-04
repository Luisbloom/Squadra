import 'dart:async';

import 'package:squadra/agenda/actividad.dart';
import 'package:squadra/comun/identificador.dart';
import 'package:squadra/partido/acta.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Lo que avisa [ServicioAgenda.vigilar].
final class EventoAgenda {
  const EventoAgenda._(this._tipo, [this.actividad]);
  static const conectada = EventoAgenda._(0);
  static const desconectada = EventoAgenda._(1);

  /// Puede haber cambiado cualquier cosa: hay que releer la agenda entera.
  static const revision = EventoAgenda._(2);

  /// Solo cambió [actividad]: sus datos o las respuestas a ella.
  const EventoAgenda.actividad(String actividad) : this._(2, actividad);

  final int _tipo;
  final String? actividad;

  @override
  bool operator ==(Object other) =>
      other is EventoAgenda &&
      other._tipo == _tipo &&
      other.actividad == actividad;

  @override
  int get hashCode => Object.hash(_tipo, actividad);
}

/// [actual] con las actividades [ids] sustituidas por [leidas]; las que no
/// vienen en [leidas] se han borrado. En el orden de [ServicioAgenda.listar].
List<Actividad> conCambios(
  List<Actividad> actual,
  Set<String> ids,
  List<Actividad> leidas,
) => [...actual.where((a) => !ids.contains(a.id)), ...leidas]
  ..sort((a, b) {
    final dia = a.fecha.compareTo(b.fecha);
    if (dia != 0) return dia;
    final hora = a.inicio.compareTo(b.inicio);
    return hora != 0 ? hora : a.id.compareTo(b.id);
  });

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
  Future<void> guardarActa(
    String cuenta,
    String temporada,
    String partido,
    int favor,
    int contra,
    Map<String, Linea> lineas,
  );
  Future<void> votarMvp(
    String cuenta,
    String temporada,
    String partido,
    String votado,
  );

  /// Enlace privado (.ics) para suscribirse a la agenda desde un calendario.
  /// Con [renovar], uno nuevo: el anterior deja de funcionar.
  Future<Uri> enlaceCalendario(
    String cuenta,
    String temporada, {
    bool renovar = false,
  });
  Stream<EventoAgenda> vigilar(String cuenta, String temporada);

  /// Toda la agenda o, con [solo], esas actividades (las que sigan existiendo).
  /// Con [solo], solo esas actividades; con [desdeDia], solo las de ese día o
  /// posteriores.
  Future<List<Actividad>> listar(
    String cuenta,
    String temporada, {
    Set<String>? solo,
    DateTime? desdeDia,
  });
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
    // Sin las cuentas eliminadas: no se convocan y su historial sale como
    // «Antiguo miembro».
    return {
      for (final miembro in equipo)
        if (!miembro.eliminado) miembro.usuarioId: miembro.nombre,
    };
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

  @override
  Future<void> guardarActa(
    String cuenta,
    String temporada,
    String partido,
    int favor,
    int contra,
    Map<String, Linea> lineas,
  ) async {
    _comprobarCuenta(cuenta);
    await _cliente.rpc(
      'guardar_acta',
      params: {
        'p_temporada': temporada,
        'p_partido': partido,
        'p_goles_favor': favor,
        'p_goles_contra': contra,
        'p_estadisticas': [
          for (final MapEntry(:key, :value) in lineas.entries)
            {
              'usuario': key,
              'goles': value.goles,
              'asistencias': value.asistencias,
            },
        ],
      },
    );
    _comprobarCuenta(cuenta);
  }

  @override
  Future<void> votarMvp(
    String cuenta,
    String temporada,
    String partido,
    String votado,
  ) async {
    _comprobarCuenta(cuenta);
    await _cliente.rpc(
      'votar_mvp',
      params: {
        'p_temporada': temporada,
        'p_partido': partido,
        'p_votado': votado,
      },
    );
    _comprobarCuenta(cuenta);
  }

  @override
  Future<Uri> enlaceCalendario(
    String cuenta,
    String temporada, {
    bool renovar = false,
  }) async {
    _comprobarCuenta(cuenta);
    final token = await _cliente.rpc<String>(
      'enlace_calendario',
      params: {'p_temporada': temporada, 'p_renovar': renovar},
    );
    _comprobarCuenta(cuenta);
    return Uri.parse(
      _cliente.rest.url,
    ).replace(path: '/functions/v1/calendario', queryParameters: {'t': token});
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
                  final actividad = cambio.newRecord['ultima_actividad'];
                  // Si falta un aviso entre medias, no se sabe qué cambió.
                  emitir(
                    revision == siguiente - 1 && actividad is String
                        ? EventoAgenda.actividad(actividad)
                        : EventoAgenda.revision,
                  );
                  revision = siguiente;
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
  Future<List<Actividad>> listar(
    String cuenta,
    String temporada, {
    Set<String>? solo,
    DateTime? desdeDia,
  }) async {
    if (solo != null && solo.isEmpty) return [];
    const limite = 100;
    final actividades = <Actividad>[];
    for (var desde = 0; ; desde += limite) {
      _comprobarCuenta(cuenta);
      var consulta = _cliente
          .from('actividades')
          .select(
            'id,autor_id,titulo,fecha,hora_inicio,hora_fin,categoria,pabellon,direccion,hora_convocatoria,notas,notas_equipamiento,lista_convocados,lista_espera,titulares_partido,acta_partido,mvp_partido,mi_voto_mvp,asistencias(usuario_id,asiste)',
          )
          .eq('temporada_id', temporada);
      if (solo != null) consulta = consulta.inFilter('id', [...solo]);
      if (desdeDia != null) {
        final dia = DateTime(desdeDia.year, desdeDia.month, desdeDia.day);
        consulta = consulta.gte(
          'fecha',
          dia.toIso8601String().split('T').first,
        );
      }
      final pagina = await consulta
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
            acta: switch (fila['acta_partido']) {
              final Map acta => Acta.desdeJson(acta),
              _ => null,
            },
            mvp: (fila['mvp_partido'] as List? ?? const []).cast<String>(),
            miVoto: fila['mi_voto_mvp'] as String?,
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
        'El acta se rellena cuando empieza el partido.',
        'Indica un resultado entre 0 y 99.',
        'Estadísticas no válidas.',
        'El acta ya está cerrada.',
        'Solo los convocados tienen estadísticas.',
        'Hay más goles o asistencias que goles a favor.',
        'El partido ya tiene acta: la convocatoria no se puede cambiar.',
        'El partido ya tiene acta: no se puede cambiar su tipo ni su horario.',
        'El partido ya no está disponible.',
        'Este partido aún no tiene acta.',
        'La votación ya está cerrada.',
        'No puedes votarte a ti mismo.',
        'Solo votan los convocados.',
        'Solo se puede votar a un convocado.',
        'La actividad ya no existe.',
        'La fecha de la actividad debe estar dentro de la temporada.',
      }.contains(causa.message)) {
    return ErrorCuenta(causa.message);
  }
  return interpretarErrorTemporada(causa);
}
