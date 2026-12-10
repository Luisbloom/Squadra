import 'package:supabase_flutter/supabase_flutter.dart';

typedef TemporadaAdmin = ({
  String id,
  String nombre,
  String equipo,
  bool archivada,
  String? responsable,
  int miembros,
});

typedef UsuarioAdmin = ({
  String id,
  String nombre,
  String correo,
  DateTime alta,
  DateTime? ultimoAcceso,
  int temporadas,
  bool superadmin,
});

typedef MiembroAdmin = ({String id, String nombre, String cargo});

/// Panel del super admin. La base de datos rechaza cada llamada si la cuenta
/// no está en `privado.superadmins`: la app solo decide si enseña el botón.
abstract interface class ServicioAdmin {
  Future<bool> soySuperadmin();

  /// JSON de `admin_estadisticas`: totales, series de 12 meses
  /// (`[{mes, valor}]`) y repartos (`{clave: valor}`).
  Future<Map<String, dynamic>> estadisticas();
  Future<List<TemporadaAdmin>> temporadas();
  Future<List<UsuarioAdmin>> usuarios();
  Future<List<MiembroAdmin>> miembros(String temporada);
  Future<void> archivar(String temporada, bool archivar);
  Future<void> cambiarResponsable(String temporada, String usuario);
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

  @override
  Future<bool> soySuperadmin() async =>
      await _cliente.rpc<bool>('soy_superadmin');

  @override
  Future<Map<String, dynamic>> estadisticas() async =>
      Map<String, dynamic>.from(
        await _cliente.rpc('admin_estadisticas') as Map,
      );

  @override
  Future<List<TemporadaAdmin>> temporadas() async => [
    for (final f in await _filas('admin_temporadas'))
      (
        id: f['id'] as String,
        nombre: f['nombre'] as String,
        equipo: f['nombre_equipo'] as String,
        archivada: f['archivada'] as bool,
        responsable: f['responsable'] as String?,
        miembros: f['miembros'] as int,
      ),
  ];

  @override
  Future<List<UsuarioAdmin>> usuarios() async => [
    for (final f in await _filas('admin_usuarios'))
      (
        id: f['id'] as String,
        nombre: f['nombre'] as String,
        correo: f['correo'] as String? ?? '',
        alta: DateTime.parse(f['alta'] as String),
        ultimoAcceso: f['ultimo_acceso'] == null
            ? null
            : DateTime.parse(f['ultimo_acceso'] as String),
        temporadas: f['temporadas'] as int,
        superadmin: f['superadmin'] as bool,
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
}
