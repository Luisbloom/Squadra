import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:squadra/comun/paginas.dart';
import 'package:squadra/comun/identificador.dart';
import 'package:squadra/balance/balance.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/gastos/gasto.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum EventoTesoreria { conectada, desconectada, revision }

abstract interface class ServicioGastos {
  Future<List<Gasto>> listar(String cuenta, String temporada);

  Future<void> guardar(String cuenta, String temporada, Gasto gasto);

  Future<void> rectificar(
    String cuenta,
    String temporada,
    Gasto gasto,
    String operacion,
  );
  Future<List<RectificacionGasto>> historial(
    String cuenta,
    String temporada,
    String gasto,
  );

  /// Los pagos que [cuenta] puede ver, del más antiguo al más reciente: todos
  /// los de entre compañeros y, de los pagos a la caja, los suyos (el
  /// responsable, todos).
  Future<List<Pago>> pagos(String cuenta, String temporada);

  /// Cuotas con los cargos visibles para [cuenta], de la más reciente a la
  /// más antigua. Las que no tienen ningún cargo visible no se devuelven.
  Future<List<Cuota>> cuotas(String cuenta, String temporada);

  /// Solo el responsable. [importes] va en el mismo orden que [usuarios].
  Future<void> crearCuota(
    String cuenta,
    String temporada, {
    required String id,
    required String concepto,
    required List<String> usuarios,
    required List<int> importes,
    DateTime? fechaLimite,
  });

  Future<void> eliminarCuota(String cuenta, String temporada, String id);

  /// Abre el pago con tarjeta (Stripe, modo prueba) del cargo de [cuenta] en
  /// [cuota] y devuelve la dirección de la página de pago. El importe lo pone
  /// el servidor; el pago cuenta cuando Stripe confirma el cobro.
  Future<Uri> pagarConTarjeta(
    String cuenta,
    String temporada, {
    required String id,
    required String cuota,
    required int importeEsperado,
  });

  /// El recibo en PDF de un pago confirmado de [cuenta] a la caja. Solo lo
  /// puede pedir quien pagó.
  Future<Uint8List> recibo(String cuenta, String pago);

  /// Lo cobrado por la caja, lo gastado con ella y lo que falta por cobrar.
  Future<EstadoCaja> caja(String cuenta, String temporada);

  /// Gastos pagados con la caja, del más reciente al más antiguo.
  Future<List<SalidaCaja>> salidas(String cuenta, String temporada);

  /// Saldo de cada miembro según la base de datos (vista `saldos`): gastos,
  /// más lo pagado al equipo por saldo, menos lo que el equipo le devolvió.
  Future<List<SaldoMiembro>> saldos(String cuenta, String temporada);

  /// Solo el responsable: un cobro «Saldo de gastos» con lo que debe cada uno.
  /// Devuelve a cuántos se les pide.
  Future<int> cobrarSaldos(String cuenta, String temporada, String id);

  /// Solo el responsable: devuelve desde la caja a quien le deben. Cuenta
  /// cuando [usuario] lo confirma.
  Future<void> devolver(
    String cuenta,
    String temporada, {
    required String id,
    required String usuario,
    required int importe,
  });

  /// Quien recibe una devolución dice si le ha llegado.
  Future<void> responderDevolucion(
    String cuenta,
    String temporada,
    String id, {
    required bool recibida,
  });

  /// Solo el responsable, mientras esa persona no lo haya pagado.
  Future<void> editarCargo(
    String cuenta,
    String temporada, {
    required String cuota,
    required String usuario,
    required int importe,
  });

  /// Avisa cuando cambia algo de la tesorería de [temporada] (un gasto, un
  /// pago, una cuota, la caja) en otra sesión o desde Stripe, y al
  /// reconectar. Hay que volver a leer: el aviso no trae datos.
  Stream<EventoTesoreria> cambios(String cuenta, String temporada);
}

class GastosSupabase implements ServicioGastos {
  GastosSupabase({SupabaseClient? cliente})
    : _cliente = cliente ?? Supabase.instance.client;
  final SupabaseClient _cliente;

