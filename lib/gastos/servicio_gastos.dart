import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/gastos/gasto.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

abstract interface class ServicioGastos {
  Future<List<Gasto>> listar(String cuenta, String temporada);

  /// Crea o edita el gasto con su reparto en una sola operación.
  Future<void> guardar(
    String cuenta,
    String temporada,
    Gasto gasto, {
    required bool editar,
  });
  Future<void> eliminar(String cuenta, String temporada, String id);

  /// Pagos ya hechos entre miembros, del más antiguo al más reciente.
  Future<List<Transferencia>> transferencias(String cuenta, String temporada);

  /// Solo quien paga o quien cobra. Repetir con el mismo id no duplica.
  Future<void> registrarTransferencia(
    String cuenta,
    String temporada,
    Transferencia transferencia,
  );
  Future<void> deshacerTransferencia(
    String cuenta,
    String temporada,
    String id,
  );

  /// Cuotas con los cargos visibles para [cuenta], de la más reciente a la
  /// más antigua. Las que no tienen ningún cargo visible no se devuelven.
  Future<List<Cuota>> cuotas(String cuenta, String temporada);

  /// Solo el responsable. El mismo importe para cada miembro de [usuarios].
  Future<void> crearCuota(
    String cuenta,
    String temporada, {
    required String id,
    required String concepto,
    required List<String> usuarios,
    required int importe,
  });
  Future<void> marcarCuota(
    String cuenta,
    String temporada,
    String cuota,
    String usuario, {
    required bool pagado,
  });
  Future<void> eliminarCuota(String cuenta, String temporada, String id);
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
    final filas = await _cliente
        .from('gastos')
        .select(
          'id,autor_id,pagador_id,concepto,importe_centimos,fecha,categoria,'
          'modalidad,repartos(usuario_id,orden,importe_centimos)',
        )
        .eq('temporada_id', temporada)
        .order('fecha', ascending: false)
        .order('id');
    _comprobarCuenta(cuenta);
    return [
      for (final fila in filas)
        Gasto(
          id: fila['id'] as String,
          autorId: fila['autor_id'] as String,
          pagadorId: fila['pagador_id'] as String,
          concepto: fila['concepto'] as String,
          importe: fila['importe_centimos'] as int,
          fecha: DateTime.parse(fila['fecha'] as String),
          categoria: CategoriaGasto.deClave(fila['categoria'] as String),
          personalizado: fila['modalidad'] == 'personalizado',
          partes: [
            for (final parte
                in (fila['repartos'] as List).cast<Map>().toList()..sort(
                  (a, b) => (a['orden'] as int).compareTo(b['orden'] as int),
                ))
              (
                usuarioId: parte['usuario_id'] as String,
                importe: parte['importe_centimos'] as int,
              ),
          ],
        ),
    ];
  }

  @override
  Future<void> guardar(
    String cuenta,
    String temporada,
    Gasto gasto, {
    required bool editar,
  }) async {
    _comprobarCuenta(cuenta);
    final fecha = gasto.fecha;
    await _cliente.rpc(
      'guardar_gasto',
      params: {
        'p_temporada': temporada,
        'p_id': gasto.id,
        'p_editar': editar,
        'p_concepto': gasto.concepto,
        'p_importe_centimos': gasto.importe,
        'p_fecha':
            '${fecha.year.toString().padLeft(4, '0')}-${fecha.month.toString().padLeft(2, '0')}-${fecha.day.toString().padLeft(2, '0')}',
        'p_categoria': gasto.categoria.clave,
        'p_pagador': gasto.pagadorId,
        'p_participantes': [for (final p in gasto.partes) p.usuarioId],
        // A partes iguales reparte la base de datos con la misma regla.
        'p_importes': gasto.personalizado
            ? [for (final p in gasto.partes) p.importe]
            : null,
      },
    );
  }

  @override
  Future<void> eliminar(String cuenta, String temporada, String id) async {
    _comprobarCuenta(cuenta);
    await _cliente.rpc(
      'eliminar_gasto',
      params: {'p_temporada': temporada, 'p_id': id},
    );
  }

  @override
  Future<List<Transferencia>> transferencias(
    String cuenta,
    String temporada,
  ) async {
    _comprobarCuenta(cuenta);
    final filas = await _cliente
        .from('transferencias')
        .select('id,de_id,a_id,importe_centimos,registrada_el')
        .eq('temporada_id', temporada)
        .order('registrada_el')
        .order('id');
    _comprobarCuenta(cuenta);
    return [
      for (final fila in filas)
        (
          id: fila['id'] as String,
          de: fila['de_id'] as String,
          a: fila['a_id'] as String,
          importe: fila['importe_centimos'] as int,
          fecha: DateTime.parse(fila['registrada_el'] as String).toLocal(),
        ),
    ];
  }

  @override
  Future<void> registrarTransferencia(
    String cuenta,
    String temporada,
    Transferencia transferencia,
  ) async {
    _comprobarCuenta(cuenta);
    await _cliente.rpc(
      'registrar_transferencia',
      params: {
        'p_temporada': temporada,
        'p_id': transferencia.id,
        'p_de': transferencia.de,
        'p_a': transferencia.a,
        'p_importe_centimos': transferencia.importe,
      },
    );
  }

  @override
  Future<void> deshacerTransferencia(
    String cuenta,
    String temporada,
    String id,
  ) async {
    _comprobarCuenta(cuenta);
    await _cliente.rpc(
      'deshacer_transferencia',
      params: {'p_temporada': temporada, 'p_id': id},
    );
  }

  @override
  Future<List<Cuota>> cuotas(String cuenta, String temporada) async {
    _comprobarCuenta(cuenta);
    final filas = await _cliente
        .from('cuotas')
        .select(
          'id,concepto,creada_el,'
          'cargos_cuota(usuario_id,importe_centimos,pagado_el)',
        )
        .eq('temporada_id', temporada)
        .order('creada_el', ascending: false)
        .order('id');
    _comprobarCuenta(cuenta);
    return [
      for (final fila in filas)
        if ((fila['cargos_cuota'] as List).isNotEmpty)
          (
            id: fila['id'] as String,
            concepto: fila['concepto'] as String,
            creada: DateTime.parse(fila['creada_el'] as String).toLocal(),
            cargos: [
              for (final c in (fila['cargos_cuota'] as List).cast<Map>())
                (
                  usuarioId: c['usuario_id'] as String,
                  importe: c['importe_centimos'] as int,
                  pagado: c['pagado_el'] == null
                      ? null
                      : DateTime.parse(c['pagado_el'] as String).toLocal(),
                ),
            ],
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
    required int importe,
  }) async {
    _comprobarCuenta(cuenta);
    await _cliente.rpc(
      'crear_cuota',
      params: {
        'p_temporada': temporada,
        'p_id': id,
        'p_concepto': concepto,
        'p_usuarios': usuarios,
        'p_importe_centimos': importe,
      },
    );
  }

  @override
  Future<void> marcarCuota(
    String cuenta,
    String temporada,
    String cuota,
    String usuario, {
    required bool pagado,
  }) async {
    _comprobarCuenta(cuenta);
    await _cliente.rpc(
      'marcar_cuota',
      params: {
        'p_temporada': temporada,
        'p_cuota': cuota,
        'p_usuario': usuario,
        'p_pagado': pagado,
      },
    );
  }

  @override
  Future<void> eliminarCuota(String cuenta, String temporada, String id) async {
    _comprobarCuenta(cuenta);
    await _cliente.rpc(
      'eliminar_cuota',
      params: {'p_temporada': temporada, 'p_id': id},
    );
  }
}

ErrorCuenta interpretarErrorGasto(Object causa) {
  if (causa is PostgrestException) {
    if (const {
      'Solo quien paga o quien cobra puede registrar este pago.',
      'Ese pago supera lo que queda pendiente.',
      'Escribe el concepto de la cuota.',
      'Elige al menos un miembro.',
      'La cuota ya no existe.',
      'Hay pagos marcados en esta cuota; desmárcalos antes de borrarla.',
      'Quien paga y quien cobra deben ser miembros de la temporada.',
      'El gasto ya no existe.',
      'El importe debe ser positivo.',
      'Selecciona al menos un participante.',
      'El reparto debe contener miembros distintos de esta temporada.',
      'Los importes del reparto deben sumar exactamente el total.',
    }.contains(causa.message)) {
      return ErrorCuenta(causa.message);
    }
    // Clave foránea: el pagador dejó de ser miembro de la temporada.
    if (causa.code == '23503') {
      return const ErrorCuenta('Quien pagó debe ser miembro de la temporada.');
    }
  }
  return interpretarErrorTemporada(causa);
}
