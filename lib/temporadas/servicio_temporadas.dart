import 'dart:convert';
import 'dart:typed_data';

import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract interface class ServicioTemporadas {
  Future<void> guardarEscudo(String usuarioId, String id, Uint8List imagen);
  Future<List<Temporada>> listar(String usuarioId);
  Future<Temporada> leer(String usuarioId, String id);

  /// [id] lo genera la app una vez por formulario: reintentar con el mismo
  /// no crea otra temporada.
  Future<String> crear(String usuarioId, DatosTemporada datos, {String? id});
  Future<void> editar(String usuarioId, String id, DatosTemporada datos);
  Future<void> archivar(String usuarioId, String id, bool archivada);
}

class TemporadasSupabase implements ServicioTemporadas {
  TemporadasSupabase({SupabaseClient? cliente})
    : _cliente = cliente ?? Supabase.instance.client;

  final SupabaseClient _cliente;

  void _comprobarCuenta(String usuarioId) {
    if (_cliente.auth.currentSession?.user.id != usuarioId) {
      throw const SesionCaducada();
    }
  }

  PostgrestFilterBuilder<PostgrestList> _consulta(String usuarioId) {
    _comprobarCuenta(usuarioId);
    return _cliente
        .from('temporadas')
        .select(
          'id,nombre,nombre_equipo,sede,fecha_inicio,fecha_fin,descripcion,'
          'archivada_el,escudo,miembros!inner(cargo)',
        )
        .eq('miembros.usuario_id', usuarioId);
  }

  Temporada _deFila(PostgrestMap fila) => Temporada(
    id: fila['id'] as String,
    datos: DatosTemporada(
      nombre: fila['nombre'] as String,
      equipo: fila['nombre_equipo'] as String,
      sede: fila['sede'] as String,
      inicio: DateTime.parse(fila['fecha_inicio'] as String),
      fin: DateTime.parse(fila['fecha_fin'] as String),
      descripcion: fila['descripcion'] as String?,
    ),
    escudo: fila['escudo'] == null
        ? null
        : base64Decode(fila['escudo'] as String),
    cargo: (fila['miembros'] as List).single['cargo'] as String,
    archivada: fila['archivada_el'] != null,
  );

  @override
  Future<List<Temporada>> listar(String usuarioId) async {
    const tamanoPagina = 200;
    final temporadas = <Temporada>[];
    for (var desde = 0; ; desde += tamanoPagina) {
      final filas = await _consulta(usuarioId)
          .order('fecha_inicio', ascending: true)
          .order('id', ascending: true)
          .range(desde, desde + tamanoPagina - 1);
      _comprobarCuenta(usuarioId);
      temporadas.addAll(filas.map(_deFila));
      if (filas.length < tamanoPagina) return temporadas;
    }
  }

  @override
  Future<Temporada> leer(String usuarioId, String id) async {
    final fila = await _consulta(usuarioId).eq('id', id).maybeSingle();
    _comprobarCuenta(usuarioId);
    if (fila == null) {
      throw const ErrorCuenta(
        'Esta temporada ya no está disponible para tu cuenta.',
      );
    }
    return _deFila(fila);
  }

  @override
  Future<void> guardarEscudo(
    String usuarioId,
    String id,
    Uint8List imagen,
  ) async {
    _comprobarCuenta(usuarioId);
    await _cliente.rpc(
      'guardar_escudo',
      params: {'p_temporada': id, 'p_imagen': base64Encode(imagen)},
    );
  }

  Map<String, dynamic> _parametros(DatosTemporada datos) => {
    'p_nombre': datos.nombre,
    'p_nombre_equipo': datos.equipo,
    'p_sede': datos.sede,
    // PostgreSQL recibe días del calendario de la sede, sin conversión a UTC.
    'p_fecha_inicio': datos.inicio.toIso8601String().split('T').first,
    'p_fecha_fin': datos.fin.toIso8601String().split('T').first,
    'p_descripcion': datos.descripcion,
  };

  @override
  Future<String> crear(
    String usuarioId,
    DatosTemporada datos, {
    String? id,
  }) async {
    _comprobarCuenta(usuarioId);
    return await _cliente.rpc<String>(
      'crear_temporada',
      params: {..._parametros(datos), 'p_id': ?id},
    );
  }

  @override
  Future<void> editar(String usuarioId, String id, DatosTemporada datos) async {
    _comprobarCuenta(usuarioId);
    await _cliente.rpc(
      'editar_temporada',
      params: {'p_temporada': id, ..._parametros(datos)},
    );
  }

  @override
  Future<void> archivar(String usuarioId, String id, bool archivada) async {
    _comprobarCuenta(usuarioId);
    await _cliente.rpc(
      'archivar_temporada',
      params: {'p_temporada': id, 'p_archivar': archivada},
    );
  }
}

class TemporadaSoloLectura extends ErrorCuenta {
  const TemporadaSoloLectura(super.mensaje);
}

ErrorCuenta interpretarErrorTemporada(Object causa) {
  if (causa is PostgrestException) {
    if (causa.message == 'Inicia sesión.') return const SesionCaducada();
    if (const {
      'No perteneces a esta temporada.',
      'No tienes permiso para esta operación.',
      'La temporada está archivada.',
    }.contains(causa.message)) {
      return TemporadaSoloLectura(causa.message);
    }
    if (const {
      'Hay actividades fuera de las nuevas fechas de la temporada.',
      'Has creado demasiadas temporadas hoy. Inténtalo mañana.',
      'Temporada no válida.',
    }.contains(causa.message)) {
      return ErrorCuenta(causa.message);
    }
  }
  return interpretarErrorCuenta(causa);
}