  void _comprobarCuenta(String cuenta) {
    if (_cliente.auth.currentUser?.id != cuenta) throw const SesionCaducada();
  }

  @override
  Future<List<Gasto>> listar(String cuenta, String temporada) async {
    _comprobarCuenta(cuenta);
    final filas = await leerTodo(
      (desde, hasta) => _cliente
          .from('gastos')
          .select(
            'id,autor_id,pagador_id,concepto,importe_centimos,fecha,categoria,'
            'modalidad,revision,repartos(usuario_id,orden,importe_centimos)',
          )
          .eq('temporada_id', temporada)
          .order('fecha', ascending: false)
          .order('id')
          .range(desde, hasta),
    );
    _comprobarCuenta(cuenta);
    return filas.map(_gasto).toList();
  }

  Gasto _gasto(Map<String, dynamic> fila) => Gasto(
    id: fila['id'] as String,
    autorId: fila['autor_id'] as String,
    pagadorId: fila['pagador_id'] as String,
    concepto: fila['concepto'] as String,
    importe: fila['importe_centimos'] as int,
    fecha: DateTime.parse(fila['fecha'] as String),
    categoria: CategoriaGasto.deClave(fila['categoria'] as String),
    personalizado: fila['modalidad'] == 'personalizado',
    revision: fila['revision'] as int,
    partes: [
      for (final parte
          in (fila['repartos'] as List).cast<Map>().toList()
            ..sort((a, b) => (a['orden'] as int).compareTo(b['orden'] as int)))
        (
          usuarioId: parte['usuario_id'] as String,
          importe: parte['importe_centimos'] as int,
        ),
    ],
  );

  @override
  Future<List<RectificacionGasto>> historial(
    String cuenta,
    String temporada,
    String gasto,
  ) async {
    _comprobarCuenta(cuenta);
    final filas = await _cliente
        .from('rectificaciones_gasto')
        .select('actor,fecha,anterior')
        .eq('temporada_id', temporada)
        .eq('gasto_id', gasto)
        .order('revision', ascending: false);
    _comprobarCuenta(cuenta);
    return [
      for (final fila in filas)
        (
          actor: fila['actor'] as String,
          fecha: DateTime.parse(fila['fecha'] as String).toLocal(),
          anterior: _gasto(fila['anterior'] as Map<String, dynamic>),
        ),
    ];
  }

  @override
  Future<void> guardar(String cuenta, String temporada, Gasto gasto) async {
    _comprobarCuenta(cuenta);
    await _cliente.rpc(
      'guardar_gasto',
      params: {..._datos(temporada, gasto), 'p_editar': false},
    );
  }

  @override
  Future<void> rectificar(
    String cuenta,
    String temporada,
    Gasto gasto,
    String operacion,
  ) async {
    _comprobarCuenta(cuenta);
    await _cliente.rpc(
      'rectificar_gasto',
      params: {
        ..._datos(temporada, gasto),
        'p_operacion': operacion,
        'p_revision': gasto.revision,
      },
    );
  }

  Map<String, dynamic> _datos(String temporada, Gasto gasto) => {
    'p_temporada': temporada,
    'p_id': gasto.id,
    'p_concepto': gasto.concepto,
    'p_importe_centimos': gasto.importe,
    'p_fecha': fechaIso(gasto.fecha),
    'p_categoria': gasto.categoria.clave,
    'p_pagador': gasto.pagadorId,
    'p_participantes': [for (final p in gasto.partes) p.usuarioId],
    // A partes iguales reparte la base de datos con la misma regla.
    'p_importes': gasto.personalizado
        ? [for (final p in gasto.partes) p.importe]
        : null,
  };

