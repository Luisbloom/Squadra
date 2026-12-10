import 'dart:math';

import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

export 'package:squadra/temporadas/modelo_temporada.dart'
    show nombreCargoEquipo, nombreRolEquipo;

typedef MiembroEquipo = ({
  String usuarioId,
  String nombre,
  String? fotoRevision,
  String cargo,

  /// portero, cierre, ala o pivot; `null` si aún no la ha elegido.
  String? posicion,
  int? dorsal,

  /// Puesto en el que juega ahora en la pista; `null` si está en el banquillo.
  String? puesto,

  /// Eliminó su cuenta: sigue por la tesorería, pero no se le convoca ni se le
  /// piden cuotas ni gastos nuevos.
  bool eliminado,
});

/// Lo que el jugador lleva de temporada en partidos con acta.
typedef EstadisticasCarta = ({
  int partidos,
  int goles,
  int asistencias,
  int mvps,
  bool mvpUltimo,
});

typedef InvitacionEquipo = ({
  String id,
  String correo,
  String cargo,
  String estado,
  DateTime caducaEl,
});

abstract interface class ServicioEquipo {
  Future<List<MiembroEquipo>> miembros(String cuenta, String temporada);
  Future<List<InvitacionEquipo>> invitaciones(String cuenta, String temporada);

  /// Partidos, goles, asistencias y MVP de cada miembro, para su carta.
  Future<Map<String, EstadisticasCarta>> estadisticas(
    String cuenta,
    String temporada,
  );
  Future<String> crear(
    String cuenta,
    String temporada,
    String correo,
    String cargo,
    String codigo,
  );
  Future<String> aceptar(String cuenta, String codigo);
  Future<void> revocar(String cuenta, String temporada, String invitacion);
  Future<void> cambiarCargo(
    String cuenta,
    String temporada,
    String usuario,
    String cargo,
  );

  /// El responsable pasa el cargo a [usuario] y se queda con el suyo.
  Future<void> cederResponsable(
    String cuenta,
    String temporada,
    String usuario,
  );
  Future<void> cambiarFicha(
    String cuenta,
    String temporada,
    String usuario, {
    String? posicion,
    int? dorsal,
  });

  /// Pone a [jugador] en [puesto] (`null` = al banquillo). Con [por], [por]
  /// deja ese puesto y pasa al sitio que tenía [jugador]: un cambio.
  Future<void> cambiarAlineacion(
    String cuenta,
    String temporada,
    String jugador,
    String? puesto, {
    String? por,
    String? partido,
  });

  /// Rellena los puestos libres con suplentes de esa posición. Devuelve cuántos.
  Future<int> completarAlineacion(
    String cuenta,
    String temporada, {
    String? partido,
  });
}

// Sin 0/O, 1/I/L: se dictan y se copian a mano sin confusiones. 31^8 ≈ 39
// bits, de sobra porque la invitación además va atada al correo invitado.
const _letrasCodigo = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
final _uuid = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
  caseSensitive: false,
);
final _corto = RegExp('^[$_letrasCodigo]{8}\$');

/// El código en su forma canónica (`K7QM2XPA`) a partir de lo que se escriba
/// o se pegue: minúsculas, guiones, espacios o el enlace entero. Los códigos
/// antiguos (UUID) siguen valiendo. Null si no es un código.
String? leerCodigoInvitacion(String texto) {
  var t = texto.trim();
  final enlace = RegExp(r'unirse/([^/?#\s]+)').firstMatch(t);
  if (enlace != null) t = Uri.decodeComponent(enlace.group(1)!);
  if (_uuid.hasMatch(t)) return t.toLowerCase();
  final limpio = t.toUpperCase().replaceAll(RegExp(r'[\s-]'), '');
  return _corto.hasMatch(limpio) ? limpio : null;
}

bool esCodigoInvitacion(String texto) => leerCodigoInvitacion(texto) != null;

