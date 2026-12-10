import 'package:supabase_flutter/supabase_flutter.dart';

typedef TemporadaAdmin = ({
  String id,
  String nombre,
  String equipo,
  DateTime inicio,
  DateTime fin,
  bool archivada,
  String? responsable,
  int miembros,
  int actividades,
  int cobrado,
  int gastos,
});

typedef UsuarioAdmin = ({
  String id,
  String nombre,
  String correo,
  DateTime alta,
  DateTime? ultimoAcceso,
  int temporadas,
  bool superadmin,
  bool bloqueado,
  bool eliminado,
});

typedef PagoAdmin = ({
  String id,
  DateTime fecha,
  String temporada,
  String pagador,
  String concepto,
  int importe,
  String metodo,
  String estado,
});

typedef AccionAdmin = ({
  DateTime fecha,
  String admin,
  String accion,
  String? objetivo,
  String? detalle,
});

typedef MiembroAdmin = ({String id, String nombre, String cargo});

/// Panel del super admin. La base de datos rechaza cada llamada si la cuenta
/// no está en `privado.superadmins`: la app solo decide si enseña el botón.
abstract interface class ServicioAdmin {
  Future<bool> soySuperadmin();

  /// JSON de `admin_estadisticas`: totales, `mes` y `mes_anterior`, series de
  /// 12 meses (`[{mes, valor}]`), repartos (`{clave: valor}`) y `proximas`.
  Future<Map<String, dynamic>> estadisticas();

  /// JSON de `admin_sistema`: tareas programadas, colas y almacenamiento.
  Future<Map<String, dynamic>> sistema();
  Future<List<TemporadaAdmin>> temporadas();
  Future<List<UsuarioAdmin>> usuarios();
  Future<List<PagoAdmin>> pagos();
  Future<List<AccionAdmin>> registro();
  Future<List<MiembroAdmin>> miembros(String temporada);
  Future<void> archivar(String temporada, bool archivar);
  Future<void> cambiarResponsable(String temporada, String usuario);
  Future<void> bloquear(String usuario, bool bloquear);
}

class AdminSupabase implements ServicioAdmin {
  AdminSupabase({SupabaseClient? cliente})
    : _cliente = cliente ?? Supabase.instance.client;

  final SupabaseClient _cliente;

  Future<List<Map<String, dynamic>>> _filas(
    String funcion, [
    Map<String, dynamic>? params,
  ]) async => List<Map<String, dynamic>>.from(
    await _cliente.rpc(funcion, params: params) as List,
  );

  static DateTime? _fecha(Object? v) =>
      v == null ? null : DateTime.parse(v as String);

  @override
  Future<bool> soySuperadmin() async =>
      await _cliente.rpc<bool>('soy_superadmin');

  @override
  Future<Map<String, dynamic>> estadisticas() async =>
      Map<String, dynamic>.from(
        await _cliente.rpc('admin_estadisticas') as Map,
      );

  @override
  Future<Map<String, dynamic>> sistema() async =>
      Map<String, dynamic>.from(await _cliente.rpc('admin_sistema') as Map);

  @override
  Future<List<TemporadaAdmin>> temporadas() async => [
    for (final f in await _filas('admin_temporadas'))
      (
        id: f['id'] as String,
        nombre: f['nombre'] as String,
        equipo: f['nombre_equipo'] as String,
        inicio: _fecha(f['fecha_inicio'])!,
        fin: _fecha(f['fecha_fin'])!,
        archivada: f['archivada'] as bool,
        responsable: f['responsable'] as String?,
        miembros: f['miembros'] as int,
        actividades: f['actividades'] as int,
        cobrado: f['cobrado'] as int,
        gastos: f['gastos'] as int,
      ),
  ];

  @override
  Future<List<UsuarioAdmin>> usuarios() async => [
    for (final f in await _filas('admin_usuarios'))
      (
        id: f['id'] as String,
        nombre: f['nombre'] as String,
        correo: f['correo'] as String? ?? '',
        alta: _fecha(f['alta'])!,
        ultimoAcceso: _fecha(f['ultimo_acceso']),
        temporadas: f['temporadas'] as int,
        superadmin: f['superadmin'] as bool,
        bloqueado: f['bloqueado'] as bool,
        eliminado: f['eliminado'] as bool,
      ),
  ];

  @override
  Future<List<PagoAdmin>> pagos() async => [
    for (final f in await _filas('admin_pagos'))
      (
        id: f['id'] as String,
        fecha: _fecha(f['fecha'])!,
        temporada: f['temporada'] as String,
        pagador: f['pagador'] as String,
        concepto: f['concepto'] as String,
        importe: f['importe'] as int,
        metodo: f['metodo'] as String,
        estado: f['estado'] as String,
      ),
  ];

  @override
  Future<List<AccionAdmin>> registro() async => [
    for (final f in await _filas('admin_registro'))
      (
        fecha: _fecha(f['fecha'])!,
        admin: f['admin'] as String,
        accion: f['accion'] as String,
        objetivo: f['objetivo'] as String?,
        detalle: f['detalle'] as String?,
      ),
  ];

  @override
  Future<List<MiembroAdmin>> miembros(String temporada) async => [
    for (final f in await _filas('admin_miembros', {'p_temporada': temporada}))
      (
        id: f['usuario_id'] as String,
        nombre: f['nombre'] as String,
        cargo: f['cargo'] as String,
      ),
  ];

  @override
  Future<void> archivar(String temporada, bool archivar) => _cliente.rpc(
    'admin_archivar_temporada',
    params: {'p_temporada': temporada, 'p_archivar': archivar},
  );

  @override
  Future<void> cambiarResponsable(String temporada, String usuario) =>
      _cliente.rpc(
        'admin_cambiar_responsable',
        params: {'p_temporada': temporada, 'p_usuario': usuario},
      );

  @override
  Future<void> bloquear(String usuario, bool bloquear) => _cliente.rpc(
    'admin_bloquear_usuario',
    params: {'p_usuario': usuario, 'p_bloquear': bloquear},
  );
}