  @override
  Future<List<Pago>> pagos(String cuenta, String temporada) async {
    _comprobarCuenta(cuenta);
    final filas = await leerTodo(
      (desde, hasta) => _cliente
          .from('pagos')
          .select(
            'id,de_id,a_id,cuota_id,importe_centimos,metodo,estado,'
            'registrado_por,registrado_el',
          )
          .eq('temporada_id', temporada)
          .order('registrado_el')
          .order('id')
          .range(desde, hasta),
    );
    _comprobarCuenta(cuenta);
    return [
      for (final fila in filas)
        (
          id: fila['id'] as String,
          de: fila['de_id'] as String,
          a: fila['a_id'] as String?,
          cuota: fila['cuota_id'] as String?,
          importe: fila['importe_centimos'] as int,
          metodo: MetodoPago.values.byName(fila['metodo'] as String),
          estado: EstadoPago.values.byName(fila['estado'] as String),
          registradoPor: fila['registrado_por'] as String,
          fecha: DateTime.parse(fila['registrado_el'] as String).toLocal(),
        ),
    ];
  }

  @override
  Future<List<Cuota>> cuotas(String cuenta, String temporada) async {
    _comprobarCuenta(cuenta);
    final filas = await leerTodo(
      (desde, hasta) => _cliente
          .from('cuotas')
          .select(
            'id,concepto,creada_el,fecha_limite,de_saldo,'
            'cargos_cuota(usuario_id,importe_centimos)',
          )
          .eq('temporada_id', temporada)
          .order('creada_el', ascending: false)
          .order('id')
          .range(desde, hasta),
    );
    _comprobarCuenta(cuenta);
    return [
      for (final fila in filas)
        if ((fila['cargos_cuota'] as List).isNotEmpty)
          (
            id: fila['id'] as String,
            concepto: fila['concepto'] as String,
            creada: DateTime.parse(fila['creada_el'] as String).toLocal(),
            fechaLimite: fila['fecha_limite'] == null
                ? null
                : DateTime.parse(fila['fecha_limite'] as String),
            cargos: [
              for (final c in (fila['cargos_cuota'] as List).cast<Map>())
                (
                  usuarioId: c['usuario_id'] as String,
                  importe: c['importe_centimos'] as int,
                ),
            ],
            deSaldo: fila['de_saldo'] as bool,
          ),
    ];
  }

  @override
  Future<void> crearCuota(
    String cuenta,
    String temporada, {
    required String id,
    required String concepto,
    required List<String> usuarios,
    required List<int> importes,
    DateTime? fechaLimite,
  }) async {
    _comprobarCuenta(cuenta);
    await _cliente.rpc(
      'crear_cuota',
      params: {
        'p_temporada': temporada,
        'p_id': id,
        'p_concepto': concepto,
        'p_usuarios': usuarios,
        'p_importes': importes,
        'p_fecha_limite': fechaLimite == null ? null : fechaIso(fechaLimite),
      },
    );
  }

  @override
  Future<Uri> pagarConTarjeta(
    String cuenta,
    String temporada, {
    required String id,
    required String cuota,
    required int importeEsperado,
  }) async {
    _comprobarCuenta(cuenta);
    try {
      final respuesta = await _cliente.functions.invoke(
        'pagar-con-tarjeta',
        body: {
          'temporada': temporada,
          'cuota': cuota,
          'pago': id,
          'importe_esperado': importeEsperado,
          // En la web se vuelve a la propia app; en el móvil, a una página
          // del servidor que dice que se puede volver a Squadra.
          // Tras pagar se vuelve a la misma pantalla (p. ej. /temporada/…/tesoreria).
          if (kIsWeb) 'vuelta': Uri.base.toString(),
        },
      );
      return Uri.parse((respuesta.data as Map)['url'] as String);
    } on FunctionException catch (error) {
      final detalle = error.details;
      throw ErrorCuenta(
        detalle is Map && detalle['error'] is String
            ? detalle['error'] as String
            : 'No se ha podido abrir el pago con tarjeta.',
      );
    }
  }

  @override
  Future<Uint8List> recibo(String cuenta, String pago) async {
    _comprobarCuenta(cuenta);
    try {
      final respuesta = await _cliente.functions.invoke(
        'recibo',
        body: {'pago': pago},
      );
      return respuesta.data as Uint8List;
    } on FunctionException catch (error) {
      final detalle = error.details;
      throw ErrorCuenta(
        detalle is Map && detalle['error'] is String
            ? detalle['error'] as String
            : 'No se ha podido descargar el recibo.',
      );
    }
  }