String nuevoCodigoInvitacion() {
  final azar = Random.secure();
  return String.fromCharCodes([
    for (var i = 0; i < 8; i++)
      _letrasCodigo.codeUnitAt(azar.nextInt(_letrasCodigo.length)),
  ]);
}

/// `K7QM2XPA` → `K7QM-2XPA`, para leerlo de un vistazo.
String mostrarCodigoInvitacion(String codigo) => codigo.length == 8
    ? '${codigo.substring(0, 4)}-${codigo.substring(4)}'
    : codigo;

/// Enlace que lleva el QR: abre Squadra con «Unirse con código» relleno.
String enlaceInvitacion(String codigo) =>
    'https://squadra.lmpablos.com/#/unirse/${mostrarCodigoInvitacion(codigo)}';

class EquipoSupabase implements ServicioEquipo {
  EquipoSupabase({SupabaseClient? cliente})
    : _cliente = cliente ?? Supabase.instance.client;

  final SupabaseClient _cliente;

  void _comprobarCuenta(String cuenta) {
    if (_cliente.auth.currentUser?.id != cuenta) throw const SesionCaducada();
  }

  Future<List<PostgrestMap>> _listar(
    String cuenta,
    PostgrestTransformBuilder<PostgrestList> consulta,
  ) async {
    const limite = 100;
    final filas = <PostgrestMap>[];
    for (var desde = 0; ; desde += limite) {
      _comprobarCuenta(cuenta);
      final pagina = await consulta.range(desde, desde + limite - 1);
      _comprobarCuenta(cuenta);
      filas.addAll(pagina);
      if (pagina.length < limite) return filas;
    }
  }

  @override
  Future<List<MiembroEquipo>> miembros(String cuenta, String temporada) async {
    final filas = await _listar(
      cuenta,
      _cliente
          .from('miembros')
          .select(
            'usuario_id,cargo,posicion,dorsal,puesto,'
            'perfiles!inner(nombre_visible,foto_revision,eliminado_el)',
          )
          .eq('temporada_id', temporada)
          .order('incorporado_el', ascending: true)
          .order('usuario_id', ascending: true),
    );
    return [
      for (final fila in filas)
        (
          usuarioId: fila['usuario_id'] as String,
          nombre: fila['perfiles']['nombre_visible'] as String,
          fotoRevision: fila['perfiles']['foto_revision'] as String?,
          cargo: fila['cargo'] as String,
          posicion: fila['posicion'] as String?,
          dorsal: fila['dorsal'] as int?,
          puesto: fila['puesto'] as String?,
          eliminado: fila['perfiles']['eliminado_el'] != null,
        ),
    ];
  }

  @override
  Future<Map<String, EstadisticasCarta>> estadisticas(
    String cuenta,
    String temporada,
  ) async {
    final filas = await _listar(
      cuenta,
      _cliente.rpc<PostgrestList>(
        'estadisticas_carta',
        params: {'p_temporada': temporada},
      ),
    );
    return {
      for (final fila in filas)
        fila['usuario_id'] as String: (
          partidos: fila['partidos'] as int,
          goles: fila['goles'] as int,
          asistencias: fila['asistencias'] as int,
          mvps: fila['mvps'] as int,
          mvpUltimo: fila['mvp_ultimo'] as bool,
        ),
    };
  }

  @override
  Future<List<InvitacionEquipo>> invitaciones(
    String cuenta,
    String temporada,
  ) async {
    final filas = await _listar(
      cuenta,
      _cliente
          .from('estado_invitaciones')
          .select('id,correo,cargo,estado,caduca_el')
          .eq('temporada_id', temporada)
          .order('creada_el', ascending: false)
          .order('id', ascending: true),
    );
    return [
      for (final fila in filas)
        (
          id: fila['id'] as String,
          correo: fila['correo'] as String,
          cargo: fila['cargo'] as String,
          estado: fila['estado'] as String,
          caducaEl: DateTime.parse(fila['caduca_el'] as String).toLocal(),
        ),
    ];
  }

