import 'package:flutter/material.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum SeccionTemporada {
  agenda(
    'Agenda',
    Icons.calendar_month_outlined,
    'Aún no hay actividades en esta temporada.',
  ),
  gastos(
    'Gastos',
    Icons.receipt_long_outlined,
    'Aún no hay gastos registrados.',
  ),
  balance(
    'Tesorería',
    Icons.account_balance_wallet_outlined,
    'Aún no hay gastos ni cuotas.',
  ),
  documentos(
    'Documentos',
    Icons.folder_open_outlined,
    'Aún no hay documentos disponibles.',
  ),
  miembros('Plantilla', Icons.groups_outlined, 'No hay miembros visibles.');

  const SeccionTemporada(this.etiqueta, this.icono, this.vacio);
  final String etiqueta;
  final IconData icono;
  final String vacio;
}

typedef FilaSeccion = ({String titulo, String detalle});
const tamanoPaginaSeccion = 25;

abstract interface class ServicioSecciones {
  /// La fila adicional indica que queda otra página.
  Future<List<FilaSeccion>> consultar(
    String temporadaId,
    SeccionTemporada seccion,
    int desde,
  );
}

class SeccionesSupabase implements ServicioSecciones {
  SeccionesSupabase({SupabaseClient? cliente})
    : _cliente = cliente ?? Supabase.instance.client;
  final SupabaseClient _cliente;

  @override
  Future<List<FilaSeccion>> consultar(
    String temporadaId,
    SeccionTemporada seccion,
    int desde,
  ) async {
    final cuenta = _cliente.auth.currentUser?.id;
    if (cuenta == null) throw const SesionCaducada();
    final (tabla, campos) = switch (seccion) {
      SeccionTemporada.agenda => (
        'actividades',
        'id,titulo,fecha,hora_inicio,pabellon',
      ),
      SeccionTemporada.gastos || SeccionTemporada.balance => (
        'gastos',
        'id,concepto,fecha,importe_centimos',
      ),
      SeccionTemporada.documentos => (
        'documentos',
        'id,titulo,subido_el,tipo_mime',
      ),
      SeccionTemporada.miembros => (
        'miembros',
        'usuario_id,cargo,perfiles!inner(nombre_visible)',
      ),
    };
    final consulta = _cliente
        .from(tabla)
        .select(campos)
        .eq('temporada_id', temporadaId);
    final ordenada = switch (seccion) {
      SeccionTemporada.agenda =>
        consulta
            .order('fecha', ascending: true)
            .order('hora_inicio', ascending: true)
            .order('id'),
      SeccionTemporada.gastos || SeccionTemporada.balance =>
        consulta.order('fecha', ascending: false).order('id'),
      SeccionTemporada.documentos =>
        consulta.order('subido_el', ascending: false).order('id'),
      SeccionTemporada.miembros =>
        consulta.order('incorporado_el', ascending: true).order('usuario_id'),
    };
    final filas = await ordenada.range(desde, desde + tamanoPaginaSeccion);
    if (_cliente.auth.currentUser?.id != cuenta) throw const SesionCaducada();
    return [
      for (final fila in filas)
        switch (seccion) {
          SeccionTemporada.agenda => (
            titulo: fila['titulo'] as String,
            detalle: [
              _fecha(fila['fecha'] as String),
              (fila['hora_inicio'] as String).substring(0, 5),
              if (fila['pabellon'] case final String sede
                  when sede.trim().isNotEmpty)
                sede,
            ].join(' · '),
          ),
          SeccionTemporada.gastos || SeccionTemporada.balance => (
            titulo: fila['concepto'] as String,
            detalle:
                '${_importe(fila['importe_centimos'] as int)} · ${_fecha(fila['fecha'] as String)}',
          ),
          SeccionTemporada.documentos => (
            titulo: fila['titulo'] as String,
            detalle:
                '${(fila['tipo_mime'] as String).split('/').last.toUpperCase()} · ${_fecha(fila['subido_el'] as String)}',
          ),
          SeccionTemporada.miembros => (
            titulo: fila['perfiles']['nombre_visible'] as String,
            detalle: switch (fila['cargo']) {
              'responsable' => 'Responsable',
              'capitan' => 'Capitán',
              'entrenador' => 'Entrenador',
              _ => 'Jugador',
            },
          ),
        },
    ];
  }

  static String _fecha(String fecha) {
    final dia = DateTime.parse(fecha).toLocal();
    return '${dia.day.toString().padLeft(2, '0')}/${dia.month.toString().padLeft(2, '0')}/${dia.year}';
  }

  static String _importe(int centimos) =>
      '${centimos ~/ 100},${(centimos % 100).toString().padLeft(2, '0')} €';
}