  @override
  Future<void> eliminarCuota(String cuenta, String temporada, String id) async {
    _comprobarCuenta(cuenta);
    await _cliente.rpc(
      'eliminar_cuota',
      params: {'p_temporada': temporada, 'p_id': id},
    );
  }

  @override
  Future<EstadoCaja> caja(String cuenta, String temporada) async {
    _comprobarCuenta(cuenta);
    final filas = await _cliente.rpc(
      'resumen_caja',
      params: {'p_temporada': temporada},
    );
    _comprobarCuenta(cuenta);
    final fila = (filas as List).cast<Map>().single;
    return (
      ingresos: fila['ingresos_centimos'] as int,
      salidas: fila['salidas_centimos'] as int,
      porCobrar: fila['por_cobrar_centimos'] as int,
    );
  }

  @override
  Future<List<SalidaCaja>> salidas(String cuenta, String temporada) async {
    _comprobarCuenta(cuenta);
    final filas = await leerTodo(
      (desde, hasta) => _cliente
          .from('salidas_caja')
          .select(
            'id,concepto,importe_centimos,fecha,categoria,anulada_el,'
            'beneficiario_id,confirmada_el',
          )
          .eq('temporada_id', temporada)
          .order('fecha', ascending: false)
          .order('creada_el', ascending: false)
          .order('id')
          .range(desde, hasta),
    );
    _comprobarCuenta(cuenta);
    return [
      for (final fila in filas)
        (
          id: fila['id'] as String,
          concepto: fila['concepto'] as String,
          importe: fila['importe_centimos'] as int,
          fecha: DateTime.parse(fila['fecha'] as String),
          categoria: CategoriaGasto.deClave(fila['categoria'] as String),
          anulada: fila['anulada_el'] != null,
          beneficiario: fila['beneficiario_id'] as String?,
          confirmada: fila['confirmada_el'] != null,
        ),
    ];
  }

  @override
  Future<List<SaldoMiembro>> saldos(String cuenta, String temporada) async {
    _comprobarCuenta(cuenta);
    final filas = await _cliente
        .from('saldos')
        .select('usuario_id,pagado_centimos,asignado_centimos,saldo_centimos')
        .eq('temporada_id', temporada);
    _comprobarCuenta(cuenta);
    return [
      for (final f in filas)
        (
          usuarioId: f['usuario_id'] as String,
          pagado: (f['pagado_centimos'] as num).toInt(),
          asignado: (f['asignado_centimos'] as num).toInt(),
          saldo: (f['saldo_centimos'] as num).toInt(),
        ),
    ];
  }

  @override
  Future<int> cobrarSaldos(String cuenta, String temporada, String id) async {
    _comprobarCuenta(cuenta);
    return await _cliente.rpc(
      'cobrar_saldos',
      params: {'p_temporada': temporada, 'p_id': id},
    ) as int;
  }

  @override
  Future<void> devolver(
    String cuenta,
    String temporada, {
    required String id,
    required String usuario,
    required int importe,
  }) async {
    _comprobarCuenta(cuenta);
    await _cliente.rpc(
      'devolver',
      params: {
        'p_temporada': temporada,
        'p_id': id,
        'p_usuario': usuario,
        'p_importe_centimos': importe,
      },
    );
  }

  @override
  Future<void> responderDevolucion(
    String cuenta,
    String temporada,
    String id, {
    required bool recibida,
  }) async {
    _comprobarCuenta(cuenta);
    await _cliente.rpc(
      'responder_devolucion',
      params: {'p_temporada': temporada, 'p_id': id, 'p_recibida': recibida},
    );
  }

  @override
  Future<void> editarCargo(
    String cuenta,
    String temporada, {
    required String cuota,
    required String usuario,
    required int importe,
  }) async {
    _comprobarCuenta(cuenta);
    await _cliente.rpc(
      'editar_cargo',
      params: {
        'p_temporada': temporada,
        'p_cuota': cuota,
        'p_usuario': usuario,
        'p_importe_centimos': importe,
      },
    );
  }