  Future<T> _rpc<T>(
    String cuenta,
    String nombre,
    Map<String, dynamic> datos,
  ) async {
    _comprobarCuenta(cuenta);
    final resultado = await _cliente.rpc<T>(nombre, params: datos);
    _comprobarCuenta(cuenta);
    return resultado;
  }

  @override
  Future<String> crear(
    String cuenta,
    String temporada,
    String correo,
    String cargo,
    String codigo,
  ) => _rpc<String>(cuenta, 'crear_invitacion', {
    'p_temporada': temporada,
    'p_correo': correo.trim().toLowerCase(),
    'p_cargo': cargo,
    'p_codigo': codigo,
  });

  @override
  Future<String> aceptar(String cuenta, String codigo) => _rpc<String>(
    cuenta,
    'aceptar_invitacion',
    {'p_codigo': leerCodigoInvitacion(codigo) ?? codigo.trim()},
  );

  @override
  Future<void> revocar(String cuenta, String temporada, String invitacion) =>
      _rpc<void>(cuenta, 'revocar_invitacion', {
        'p_temporada': temporada,
        'p_invitacion': invitacion,
      });

  @override
  Future<void> cambiarCargo(
    String cuenta,
    String temporada,
    String usuario,
    String cargo,
  ) => _rpc<void>(cuenta, 'cambiar_cargo', {
    'p_temporada': temporada,
    'p_usuario': usuario,
    'p_cargo': cargo,
  });

  @override
  Future<void> cederResponsable(
    String cuenta,
    String temporada,
    String usuario,
  ) => _rpc<void>(cuenta, 'ceder_responsable', {
    'p_temporada': temporada,
    'p_usuario': usuario,
  });

  @override
  Future<void> cambiarFicha(
    String cuenta,
    String temporada,
    String usuario, {
    String? posicion,
    int? dorsal,
  }) => _rpc<void>(cuenta, 'cambiar_ficha', {
    'p_temporada': temporada,
    'p_usuario': usuario,
    'p_posicion': posicion,
    'p_dorsal': dorsal,
  });

  @override
  Future<void> cambiarAlineacion(
    String cuenta,
    String temporada,
    String jugador,
    String? puesto, {
    String? por,
    String? partido,
  }) async {
    await _rpc<void>(
      cuenta,
      partido == null ? 'cambiar_alineacion' : 'alinear_partido',
      {
        'p_partido': ?partido,
        'p_temporada': temporada,
        'p_jugador': jugador,
        'p_puesto': puesto,
        'p_por': por,
      },
    );
  }

  @override
  Future<int> completarAlineacion(
    String cuenta,
    String temporada, {
    String? partido,
  }) => _rpc<int>(
    cuenta,
    partido == null ? 'completar_alineacion' : 'alinear_partido',
    {
      'p_temporada': temporada,
      if (partido != null) ...{'p_partido': partido, 'p_completar': true},
    },
  );
}

ErrorCuenta interpretarErrorEquipo(Object causa) {
  if (causa is PostgrestException &&
      const {
        'Inicia sesión con un correo confirmado.',
        'Código de invitación desconocido.',
        'La invitación pertenece a otra cuenta.',
        'La invitación está revocada.',
        'La invitación ya está usada.',
        'La invitación ha caducado.',
        'La invitación ya no está pendiente.',
        'Ya existe una invitación pendiente para ese correo.',
        'Has enviado demasiadas invitaciones hoy. Inténtalo mañana.',
        'Esta cuenta ya pertenece al equipo.',
        'Selecciona entrenador, capitán o jugador.',
        'Selecciona otro miembro de la temporada.',
        'Elige portero, cierre, ala o pívot.',
        'El dorsal va del 1 al 99.',
        'Ese dorsal ya lo lleva otro miembro.',
        'El cuerpo técnico no juega en la pista.',
        'Ese jugador ya no está en ese puesto.',
        'Ese puesto ya está ocupado.',
        'El partido ya no está disponible.',
        'El jugador ya no está disponible para este partido.',
      }.contains(causa.message)) {
    return ErrorCuenta(causa.message);
  }
  return interpretarErrorTemporada(causa);
}
