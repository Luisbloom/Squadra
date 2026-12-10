import 'package:supabase_flutter/supabase_flutter.dart';

typedef TemporadaAdmin = ({
  String id,
  String nombre,
  String equipo,
  String sede,
  String? descripcion,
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

/// Paso de la verificación en dos pasos para entrar al panel.
sealed class EstadoVerificacion {
  const EstadoVerificacion();
}

/// La sesión ya está verificada con el código.
class Verificada extends EstadoVerificacion {
  const Verificada();
}

/// Tiene la app de verificación dada de alta: falta el código.
class FaltaCodigo extends EstadoVerificacion {
  const FaltaCodigo(this.factor);
  final String factor;
}

/// Aún no tiene app de verificación.
class SinVerificacion extends EstadoVerificacion {
  const SinVerificacion();
}

/// Alta de la app de verificación: el QR lleva [enlace]; [clave] es lo mismo
/// para escribirlo a mano.
typedef AltaVerificacion = ({String factor, String enlace, String clave});

typedef MiembroAdmin = ({String id, String nombre, String cargo});

typedef ActividadAdmin = ({
  String id,
  String temporadaId,
  String temporada,
  DateTime fecha,
  String hora,
  String titulo,
  String categoria,
  String? autor,
  bool conActa,
});

/// Panel del administrador. La base de datos rechaza cada llamada si la cuenta
/// no está en `privado.superadmins`: la app solo decide si enseña el botón.
abstract interface class ServicioAdmin {
  Future<bool> soySuperadmin();
  String? get sesionPanel;
  Stream<String?> get cambiosSesionPanel;
  Future<int> vigenciaPanel();
  Future<void> registrarEntrada();
  Future<String> factorPanel();

  /// El código por correo como método de verificación en dos pasos.
  Future<bool> correoActivo();
  Future<void> usarCorreo(bool activar);

  /// Las funciones del panel exigen una sesión verificada con el código de
  /// una app como Google Authenticator o Duo Mobile.
  Future<EstadoVerificacion> estadoVerificacion();
  Future<AltaVerificacion> altaVerificacion();
  Future<void> verificar(String factor, String codigo);

  /// Quita la app de verificación de la cuenta (Auth exige el código antes).
  Future<void> desactivarVerificacion();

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
  Future<void> renombrar(String usuario, String nombre);
  Future<void> darSuperadmin(String usuario, bool dar);
  Future<void> cerrarSesiones(String usuario);

  /// Borra la cuenta, sus archivos y lo que solo era suyo; lo compartido se
  /// anonimiza (igual que «Eliminar mi cuenta»).
  Future<void> eliminarUsuario(String usuario);
  Future<void> editarTemporada(
    String temporada, {
    required String nombre,
    required String equipo,
    required String sede,
    required DateTime inicio,
    required DateTime fin,
    String? descripcion,
  });

  /// Borra la temporada entera con sus documentos. Se niega si tiene pagos
  /// con recibo.
  Future<void> eliminarTemporada(String temporada);
  Future<void> cambiarCargo(String temporada, String usuario, String cargo);
  Future<void> quitarMiembro(String temporada, String usuario);
  Future<List<ActividadAdmin>> actividades();
  Future<void> eliminarActividad(String temporada, String actividad);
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
  String? get sesionPanel {
    final sesion = _cliente.auth.currentSession;
    if (sesion == null) return null;
    final id = decodeJwt(sesion.accessToken).payload.claims['session_id'];
    return id is String && id.isNotEmpty ? '${sesion.user.id}/$id' : null;
  }

  @override
  Stream<String?> get cambiosSesionPanel =>
      _cliente.auth.onAuthStateChange.map((_) => sesionPanel).distinct();

  @override
  Future<int> vigenciaPanel() => _cliente.rpc<int>('admin_vigencia');

  @override
  Future<bool> correoActivo() async {
    final estado = await _cliente.rpc<Map<String, dynamic>?>(
      'estado_segundo_paso',
    );
    return estado?['correo'] == true;
  }

  @override
  Future<void> usarCorreo(bool activar) =>
      _cliente.rpc('usar_verificacion_correo', params: {'p_activar': activar});

  @override
  Future<void> registrarEntrada() => _cliente.rpc('admin_registrar_entrada');

  @override
  Future<String> factorPanel() async {
    final factores = await _cliente.auth.mfa.listFactors();
    if (factores.totp.isEmpty) {
      throw const ErrorAdmin(
        'Vuelve a entrar al panel para verificar tu cuenta.',
      );
    }
    return factores.totp.first.id;
  }

  @override
  Future<EstadoVerificacion> estadoVerificacion() async {
    final mfa = _cliente.auth.mfa;
    if (mfa.getAuthenticatorAssuranceLevel().currentLevel ==
        AuthenticatorAssuranceLevels.aal2) {
      return const Verificada();
    }
    final factores = await mfa.listFactors();
    return factores.totp.isEmpty
        ? const SinVerificacion()
        : FaltaCodigo(factores.totp.first.id);
  }

  @override
  Future<AltaVerificacion> altaVerificacion() async {
    final mfa = _cliente.auth.mfa;
    // Un alta a medias (QR sin confirmar) bloquearía la siguiente.
    for (final f in (await mfa.listFactors()).all) {
      if (f.status == FactorStatus.unverified) await mfa.unenroll(f.id);
    }
    final alta = await mfa.enroll(
      issuer: 'Squadra',
      friendlyName: 'App de verificación',
    );
    return (factor: alta.id, enlace: alta.totp!.uri, clave: alta.totp!.secret);
  }

  @override
  Future<void> desactivarVerificacion() async {
    final mfa = _cliente.auth.mfa;
    for (final f in (await mfa.listFactors()).all) {
      await mfa.unenroll(f.id);
    }
  }

  @override
  Future<void> verificar(String factor, String codigo) async {
    try {
      await _cliente.auth.mfa.challengeAndVerify(
        factorId: factor,
        code: codigo,
      );
    } on AuthException catch (error) {
      if (error.statusCode == '429') {
        throw const ErrorAdmin(
          'Demasiados intentos. Espera antes de probar de nuevo.',
        );
      }
      throw const ErrorAdmin(
        'Código incorrecto o caducado. Prueba con el siguiente.',
      );
    }
  }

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
        sede: f['sede'] as String,
        descripcion: f['descripcion'] as String?,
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

  @override
  Future<void> renombrar(String usuario, String nombre) => _cliente.rpc(
    'admin_renombrar_usuario',
    params: {'p_usuario': usuario, 'p_nombre': nombre},
  );

  @override
  Future<void> darSuperadmin(String usuario, bool dar) => _cliente.rpc(
    'admin_dar_superadmin',
    params: {'p_usuario': usuario, 'p_dar': dar},
  );

  @override
  Future<void> cerrarSesiones(String usuario) =>
      _cliente.rpc('admin_cerrar_sesiones', params: {'p_usuario': usuario});

  /// Los borrados con archivos van por la Edge Function «admin».
  Future<void> _borrar(String accion, String id) async {
    try {
      await _cliente.functions.invoke(
        'admin',
        body: {'accion': accion, 'id': id},
      );
    } on FunctionException catch (e) {
      final detalle = e.details;
      if (e.status == 403 &&
          detalle is Map &&
          detalle['codigo'] == 'verificacion_admin_caducada') {
        throw const CodigoAdminCaducado();
      }
      throw ErrorAdmin(
        detalle is Map && detalle['error'] is String
            ? detalle['error'] as String
            : 'No se pudo completar. Vuelve a intentarlo.',
      );
    }
  }

  @override
  Future<void> eliminarUsuario(String usuario) =>
      _borrar('eliminar_usuario', usuario);

  @override
  Future<void> eliminarTemporada(String temporada) =>
      _borrar('eliminar_temporada', temporada);

  static String _dia(DateTime d) => d.toIso8601String().split('T').first;

  @override
  Future<void> editarTemporada(
    String temporada, {
    required String nombre,
    required String equipo,
    required String sede,
    required DateTime inicio,
    required DateTime fin,
    String? descripcion,
  }) => _cliente.rpc(
    'admin_editar_temporada',
    params: {
      'p_temporada': temporada,
      'p_nombre': nombre,
      'p_nombre_equipo': equipo,
      'p_sede': sede,
      'p_fecha_inicio': _dia(inicio),
      'p_fecha_fin': _dia(fin),
      'p_descripcion': descripcion ?? '',
    },
  );

  @override
  Future<void> cambiarCargo(String temporada, String usuario, String cargo) =>
      _cliente.rpc(
        'admin_cambiar_cargo',
        params: {
          'p_temporada': temporada,
          'p_usuario': usuario,
          'p_cargo': cargo,
        },
      );

  @override
  Future<void> quitarMiembro(String temporada, String usuario) => _cliente.rpc(
    'admin_quitar_miembro',
    params: {'p_temporada': temporada, 'p_usuario': usuario},
  );

  @override
  Future<List<ActividadAdmin>> actividades() async => [
    for (final f in await _filas('admin_actividades'))
      (
        id: f['id'] as String,
        temporadaId: f['temporada_id'] as String,
        temporada: f['temporada'] as String,
        fecha: _fecha(f['fecha'])!,
        hora: f['hora'] as String,
        titulo: f['titulo'] as String,
        categoria: f['categoria'] as String,
        autor: f['autor'] as String?,
        conActa: f['con_acta'] as bool,
      ),
  ];

  @override
  Future<void> eliminarActividad(String temporada, String actividad) =>
      _cliente.rpc(
        'admin_eliminar_actividad',
        params: {'p_temporada': temporada, 'p_id': actividad},
      );
}

/// Error con el mensaje que da el servidor, listo para enseñar.
class ErrorAdmin implements Exception {
  const ErrorAdmin(this.mensaje);
  final String mensaje;
  @override
  String toString() => mensaje;
}

class CodigoAdminCaducado extends ErrorAdmin {
  const CodigoAdminCaducado() : super(aviso);
  static const aviso = 'Confirma de nuevo el código de tu app de verificación.';

  static bool reconoce(Object error) =>
      error is CodigoAdminCaducado ||
      error is PostgrestException &&
          error.code == '42501' &&
          error.message == aviso;
}