  @override
  Stream<EventoTesoreria> cambios(String cuenta, String temporada) {
    late final RealtimeChannel canal;
    late final StreamController<EventoTesoreria> eventos;
    int? revision;
    void avisar(EventoTesoreria evento) {
      if (eventos.hasListener && _cliente.auth.currentUser?.id == cuenta) {
        eventos.add(evento);
      }
    }

    eventos = StreamController(
      onListen: () {
        // Como la agenda: un número que sube en la fila de la temporada, así
        // Realtime respeta los permisos sin publicar las tablas de dinero.
        canal = _cliente
            .channel(
              'tesoreria-$temporada-${nuevoIdentificador()}',
              opts: const RealtimeChannelConfig(replicationReady: true),
            )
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
                final siguiente = cambio.newRecord['revision_tesoreria'];
                if (siguiente is int && siguiente != revision) {
                  revision = siguiente;
                  avisar(EventoTesoreria.revision);
                }
              },
            )
            .onSystemEvents((mensaje) {
              if (mensaje is Map && mensaje['status'] == 'error') {
                avisar(EventoTesoreria.desconectada);
              }
            })
            .subscribe((estado, _) {
              // Al reconectar puede haberse perdido algo: se vuelve a leer.
              if (estado == RealtimeSubscribeStatus.subscribed) {
                revision = null;
                avisar(EventoTesoreria.conectada);
              } else {
                avisar(EventoTesoreria.desconectada);
              }
            });
      },
      onCancel: () => _cliente.removeChannel(canal),
    );
    return eventos.stream;
  }
}

/// Fecha sin hora como la guarda la base de datos: 2026-12-01.
String fechaIso(DateTime fecha) =>
    '${fecha.year.toString().padLeft(4, '0')}-'
    '${fecha.month.toString().padLeft(2, '0')}-'
    '${fecha.day.toString().padLeft(2, '0')}';

ErrorCuenta interpretarErrorGasto(Object causa) {
  if (causa is PostgrestException) {
    if (const {
      'Escribe el concepto de la cuota.',
      'Elige al menos un miembro.',
      'La cuota ya no existe.',
      'El importe de la cuota ha cambiado. Revisa el cobro antes de pagar.',
      'Esta cuota ya tiene pagos; no se puede borrar.',
      'Esta cuota ya está pagada o pendiente de confirmar.',
      'La fecha límite ya ha pasado.',
      'La cuota debe ir a miembros distintos de esta temporada.',
      'El gasto ya no existe.',
      'Hay cobros o devoluciones vinculados al saldo que quieres cambiar.',
      'El gasto ha cambiado. Vuelve a abrirlo antes de rectificar.',
      'Ya se registró otra rectificación. Vuelve a abrir el gasto.',
      'El importe debe ser positivo.',
      'Selecciona al menos un participante.',
      'El reparto debe contener miembros distintos de esta temporada.',
      'Los importes del reparto deben sumar exactamente el total.',
      'Elige cómo se ha pagado.',
      'Nadie debe nada por los gastos.',
      'No se le puede devolver más de lo que se le debe.',
      'La devolución ya no existe.',
      'Solo quien la recibe puede confirmarla.',
      'Esa devolución ya está confirmada.',
      'Escribe el concepto del gasto.',
      'No hay tanto dinero en la caja.',
      'Indica la fecha.',
      'No hay nada que pagar entre estas dos personas.',
      'El importe no puede pasar de lo pendiente.',
      'El pago ya no existe.',
      'Los pagos con tarjeta los confirma Stripe.',
      'No puedes cambiar este pago.',
      'Solo quien paga o quien cobra puede apuntar un pago.',
      'Solo quien debe la cuota o el responsable pueden apuntar su pago.',
    }.contains(causa.message)) {
      return ErrorCuenta(causa.message);
    }
    if (causa.message.startsWith('Este pago ya está ')) {
      return ErrorCuenta(causa.message);
    }
    // Clave foránea: el pagador dejó de ser miembro de la temporada.
    if (causa.code == '23503') {
      return const ErrorCuenta('Quien pagó debe ser miembro de la temporada.');
    }
  }
  return interpretarErrorTemporada(causa);
}
