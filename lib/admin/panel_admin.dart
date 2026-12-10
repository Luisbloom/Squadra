import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:squadra/admin/graficas_admin.dart';
import 'package:squadra/admin/servicio_admin.dart';
import 'package:squadra/comun/fecha.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/gastos/exportar_csv.dart';
import 'package:squadra/gastos/reparto.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

enum _Seccion {
  resumen('Resumen', Icons.dashboard_outlined),
  temporadas('Temporadas', Icons.emoji_events_outlined),
  actividades('Actividades', Icons.event_note_outlined),
  usuarios('Usuarios', Icons.group_outlined),
  pagos('Pagos', Icons.receipt_long_outlined),
  registro('Registro', Icons.history),
  sistema('Sistema', Icons.monitor_heart_outlined);

  const _Seccion(this.titulo, this.icono);
  final String titulo;
  final IconData icono;
}

const _cargos = {
  'responsable': 'Responsable',
  'entrenador': 'Entrenador',
  'capitan': 'Capitán',
  'jugador': 'Jugador',
};
const _metodos = {
  'tarjeta': 'Tarjeta',
  'bizum': 'Bizum',
  'efectivo': 'Efectivo',
  'transferencia': 'Transferencia',
};
const _estadosPago = {
  'confirmado': 'Confirmado',
  'pendiente': 'Pendiente',
  'rechazado': 'Rechazado',
  'cancelado': 'Cancelado',
  'anulado': 'Anulado',
};
const _categorias = {
  'entrenamiento': 'Entreno',
  'partido': 'Partido',
  'reunion': 'Reunión',
  'desplazamiento': 'Viaje',
};

String _n(num v) => v.round().toString();
String _eur(num v) => euros(v.round());
String _fecha(DateTime? f) => f == null ? '—' : mostrarFecha(f.toLocal());
String _bytes(num b) => b >= 1 << 20
    ? '${(b / (1 << 20)).toStringAsFixed(1)} MB'
    : '${(b / 1024).toStringAsFixed(0)} KB';

/// Administración de toda la plataforma, solo para el administrador: menú
/// lateral, cifras, gráficas, tablas con búsqueda y orden, y acciones que
/// quedan en el registro.
class PanelAdmin extends StatefulWidget {
  const PanelAdmin({super.key, required this.servicio, this.confirmarCodigo});
  final ServicioAdmin servicio;
  final Future<bool> Function()? confirmarCodigo;

  @override
  State<PanelAdmin> createState() => _PanelAdminState();
}

class _PanelAdminState extends State<PanelAdmin> {
  _Seccion _seccion = _Seccion.resumen;
  final _busqueda = TextEditingController();
  String _filtro = 'todas';
  bool _ocupado = false;

  late Future<Map<String, dynamic>> _cifras;
  late Future<List<TemporadaAdmin>> _temporadas;
  late Future<List<UsuarioAdmin>> _usuarios;
  late Future<List<PagoAdmin>> _pagos;
  late Future<List<AccionAdmin>> _registro;
  late Future<List<ActividadAdmin>> _actividades;
  late Future<Map<String, dynamic>> _sistema;

  ServicioAdmin get _s => widget.servicio;

  @override
  void initState() {
    super.initState();
    _recargar();
    _busqueda.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _busqueda.dispose();
    super.dispose();
  }

  void _recargar() {
    _cifras = _s.estadisticas()..ignore();
    _temporadas = _s.temporadas()..ignore();
    _usuarios = _s.usuarios()..ignore();
    _pagos = _s.pagos()..ignore();
    _registro = _s.registro()..ignore();
    _actividades = _s.actividades()..ignore();
    _sistema = _s.sistema()..ignore();
  }

  void _ir(_Seccion s) => setState(() {
    _seccion = s;
    _filtro = 'todas';
    _busqueda.clear();
  });

  String _mensaje(Object causa) => switch (causa) {
    PostgrestException(:final message) => message,
    ErrorAdmin(:final mensaje) => mensaje,
    _ => interpretarErrorCuenta(causa).mensaje,
  };

  void _avisar(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  Future<void> _hacer(Future<void> Function() accion, String hecho) async {
    if (!mounted || _ocupado) return;
    setState(() => _ocupado = true);
    try {
      try {
        await accion();
      } catch (causa) {
        if (!mounted || !CodigoAdminCaducado.reconoce(causa)) rethrow;
        final confirmar = widget.confirmarCodigo;
        if (confirmar == null) rethrow;
        if (!await confirmar() || !mounted) return;
        await accion();
      }
      if (!mounted) return;
      _avisar(hecho);
      setState(_recargar);
    } catch (causa) {
      _avisar(_mensaje(causa));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<bool> _confirmar(String titulo, String texto) async =>
      await showDialog<bool>(
        context: context,
        useRootNavigator: false,
        builder: (context) => AlertDialog(
          title: Text(titulo),
          content: Text(texto),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Confirmar'),
            ),
          ],
        ),
      ) ??
      false;

  // Acciones ---------------------------------------------------------------

  Future<void> _archivar(TemporadaAdmin t) async {
    final archivar = !t.archivada;
    if (!await _confirmar(
      archivar ? 'Archivar temporada' : 'Reactivar temporada',
      archivar
          ? '«${t.nombre}» quedará en solo lectura para todo el equipo.'
          : '«${t.nombre}» volverá a admitir cambios.',
    )) {
      return;
    }
    await _hacer(
      () => _s.archivar(t.id, archivar),
      archivar ? 'Temporada archivada.' : 'Temporada reactivada.',
    );
  }

  Future<List<MiembroAdmin>?> _leerMiembros(TemporadaAdmin t) async {
    try {
      return await _s.miembros(t.id);
    } catch (causa) {
      _avisar(_mensaje(causa));
      return null;
    }
  }

  Future<void> _cambiarResponsable(TemporadaAdmin t) async {
    final miembros = await _leerMiembros(t);
    if (miembros == null || !mounted) return;
    final candidatos = miembros.where((m) => m.cargo != 'responsable');
    final elegido = await showDialog<MiembroAdmin>(
      context: context,
      useRootNavigator: false,
      builder: (context) => SimpleDialog(
        title: Text('Nuevo responsable de «${t.nombre}»'),
        children: [
          if (candidatos.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 24),
              child: Text('No hay otros miembros en la temporada.'),
            ),
          for (final m in candidatos)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, m),
              child: Text('${m.nombre} · ${_cargos[m.cargo] ?? m.cargo}'),
            ),
        ],
      ),
    );
    if (elegido == null || !mounted) return;
    if (!await _confirmar(
      'Cambiar responsable',
      '${elegido.nombre} pasará a ser responsable de «${t.nombre}» y '
          '${t.responsable ?? 'el responsable actual'} quedará como entrenador.',
    )) {
      return;
    }
    await _hacer(
      () => _s.cambiarResponsable(t.id, elegido.id),
      'Responsable cambiado.',
    );
  }

  Future<void> _bloquear(UsuarioAdmin u) async {
    final bloquear = !u.bloqueado;
    if (!await _confirmar(
      bloquear ? 'Bloquear cuenta' : 'Desbloquear cuenta',
      bloquear
          ? '${u.nombre} no podrá entrar en Squadra y se cerrarán sus sesiones. '
                'Sus datos y equipos no cambian.'
          : '${u.nombre} podrá volver a entrar.',
    )) {
      return;
    }
    await _hacer(
      () => _s.bloquear(u.id, bloquear),
      bloquear ? 'Cuenta bloqueada.' : 'Cuenta desbloqueada.',
    );
  }

  /// Confirmación fuerte para lo que no se puede deshacer: hay que escribir
  /// ELIMINAR.
  Future<bool> _confirmarBorrado(String titulo, String texto) async =>
      await showDialog<bool>(
        context: context,
        useRootNavigator: false,
        builder: (context) => _DialogoBorrado(titulo: titulo, texto: texto),
      ) ??
      false;

  Future<String?> _pedirTexto(String titulo, String etiqueta, String inicial) {
    final campo = TextEditingController(text: inicial);
    return showDialog<String>(
      context: context,
      useRootNavigator: false,
      builder: (context) => AlertDialog(
        title: Text(titulo),
        content: TextField(
          controller: campo,
          autofocus: true,
          maxLength: 100,
          decoration: InputDecoration(labelText: etiqueta),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, campo.text.trim()),
            child: const Text('Guardar'),
          ),
        ],
      ),
    ).whenComplete(campo.dispose);
  }

  Future<void> _renombrar(UsuarioAdmin u) async {
    final nombre = await _pedirTexto(
      'Cambiar nombre',
      'Nombre visible',
      u.nombre,
    );
    if (nombre == null || nombre.isEmpty || nombre == u.nombre) return;
    await _hacer(() => _s.renombrar(u.id, nombre), 'Nombre cambiado.');
  }

  Future<void> _darSuperadmin(UsuarioAdmin u) async {
    final dar = !u.superadmin;
    if (!await _confirmar(
      dar ? 'Hacer administrador' : 'Quitar administrador',
      dar
          ? '${u.nombre} tendrá control total sobre Squadra: todas las '
                'temporadas, cuentas y pagos.'
          : '${u.nombre} dejará de ver el panel de administración.',
    )) {
      return;
    }
    await _hacer(
      () => _s.darSuperadmin(u.id, dar),
      dar ? 'Ahora es administrador.' : 'Ya no es administrador.',
    );
  }

  Future<void> _cerrarSesiones(UsuarioAdmin u) async {
    if (!await _confirmar(
      'Cerrar sesiones',
      '${u.nombre} tendrá que volver a entrar en todos sus dispositivos.',
    )) {
      return;
    }
    await _hacer(() => _s.cerrarSesiones(u.id), 'Sesiones cerradas.');
  }

  Future<void> _eliminarUsuario(UsuarioAdmin u) async {
    if (!await _confirmarBorrado(
      'Eliminar la cuenta de ${u.nombre}',
      'Se borran su acceso, su correo, su foto, sus avisos y las temporadas '
          'en las que está solo sin pagos cobrados. En sus equipos quedará como '
          '«Usuario eliminado» para que las cuentas cuadren, y sus pagos con '
          'recibo se conservan 6 años por ley. No se puede deshacer.',
    )) {
      return;
    }
    await _hacer(() => _s.eliminarUsuario(u.id), 'Cuenta eliminada.');
  }

  Future<void> _eliminarTemporada(TemporadaAdmin t) async {
    if (!await _confirmarBorrado(
      'Eliminar «${t.nombre}»',
      'Se borran la temporada, su plantilla, su agenda, sus gastos, sus '
          'cuotas y sus documentos. Si tiene pagos con recibo no se puede '
          'borrar (se conservan 6 años): archívala. No se puede deshacer.',
    )) {
      return;
    }
    await _hacer(() => _s.eliminarTemporada(t.id), 'Temporada eliminada.');
  }

  Future<void> _editarTemporada(TemporadaAdmin t) async {
    final datos = await showDialog<_DatosTemporada>(
      context: context,
      useRootNavigator: false,
      builder: (context) => _DialogoTemporada(temporada: t),
    );
    if (datos == null) return;
    await _hacer(
      () => _s.editarTemporada(
        t.id,
        nombre: datos.nombre,
        equipo: datos.equipo,
        sede: datos.sede,
        inicio: datos.inicio,
        fin: datos.fin,
        descripcion: datos.descripcion,
      ),
      'Temporada guardada.',
    );
  }

  /// Plantilla con cambio de cargo y baja por miembro. Se vuelve a abrir tras
  /// cada cambio para enseñar la plantilla al día.
  Future<void> _gestionarPlantilla(TemporadaAdmin t) async {
    final miembros = await _leerMiembros(t);
    if (miembros == null || !mounted) return;
    final eleccion = await showDialog<(MiembroAdmin, String)>(
      context: context,
      useRootNavigator: false,
      builder: (context) => AlertDialog(
        title: Text('Plantilla de «${t.nombre}»'),
        content: SizedBox(
          width: 480,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final m in miembros)
                ListTile(
                  dense: true,
                  leading: _Inicial(m.nombre),
                  title: Text(m.nombre),
                  subtitle: Text(_cargos[m.cargo] ?? m.cargo),
                  trailing: m.cargo == 'responsable'
                      ? const _Pastilla('Responsable', TemaSquadra.accion)
                      : PopupMenuButton<String>(
                          tooltip: 'Acciones de ${m.nombre}',
                          onSelected: (accion) =>
                              Navigator.pop(context, (m, accion)),
                          itemBuilder: (_) => [
                            for (final c in const [
                              'entrenador',
                              'capitan',
                              'jugador',
                            ])
                              if (c != m.cargo)
                                PopupMenuItem(
                                  value: c,
                                  child: Text('Pasar a ${_cargos[c]}'),
                                ),
                            const PopupMenuItem(
                              value: 'quitar',
                              child: Text('Quitar de la temporada'),
                            ),
                          ],
                        ),
                ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cerrar'),
          ),
        ],
      ),
    );
    if (eleccion == null || !mounted) return;
    final (m, accion) = eleccion;
    if (accion == 'quitar') {
      if (!await _confirmar(
        'Quitar de la temporada',
        '${m.nombre} dejará de estar en «${t.nombre}». Solo es posible si no '
            'tiene actividades, gastos, cuotas ni pagos en ella.',
      )) {
        return;
      }
      await _hacer(() => _s.quitarMiembro(t.id, m.id), 'Miembro quitado.');
    } else {
      await _hacer(
        () => _s.cambiarCargo(t.id, m.id, accion),
        'Cargo cambiado.',
      );
    }
    if (mounted) await _gestionarPlantilla(t);
  }

  Future<void> _eliminarActividad(ActividadAdmin a) async {
    if (!await _confirmar(
      'Eliminar actividad',
      '«${a.titulo}» (${a.temporada}, ${_fecha(a.fecha)}) desaparecerá de la '
          'agenda junto con sus respuestas${a.conActa ? ', su acta y sus estadísticas' : ''}.',
    )) {
      return;
    }
    await _hacer(
      () => _s.eliminarActividad(a.temporadaId, a.id),
      'Actividad eliminada.',
    );
  }

  Future<void> _exportarPagos(List<PagoAdmin> pagos) async {
    final csv = tablaCsv([
      [
        'Fecha',
        'Temporada',
        'Pagador',
        'Concepto',
        'Método',
        'Estado',
        'Importe (€)',
      ],
      for (final p in pagos)
        [
          fechaCsv(p.fecha.toLocal()),
          p.temporada,
          p.pagador,
          p.concepto,
          _metodos[p.metodo] ?? p.metodo,
          _estadosPago[p.estado] ?? p.estado,
          importeCsv(p.importe),
        ],
    ]);
    try {
      final guardado = await FilePicker.saveFile(
        fileName: 'pagos-squadra.csv',
        // BOM para que Excel lea las tildes.
        bytes: Uint8List.fromList(utf8.encode('﻿$csv')),
        mimeType: 'text/csv',
        dialogTitle: 'Guardar pagos en CSV',
      );
      if (guardado != null) _avisar('Pagos exportados en CSV.');
    } catch (_) {
      _avisar('No se pudo guardar el CSV.');
    }
  }

  // Estructura -------------------------------------------------------------

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, medidas) {
      final ancho = medidas.maxWidth >= 1000;
      return Scaffold(
        backgroundColor: TemaSquadra.fondo,
        drawer: ancho
            ? null
            : Drawer(
                child: Builder(
                  builder: (context) => _Menu(
                    actual: _seccion,
                    alElegir: (s) {
                      Navigator.pop(context);
                      _ir(s);
                    },
                    alSalir: () => Navigator.of(this.context).maybePop(),
                  ),
                ),
              ),
        body: Row(
          children: [
            if (ancho)
              SizedBox(
                width: 240,
                child: _Menu(
                  actual: _seccion,
                  alElegir: _ir,
                  alSalir: () => Navigator.maybePop(context),
                ),
              ),
            Expanded(
              child: Column(
                children: [
                  _barraSuperior(ancho),
                  if (_ocupado) const LinearProgressIndicator(minHeight: 2),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.all(ancho ? 24 : 14),
                      // Cada apartado con su clave: si no, el FutureBuilder
                      // enseñaría un instante los datos del anterior.
                      key: ValueKey(_seccion),
                      child: switch (_seccion) {
                        _Seccion.resumen => _resumen(),
                        _Seccion.temporadas => _seccionTemporadas(),
                        _Seccion.actividades => _seccionActividades(),
                        _Seccion.usuarios => _seccionUsuarios(),
                        _Seccion.pagos => _seccionPagos(),
                        _Seccion.registro => _seccionRegistro(),
                        _Seccion.sistema => _seccionSistema(),
                      },
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );

  Widget _barraSuperior(bool ancho) {
    final conBusqueda = const {
      _Seccion.temporadas,
      _Seccion.actividades,
      _Seccion.usuarios,
      _Seccion.pagos,
      _Seccion.registro,
    }.contains(_seccion);
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        color: TemaSquadra.superficie,
        border: Border(bottom: BorderSide(color: TemaSquadra.borde)),
      ),
      child: Row(
        spacing: 12,
        children: [
          if (!ancho)
            Builder(
              builder: (context) => IconButton(
                tooltip: 'Menú',
                icon: const Icon(Icons.menu),
                onPressed: () => Scaffold.of(context).openDrawer(),
              ),
            ),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Administración',
                  style: TextStyle(fontSize: 12, color: TemaSquadra.tenue),
                ),
                Text(
                  _seccion.titulo,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          if (conBusqueda)
            SizedBox(
              width: ancho ? 320 : 150,
              height: 40,
              child: TextField(
                controller: _busqueda,
                decoration: const InputDecoration(
                  hintText: 'Buscar…',
                  prefixIcon: Icon(Icons.search, size: 20),
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(vertical: 8),
                ),
              ),
            ),
          IconButton(
            tooltip: 'Actualizar',
            icon: const Icon(Icons.refresh),
            onPressed: _ocupado ? null : () => setState(_recargar),
          ),
        ],
      ),
    );
  }

  /// Espera un dato y enseña carga o error en su sitio.
  Widget _con<T>(Future<T> dato, Widget Function(T) contenido) =>
      FutureBuilder<T>(
        future: dato,
        builder: (context, r) {
          if (r.hasError) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_mensaje(r.error!)),
                TextButton.icon(
                  onPressed: () => setState(_recargar),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Reintentar'),
                ),
              ],
            );
          }
          if (!r.hasData) {
            return const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(child: CircularProgressIndicator()),
            );
          }
          return contenido(r.data as T);
        },
      );

  bool _coincide(List<String?> campos) {
    final q = _busqueda.text.trim().toLowerCase();
    return q.isEmpty || campos.any((c) => (c ?? '').toLowerCase().contains(q));
  }

  Widget _filtros(Map<String, String> opciones) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final MapEntry(:key, :value) in opciones.entries)
        ChoiceChip(
          label: Text(value),
          selected: _filtro == key,
          onSelected: (_) => setState(() => _filtro = key),
        ),
    ],
  );

  // Resumen ----------------------------------------------------------------

  Widget _resumen() => _con(_cifras, (c) {
    final mes = Map<String, dynamic>.from(c['mes'] as Map);
    final antes = Map<String, dynamic>.from(c['mes_anterior'] as Map);
    final proximas = c['proximas'] as List;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        _Rejilla(
          children: [
            CifraAdmin(
              icono: Icons.group_outlined,
              valor: '${c['usuarios']}',
              etiqueta: 'Usuarios · ${mes['altas']} altas este mes',
              actual: mes['altas'] as num,
              anterior: antes['altas'] as num,
            ),
            CifraAdmin(
              icono: Icons.payments_outlined,
              valor: _eur(c['cobrado'] as num),
              etiqueta: 'Cobrado · ${_eur(mes['cobrado'] as num)} este mes',
              actual: mes['cobrado'] as num,
              anterior: antes['cobrado'] as num,
            ),
            CifraAdmin(
              icono: Icons.shopping_cart_outlined,
              valor: _eur(c['gastos'] as num),
              etiqueta: 'Gastos · ${_eur(mes['gastos'] as num)} este mes',
              actual: mes['gastos'] as num,
              anterior: antes['gastos'] as num,
            ),
            CifraAdmin(
              icono: Icons.event_outlined,
              valor: '${c['actividades']}',
              etiqueta: 'Actividades · ${mes['actividades']} este mes',
              actual: mes['actividades'] as num,
              anterior: antes['actividades'] as num,
            ),
            CifraAdmin(
              icono: Icons.bolt_outlined,
              valor: '${c['activos_30d']}',
              etiqueta: 'Activos en 30 días',
            ),
            CifraAdmin(
              icono: Icons.emoji_events_outlined,
              valor: '${c['temporadas_activas']}',
              etiqueta:
                  'Temporadas activas · ${c['temporadas_archivadas']} archivadas',
            ),
            CifraAdmin(
              icono: Icons.sports_soccer,
              valor: '${c['partidos_jugados']}',
              etiqueta: 'Partidos con acta',
            ),
            CifraAdmin(
              icono: Icons.credit_card,
              valor: _eur(c['cobrado_tarjeta'] as num),
              etiqueta: 'Cobrado con tarjeta (Stripe)',
            ),
          ],
        ),
        _Fila(
          flex: const [2, 1],
          children: [
            TarjetaPanel(
              titulo: 'Cobros y gastos',
              nota: 'Por mes, últimos 12 meses',
              child: GraficaArea(
                series: [
                  (
                    nombre: 'Cobros confirmados',
                    color: serieOro,
                    puntos: c['cobros_por_mes'] as List,
                  ),
                  (
                    nombre: 'Gastos',
                    color: serieAzul,
                    puntos: c['gastos_por_mes'] as List,
                  ),
                ],
                formato: _eur,
              ),
            ),
            TarjetaPanel(
              titulo: 'Miembros por cargo',
              nota: '${c['miembros']} plazas en todas las temporadas',
              child: BarrasReparto(
                valores: Map<String, dynamic>.from(c['cargos'] as Map),
                formato: _n,
                nombres: _cargos,
              ),
            ),
          ],
        ),
        _Fila(
          flex: const [1, 1, 1],
          children: [
            TarjetaPanel(
              titulo: 'Altas de usuarios',
              nota: 'Por mes',
              child: GraficaArea(
                series: [
                  (
                    nombre: 'Altas',
                    color: serieOro,
                    puntos: c['altas_por_mes'] as List,
                  ),
                ],
                formato: _n,
                alto: 200,
              ),
            ),
            TarjetaPanel(
              titulo: 'Actividades por tipo',
              nota: 'Todas las temporadas',
              child: GraficaColumnas(
                valores: [
                  for (final MapEntry(:key, :value)
                      in Map<String, dynamic>.from(c['categorias'] as Map)
                          .entries)
                    (_categorias[key] ?? key, value as num),
                ],
                formato: _n,
                alto: 200,
              ),
            ),
            TarjetaPanel(
              titulo: 'Pagos por estado',
              nota: 'Número de pagos',
              child: BarrasReparto(
                valores: Map<String, dynamic>.from(
                  c['pagos_por_estado'] as Map,
                ),
                formato: _n,
                nombres: _estadosPago,
              ),
            ),
          ],
        ),
        _Fila(
          flex: const [2, 1],
          children: [
            TarjetaPanel(
              titulo: 'Temporadas con más miembros',
              accion: TextButton(
                onPressed: () => _ir(_Seccion.temporadas),
                child: const Text('Ver todas'),
              ),
              child: _con(_temporadas, (ts) {
                final top = [...ts]
                  ..sort((a, b) => b.miembros.compareTo(a.miembros));
                return _TablaSimple(
                  columnas: const [
                    'Temporada',
                    'Responsable',
                    'Miembros',
                    'Cobrado',
                    'Estado',
                  ],
                  numericas: const {2, 3},
                  filas: [
                    for (final t in top.take(6))
                      [
                        Text(t.nombre),
                        Text(t.responsable ?? '—'),
                        Text('${t.miembros}'),
                        Text(_eur(t.cobrado)),
                        _estadoTemporada(t),
                      ],
                  ],
                );
              }),
            ),
            TarjetaPanel(
              titulo: 'Próximas actividades',
              nota: 'De todas las temporadas',
              child: proximas.isEmpty
                  ? const Text(
                      'No hay actividades programadas.',
                      style: TextStyle(color: TemaSquadra.tenue),
                    )
                  : Column(
                      children: [
                        for (final a in proximas)
                          _Elemento(
                            icono: a['categoria'] == 'partido'
                                ? Icons.sports_soccer
                                : Icons.event_outlined,
                            titulo: a['titulo'] as String,
                            detalle:
                                '${a['temporada']} · ${_fecha(DateTime.parse(a['fecha'] as String))} ${a['hora']}',
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ],
    );
  });

  // Temporadas -------------------------------------------------------------

  Widget _estadoTemporada(TemporadaAdmin t) => t.archivada
      ? const _Pastilla('Archivada', TemaSquadra.tenue, icono: Icons.archive)
      : const _Pastilla(
          'Activa',
          TemaSquadra.destacado,
          icono: Icons.check_circle,
        );

  Widget _seccionTemporadas() => _con(_temporadas, (ts) {
    final visibles = [
      for (final t in ts)
        if ((_filtro == 'todas' || (_filtro == 'activas') == !t.archivada) &&
            _coincide([t.nombre, t.equipo, t.responsable]))
          t,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        _Rejilla(
          children: [
            CifraAdmin(
              icono: Icons.emoji_events_outlined,
              valor: '${ts.where((t) => !t.archivada).length}',
              etiqueta: 'Activas',
            ),
            CifraAdmin(
              icono: Icons.archive_outlined,
              valor: '${ts.where((t) => t.archivada).length}',
              etiqueta: 'Archivadas',
            ),
            CifraAdmin(
              icono: Icons.group_outlined,
              valor: '${ts.fold(0, (s, t) => s + t.miembros)}',
              etiqueta: 'Plazas ocupadas',
            ),
            CifraAdmin(
              icono: Icons.payments_outlined,
              valor: _eur(ts.fold(0, (s, t) => s + t.cobrado)),
              etiqueta: 'Cobrado en total',
            ),
          ],
        ),
        _filtros(const {
          'todas': 'Todas',
          'activas': 'Activas',
          'archivadas': 'Archivadas',
        }),
        _Tabla<TemporadaAdmin>(
          clave: 'temporadas',
          filas: visibles,
          columnas: [
            _Columna(
              'Temporada',
              (t) => t.nombre.toLowerCase(),
              (t) => _DosLineas(t.nombre, t.equipo),
            ),
            _Columna(
              'Responsable',
              (t) => (t.responsable ?? '').toLowerCase(),
              (t) => Text(t.responsable ?? '—'),
            ),
            _Columna(
              'Fechas',
              (t) => t.inicio,
              (t) => Text('${_fecha(t.inicio)} – ${_fecha(t.fin)}'),
            ),
            _Columna(
              'Miembros',
              (t) => t.miembros,
              (t) => Text('${t.miembros}'),
              numerica: true,
            ),
            _Columna(
              'Actividades',
              (t) => t.actividades,
              (t) => Text('${t.actividades}'),
              numerica: true,
            ),
            _Columna(
              'Cobrado',
              (t) => t.cobrado,
              (t) => Text(_eur(t.cobrado)),
              numerica: true,
            ),
            _Columna(
              'Gastos',
              (t) => t.gastos,
              (t) => Text(_eur(t.gastos)),
              numerica: true,
            ),
            _Columna('Estado', (t) => t.archivada ? 1 : 0, _estadoTemporada),
            _Columna(
              '',
              null,
              (t) => PopupMenuButton<void Function()>(
                enabled: !_ocupado,
                tooltip: 'Acciones de ${t.nombre}',
                icon: const Icon(Icons.more_horiz),
                onSelected: (accion) => accion(),
                itemBuilder: (_) => [
                  _opcion(
                    () => _gestionarPlantilla(t),
                    Icons.groups_outlined,
                    'Plantilla y cargos',
                  ),
                  _opcion(
                    () => _editarTemporada(t),
                    Icons.edit_outlined,
                    'Editar datos',
                  ),
                  _opcion(
                    () => _cambiarResponsable(t),
                    Icons.swap_horiz,
                    'Cambiar responsable',
                  ),
                  _opcion(
                    () => _archivar(t),
                    t.archivada
                        ? Icons.unarchive_outlined
                        : Icons.archive_outlined,
                    t.archivada ? 'Reactivar' : 'Archivar',
                  ),
                  const PopupMenuDivider(),
                  _opcion(
                    () => _eliminarTemporada(t),
                    Icons.delete_forever_outlined,
                    'Eliminar temporada',
                    peligro: true,
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  });

  PopupMenuItem<void Function()> _opcion(
    void Function() accion,
    IconData icono,
    String texto, {
    bool peligro = false,
  }) {
    final color = peligro ? TemaSquadra.negativo : null;
    return PopupMenuItem(
      value: accion,
      child: Row(
        spacing: 10,
        children: [
          Icon(icono, size: 18, color: color),
          Flexible(
            child: Text(
              texto,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: color),
            ),
          ),
        ],
      ),
    );
  }

  // Actividades ------------------------------------------------------------

  Widget _seccionActividades() => _con(_actividades, (as) {
    final hoy = DateUtils.dateOnly(DateTime.now());
    final visibles = [
      for (final a in as)
        if (switch (_filtro) {
              'proximas' => !a.fecha.isBefore(hoy),
              'pasadas' => a.fecha.isBefore(hoy),
              'partidos' => a.categoria == 'partido',
              _ => true,
            } &&
            _coincide([a.titulo, a.temporada, a.autor]))
          a,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        _Rejilla(
          children: [
            CifraAdmin(
              icono: Icons.event_outlined,
              valor: '${as.length}',
              etiqueta: 'Actividades',
            ),
            CifraAdmin(
              icono: Icons.upcoming_outlined,
              valor: '${as.where((a) => !a.fecha.isBefore(hoy)).length}',
              etiqueta: 'Próximas',
            ),
            CifraAdmin(
              icono: Icons.sports_soccer,
              valor: '${as.where((a) => a.categoria == 'partido').length}',
              etiqueta: 'Partidos',
            ),
            CifraAdmin(
              icono: Icons.fact_check_outlined,
              valor: '${as.where((a) => a.conActa).length}',
              etiqueta: 'Con acta',
            ),
          ],
        ),
        _filtros(const {
          'todas': 'Todas',
          'proximas': 'Próximas',
          'pasadas': 'Pasadas',
          'partidos': 'Partidos',
        }),
        _Tabla<ActividadAdmin>(
          clave: 'actividades',
          filas: visibles,
          columnas: [
            _Columna(
              'Fecha',
              (a) => a.fecha,
              (a) => Text('${_fecha(a.fecha)} ${a.hora}'),
            ),
            _Columna(
              'Actividad',
              (a) => a.titulo.toLowerCase(),
              (a) =>
                  _DosLineas(a.titulo, _categorias[a.categoria] ?? a.categoria),
            ),
            _Columna(
              'Temporada',
              (a) => a.temporada.toLowerCase(),
              (a) => Text(a.temporada),
            ),
            _Columna(
              'Creada por',
              (a) => (a.autor ?? '').toLowerCase(),
              (a) => Text(a.autor ?? '—'),
            ),
            _Columna(
              'Acta',
              (a) => a.conActa ? 1 : 0,
              (a) => a.conActa
                  ? const _Pastilla(
                      'Con acta',
                      TemaSquadra.destacado,
                      icono: Icons.check_circle,
                    )
                  : const Text('—'),
            ),
            _Columna(
              '',
              null,
              (a) => IconButton(
                tooltip: 'Eliminar ${a.titulo}',
                icon: const Icon(
                  Icons.delete_outline,
                  size: 20,
                  color: TemaSquadra.negativo,
                ),
                onPressed: _ocupado ? null : () => _eliminarActividad(a),
              ),
            ),
          ],
        ),
      ],
    );
  });

  // Usuarios ---------------------------------------------------------------

  Widget _seccionUsuarios() => _con(_usuarios, (us) {
    final hace30 = DateTime.now().subtract(const Duration(days: 30));
    bool activo(UsuarioAdmin u) =>
        u.ultimoAcceso != null && u.ultimoAcceso!.isAfter(hace30);
    final visibles = [
      for (final u in us)
        if (switch (_filtro) {
              'activos' => activo(u),
              'bloqueados' => u.bloqueado,
              'eliminados' => u.eliminado,
              _ => true,
            } &&
            _coincide([u.nombre, u.correo]))
          u,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        _Rejilla(
          children: [
            CifraAdmin(
              icono: Icons.group_outlined,
              valor: '${us.where((u) => !u.eliminado).length}',
              etiqueta: 'Cuentas',
            ),
            CifraAdmin(
              icono: Icons.bolt_outlined,
              valor: '${us.where(activo).length}',
              etiqueta: 'Activas en 30 días',
            ),
            CifraAdmin(
              icono: Icons.block,
              valor: '${us.where((u) => u.bloqueado).length}',
              etiqueta: 'Bloqueadas',
            ),
            CifraAdmin(
              icono: Icons.person_off_outlined,
              valor: '${us.where((u) => u.eliminado).length}',
              etiqueta: 'Eliminadas (anonimizadas)',
            ),
          ],
        ),
        _filtros(const {
          'todas': 'Todas',
          'activos': 'Activas en 30 días',
          'bloqueados': 'Bloqueadas',
          'eliminados': 'Eliminadas',
        }),
        _Tabla<UsuarioAdmin>(
          clave: 'usuarios',
          filas: visibles,
          columnas: [
            _Columna(
              'Usuario',
              (u) => u.nombre.toLowerCase(),
              (u) => Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 10,
                children: [_Inicial(u.nombre), _DosLineas(u.nombre, u.correo)],
              ),
            ),
            _Columna('Alta', (u) => u.alta, (u) => Text(_fecha(u.alta))),
            _Columna(
              'Último acceso',
              (u) => u.ultimoAcceso ?? DateTime(0),
              (u) => Text(_fecha(u.ultimoAcceso)),
            ),
            _Columna(
              'Temporadas',
              (u) => u.temporadas,
              (u) => Text('${u.temporadas}'),
              numerica: true,
            ),
            _Columna(
              'Estado',
              (u) => u.eliminado
                  ? 3
                  : u.bloqueado
                  ? 2
                  : u.superadmin
                  ? 0
                  : 1,
              (u) => Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  if (u.superadmin)
                    const _Pastilla(
                      'Administrador',
                      TemaSquadra.accion,
                      icono: Icons.shield_outlined,
                    ),
                  if (u.eliminado)
                    const _Pastilla(
                      'Eliminada',
                      TemaSquadra.tenue,
                      icono: Icons.person_off_outlined,
                    )
                  else if (u.bloqueado)
                    const _Pastilla(
                      'Bloqueada',
                      TemaSquadra.negativo,
                      icono: Icons.block,
                    )
                  else if (!u.superadmin)
                    const _Pastilla(
                      'Activa',
                      TemaSquadra.destacado,
                      icono: Icons.check_circle,
                    ),
                ],
              ),
            ),
            _Columna(
              '',
              null,
              (u) => u.eliminado
                  ? const SizedBox(width: 40)
                  : PopupMenuButton<void Function()>(
                      enabled: !_ocupado,
                      tooltip: 'Acciones de ${u.nombre}',
                      icon: const Icon(Icons.more_horiz),
                      onSelected: (accion) => accion(),
                      itemBuilder: (_) => [
                        _opcion(
                          () => _renombrar(u),
                          Icons.badge_outlined,
                          'Cambiar nombre',
                        ),
                        _opcion(
                          () => _cerrarSesiones(u),
                          Icons.logout,
                          'Cerrar sesiones',
                        ),
                        _opcion(
                          () => _darSuperadmin(u),
                          Icons.shield_outlined,
                          u.superadmin
                              ? 'Quitar administrador'
                              : 'Hacer administrador',
                        ),
                        if (!u.superadmin) ...[
                          _opcion(
                            () => _bloquear(u),
                            u.bloqueado ? Icons.lock_open : Icons.block,
                            u.bloqueado ? 'Desbloquear' : 'Bloquear',
                          ),
                          const PopupMenuDivider(),
                          _opcion(
                            () => _eliminarUsuario(u),
                            Icons.delete_forever_outlined,
                            'Eliminar cuenta',
                            peligro: true,
                          ),
                        ],
                      ],
                    ),
            ),
          ],
        ),
      ],
    );
  });

  // Pagos ------------------------------------------------------------------

  static const _colorEstado = {
    'confirmado': (TemaSquadra.destacado, Icons.check_circle),
    'pendiente': (TemaSquadra.accion, Icons.schedule),
    'rechazado': (TemaSquadra.negativo, Icons.cancel),
    'cancelado': (TemaSquadra.tenue, Icons.remove_circle_outline),
    'anulado': (TemaSquadra.negativo, Icons.undo),
  };

  Widget _seccionPagos() => _con(_pagos, (ps) {
    final visibles = [
      for (final p in ps)
        if ((_filtro == 'todas' || p.estado == _filtro) &&
            _coincide([p.temporada, p.pagador, p.concepto]))
          p,
    ];
    int suma(String estado) =>
        ps.where((p) => p.estado == estado).fold(0, (s, p) => s + p.importe);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        _Rejilla(
          children: [
            CifraAdmin(
              icono: Icons.check_circle_outline,
              valor: _eur(suma('confirmado')),
              etiqueta: 'Confirmado',
            ),
            CifraAdmin(
              icono: Icons.schedule,
              valor: _eur(suma('pendiente')),
              etiqueta:
                  'Pendiente · ${ps.where((p) => p.estado == 'pendiente').length} pagos',
            ),
            CifraAdmin(
              icono: Icons.undo,
              valor: _eur(suma('anulado')),
              etiqueta: 'Anulado',
            ),
            CifraAdmin(
              icono: Icons.receipt_long_outlined,
              valor: '${ps.length}',
              etiqueta: 'Pagos registrados',
            ),
          ],
        ),
        const Row(
          spacing: 8,
          children: [
            Icon(Icons.gavel, size: 16, color: TemaSquadra.tenue),
            Expanded(
              child: Text(
                'Solo lectura: los pagos con recibo se conservan 6 años '
                '(Código de Comercio, art. 30) y la base de datos impide borrarlos.',
                style: TextStyle(fontSize: 12, color: TemaSquadra.tenue),
              ),
            ),
          ],
        ),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _filtros({'todas': 'Todos', ..._estadosPago}),
            OutlinedButton.icon(
              onPressed: visibles.isEmpty
                  ? null
                  : () => _exportarPagos(visibles),
              icon: const Icon(Icons.download, size: 18),
              label: const Text('Exportar CSV'),
            ),
          ],
        ),
        _Tabla<PagoAdmin>(
          clave: 'pagos',
          filas: visibles,
          columnas: [
            _Columna('Fecha', (p) => p.fecha, (p) => Text(_fecha(p.fecha))),
            _Columna(
              'Temporada',
              (p) => p.temporada.toLowerCase(),
              (p) => Text(p.temporada),
            ),
            _Columna(
              'Pagador',
              (p) => p.pagador.toLowerCase(),
              (p) => Text(p.pagador),
            ),
            _Columna(
              'Concepto',
              (p) => p.concepto.toLowerCase(),
              (p) => ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 220),
                child: Text(p.concepto, overflow: TextOverflow.ellipsis),
              ),
            ),
            _Columna(
              'Método',
              (p) => p.metodo,
              (p) => Text(_metodos[p.metodo] ?? p.metodo),
            ),
            _Columna(
              'Importe',
              (p) => p.importe,
              (p) => Text(_eur(p.importe)),
              numerica: true,
            ),
            _Columna('Estado', (p) => p.estado, (p) {
              final (color, icono) =
                  _colorEstado[p.estado] ?? (TemaSquadra.tenue, Icons.circle);
              return _Pastilla(
                _estadosPago[p.estado] ?? p.estado,
                color,
                icono: icono,
              );
            }),
          ],
        ),
      ],
    );
  });

  // Registro ---------------------------------------------------------------

  String _hora(DateTime f) =>
      '${_fecha(f)} ${MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(f.toLocal()), alwaysUse24HourFormat: true)}';

  Widget _seccionRegistro() => _con(_registro, (rs) {
    final visibles = [
      for (final r in rs)
        if (_coincide([r.admin, r.accion, r.objetivo, r.detalle])) r,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        const Text(
          'Cada acción del panel queda anotada con quién la hizo y cuándo. '
          'El registro no se puede editar desde la app.',
          style: TextStyle(color: TemaSquadra.tenue),
        ),
        _Tabla<AccionAdmin>(
          clave: 'registro',
          filas: visibles,
          columnas: [
            _Columna('Fecha', (r) => r.fecha, (r) => Text(_hora(r.fecha))),
            _Columna('Administrador', (r) => r.admin, (r) => Text(r.admin)),
            _Columna('Acción', (r) => r.accion, (r) => Text(r.accion)),
            _Columna(
              'Sobre',
              (r) => r.objetivo ?? '',
              (r) => Text(r.objetivo ?? '—'),
            ),
            _Columna(
              'Detalle',
              (r) => r.detalle ?? '',
              (r) => Text(r.detalle ?? '—'),
            ),
          ],
        ),
      ],
    );
  });

  // Sistema ----------------------------------------------------------------

  Widget _seccionSistema() => _con(_sistema, (s) {
    final tareas = s['tareas'] as List;
    final almacen = s['almacenamiento'] as List;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        _Rejilla(
          children: [
            CifraAdmin(
              icono: Icons.schedule_send_outlined,
              valor: '${tareas.length}',
              etiqueta: 'Tareas programadas',
            ),
            CifraAdmin(
              icono: Icons.notifications_outlined,
              valor: '${s['dispositivos_push']}',
              etiqueta: 'Dispositivos con avisos',
            ),
            CifraAdmin(
              icono: Icons.outbox_outlined,
              valor: '${s['cola_push']}',
              etiqueta: 'Avisos en cola',
            ),
            CifraAdmin(
              icono: Icons.mark_email_unread_outlined,
              valor: '${s['recibos_sin_enviar']}',
              etiqueta: 'Recibos por enviar',
            ),
          ],
        ),
        TarjetaPanel(
          titulo: 'Tareas programadas (pg_cron)',
          nota: 'Ejecuciones de las últimas 24 horas',
          child: _TablaSimple(
            columnas: const [
              'Tarea',
              'Programa',
              'Última ejecución',
              'Correctas',
              'Fallos',
              'Estado',
            ],
            numericas: const {3, 4},
            filas: [
              for (final t in tareas)
                [
                  Text(t['nombre'] as String),
                  Text(
                    t['programa'] as String,
                    style: const TextStyle(fontFeatures: TemaSquadra.cifras),
                  ),
                  Text(
                    t['ultima'] == null
                        ? '—'
                        : _hora(DateTime.parse(t['ultima'] as String)),
                  ),
                  Text('${t['ok_24h']}'),
                  Text('${t['fallos_24h']}'),
                  if (t['activa'] != true)
                    const _Pastilla(
                      'Pausada',
                      TemaSquadra.tenue,
                      icono: Icons.pause,
                    )
                  else if (t['ultimo_estado'] == 'failed')
                    const _Pastilla(
                      'Falló',
                      TemaSquadra.negativo,
                      icono: Icons.error_outline,
                    )
                  else
                    const _Pastilla(
                      'Correcta',
                      TemaSquadra.destacado,
                      icono: Icons.check_circle,
                    ),
                ],
            ],
          ),
        ),
        TarjetaPanel(
          titulo: 'Almacenamiento',
          nota: 'Tamaño por bucket de Supabase Storage (archivos)',
          child: BarrasReparto(
            valores: {
              for (final b in almacen) b['bucket'] as String: b['bytes'] as num,
            },
            formato: _bytes,
            nombres: {
              for (final b in almacen)
                b['bucket'] as String: '${b['bucket']} (${b['archivos']})',
            },
          ),
        ),
      ],
    );
  });
}

// Piezas ---------------------------------------------------------------------

class _Menu extends StatelessWidget {
  const _Menu({
    required this.actual,
    required this.alElegir,
    required this.alSalir,
  });
  final _Seccion actual;
  final ValueChanged<_Seccion> alElegir;
  final VoidCallback alSalir;

  @override
  Widget build(BuildContext context) => Material(
    color: TemaSquadra.barraNoche,
    child: SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: Text(
              'SQUADRA',
              style: TextStyle(
                fontFamily: TemaSquadra.titular,
                fontSize: 24,
                letterSpacing: 1,
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Text(
              'Administrador',
              style: TextStyle(fontSize: 12, color: TemaSquadra.accion),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              'PANEL',
              style: TextStyle(
                fontSize: 11,
                color: TemaSquadra.tenue,
                letterSpacing: 1,
              ),
            ),
          ),
          for (final s in _Seccion.values)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
              child: ListTile(
                dense: true,
                selected: s == actual,
                selectedColor: TemaSquadra.accion,
                selectedTileColor: TemaSquadra.acentoSuave,
                tileColor: Colors.transparent,
                iconColor: TemaSquadra.icono,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                ),
                leading: Icon(s.icono, size: 20),
                title: Text(s.titulo),
                onTap: () => alElegir(s),
              ),
            ),
          const Spacer(),
          const Divider(height: 1),
          ListTile(
            dense: true,
            leading: const Icon(Icons.arrow_back, size: 20),
            title: const Text('Volver a la app'),
            onTap: alSalir,
          ),
        ],
      ),
    ),
  );
}

/// Rejilla adaptable de cifras: hasta cuatro por fila, de 220 px como mínimo.
class _Rejilla extends StatelessWidget {
  const _Rejilla({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, m) {
      final columnas = (m.maxWidth / 220).floor().clamp(1, 4);
      final ancho = (m.maxWidth - 12 * (columnas - 1)) / columnas;
      return Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [for (final c in children) SizedBox(width: ancho, child: c)],
      );
    },
  );
}

/// Tarjetas en fila en pantallas anchas y en columna en estrechas.
class _Fila extends StatelessWidget {
  const _Fila({required this.children, required this.flex});
  final List<Widget> children;
  final List<int> flex;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, m) => m.maxWidth < 900
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: children,
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 16,
            children: [
              for (final (i, c) in children.indexed)
                Expanded(flex: flex[i], child: c),
            ],
          ),
  );
}

class _Columna<T> {
  const _Columna(this.titulo, this.orden, this.celda, {this.numerica = false});
  final String titulo;
  final Comparable<Object> Function(T)? orden;
  final Widget Function(T) celda;
  final bool numerica;
}

/// Tabla paginada con orden por columna.
class _Tabla<T> extends StatefulWidget {
  const _Tabla({
    required this.clave,
    required this.filas,
    required this.columnas,
  });
  final String clave;
  final List<T> filas;
  final List<_Columna<T>> columnas;

  @override
  State<_Tabla<T>> createState() => _TablaState<T>();
}

class _TablaState<T> extends State<_Tabla<T>> {
  int? _columna;
  bool _ascendente = true;

  @override
  Widget build(BuildContext context) {
    final filas = [...widget.filas];
    final orden = _columna == null ? null : widget.columnas[_columna!].orden;
    if (orden != null) {
      filas.sort(
        (a, b) => _ascendente
            ? orden(a).compareTo(orden(b))
            : orden(b).compareTo(orden(a)),
      );
    }
    if (filas.isEmpty) {
      return const TarjetaPanel(
        titulo: 'Sin resultados',
        child: Text(
          'No hay nada que coincida con la búsqueda o el filtro.',
          style: TextStyle(color: TemaSquadra.tenue),
        ),
      );
    }
    return Theme(
      data: Theme.of(context).copyWith(
        cardTheme: const CardThemeData(
          color: TemaSquadra.superficie,
          margin: EdgeInsets.zero,
          elevation: 0,
        ),
        dividerColor: TemaSquadra.borde,
      ),
      child: PaginatedDataTable(
        key: PageStorageKey(widget.clave),
        rowsPerPage: filas.length < 10 ? filas.length : 10,
        showFirstLastButtons: true,
        sortColumnIndex: _columna,
        sortAscending: _ascendente,
        headingRowColor: const WidgetStatePropertyAll(TemaSquadra.elevada),
        columnSpacing: 28,
        dataRowMaxHeight: 60,
        columns: [
          for (final (i, c) in widget.columnas.indexed)
            DataColumn(
              label: Text(
                c.titulo,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              numeric: c.numerica,
              onSort: c.orden == null
                  ? null
                  : (_, asc) => setState(() {
                      _columna = i;
                      _ascendente = asc;
                    }),
            ),
        ],
        source: _Fuente(filas, widget.columnas),
      ),
    );
  }
}

class _Fuente<T> extends DataTableSource {
  _Fuente(this.filas, this.columnas);
  final List<T> filas;
  final List<_Columna<T>> columnas;

  @override
  DataRow? getRow(int i) => i >= filas.length
      ? null
      : DataRow(cells: [for (final c in columnas) DataCell(c.celda(filas[i]))]);

  @override
  bool get isRowCountApproximate => false;
  @override
  int get rowCount => filas.length;
  @override
  int get selectedRowCount => 0;
}

/// Tabla corta sin paginar, para dentro de una tarjeta.
class _TablaSimple extends StatelessWidget {
  const _TablaSimple({
    required this.columnas,
    required this.filas,
    this.numericas = const {},
  });
  final List<String> columnas;
  final List<List<Widget>> filas;
  final Set<int> numericas;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, m) => SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: ConstrainedBox(
        constraints: BoxConstraints(minWidth: m.maxWidth),
        child: _tabla(),
      ),
    ),
  );

  Widget _tabla() => DataTable(
    columnSpacing: 24,
    headingRowHeight: 36,
    dataRowMinHeight: 40,
    dataRowMaxHeight: 48,
    columns: [
      for (final (i, c) in columnas.indexed)
        DataColumn(
          label: Text(
            c,
            style: const TextStyle(fontSize: 12, color: TemaSquadra.tenue),
          ),
          numeric: numericas.contains(i),
        ),
    ],
    rows: [
      for (final f in filas) DataRow(cells: [for (final c in f) DataCell(c)]),
    ],
  );
}

class _Pastilla extends StatelessWidget {
  const _Pastilla(this.texto, this.color, {this.icono});
  final String texto;
  final Color color;
  final IconData? icono;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: color.withValues(alpha: .14),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        if (icono != null) Icon(icono, size: 13, color: color),
        Text(
          texto,
          style: TextStyle(
            fontSize: 12,
            color: color,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}

class _Inicial extends StatelessWidget {
  const _Inicial(this.nombre);
  final String nombre;

  @override
  Widget build(BuildContext context) {
    final (fondo, tinta) = TemaSquadra.tonoPersona(nombre);
    return CircleAvatar(
      radius: 16,
      backgroundColor: fondo,
      child: Text(
        nombre.isEmpty ? '?' : nombre.characters.first.toUpperCase(),
        style: TextStyle(color: tinta, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _DosLineas extends StatelessWidget {
  const _DosLineas(this.arriba, this.abajo);
  final String arriba, abajo;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    mainAxisAlignment: MainAxisAlignment.center,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(arriba, style: const TextStyle(fontWeight: FontWeight.w600)),
      Text(
        abajo,
        style: const TextStyle(fontSize: 12, color: TemaSquadra.tenue),
      ),
    ],
  );
}

class _Elemento extends StatelessWidget {
  const _Elemento({
    required this.icono,
    required this.titulo,
    required this.detalle,
  });
  final IconData icono;
  final String titulo, detalle;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      spacing: 12,
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: TemaSquadra.elevada,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icono, size: 18, color: TemaSquadra.accion),
        ),
        Expanded(child: _DosLineas(titulo, detalle)),
      ],
    ),
  );
}

class _DialogoBorrado extends StatefulWidget {
  const _DialogoBorrado({required this.titulo, required this.texto});
  final String titulo, texto;

  @override
  State<_DialogoBorrado> createState() => _DialogoBorradoState();
}

class _DialogoBorradoState extends State<_DialogoBorrado> {
  bool _listo = false;

  @override
  Widget build(BuildContext context) => AlertDialog(
    icon: const Icon(Icons.warning_amber_rounded, color: TemaSquadra.negativo),
    title: Text(widget.titulo),
    content: SizedBox(
      width: 440,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(widget.texto),
          TextField(
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Escribe ELIMINAR para confirmar',
            ),
            onChanged: (v) => setState(() => _listo = v.trim() == 'ELIMINAR'),
          ),
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: TemaSquadra.negativo,
          foregroundColor: TemaSquadra.superficie,
        ),
        onPressed: _listo ? () => Navigator.pop(context, true) : null,
        child: const Text('Eliminar'),
      ),
    ],
  );
}

typedef _DatosTemporada = ({
  String nombre,
  String equipo,
  String sede,
  DateTime inicio,
  DateTime fin,
  String? descripcion,
});

class _DialogoTemporada extends StatefulWidget {
  const _DialogoTemporada({required this.temporada});
  final TemporadaAdmin temporada;

  @override
  State<_DialogoTemporada> createState() => _DialogoTemporadaState();
}

class _DialogoTemporadaState extends State<_DialogoTemporada> {
  final _formulario = GlobalKey<FormState>();
  late final _nombre = TextEditingController(text: widget.temporada.nombre);
  late final _equipo = TextEditingController(text: widget.temporada.equipo);
  late final _sede = TextEditingController(text: widget.temporada.sede);
  late final _descripcion = TextEditingController(
    text: widget.temporada.descripcion ?? '',
  );
  late DateTime _inicio = widget.temporada.inicio;
  late DateTime _fin = widget.temporada.fin;

  @override
  void dispose() {
    for (final c in [_nombre, _equipo, _sede, _descripcion]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _elegir(bool inicio) async {
    final dia = await showDatePicker(
      context: context,
      initialDate: inicio ? _inicio : _fin,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (dia == null) return;
    setState(() => inicio ? _inicio = dia : _fin = dia);
  }

  Widget _campo(TextEditingController c, String etiqueta, {int tope = 120}) =>
      TextFormField(
        controller: c,
        maxLength: tope,
        decoration: InputDecoration(labelText: etiqueta, counterText: ''),
        validator: (v) =>
            (v ?? '').trim().isEmpty ? 'Escribe $etiqueta'.toLowerCase() : null,
      );

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Editar temporada'),
    content: SizedBox(
      width: 460,
      child: Form(
        key: _formulario,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            _campo(_nombre, 'Nombre'),
            _campo(_equipo, 'Equipo'),
            _campo(_sede, 'Sede'),
            Row(
              spacing: 12,
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _elegir(true),
                    icon: const Icon(Icons.event, size: 18),
                    label: Text('Inicio ${_fecha(_inicio)}'),
                  ),
                ),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _elegir(false),
                    icon: const Icon(Icons.event, size: 18),
                    label: Text('Fin ${_fecha(_fin)}'),
                  ),
                ),
              ],
            ),
            if (_fin.isBefore(_inicio))
              const Text(
                'La fecha de fin no puede ser anterior al inicio.',
                style: TextStyle(color: TemaSquadra.negativo),
              ),
            TextFormField(
              controller: _descripcion,
              maxLength: 1000,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Descripción'),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        onPressed: _fin.isBefore(_inicio)
            ? null
            : () {
                if (!_formulario.currentState!.validate()) return;
                Navigator.pop<_DatosTemporada>(context, (
                  nombre: _nombre.text.trim(),
                  equipo: _equipo.text.trim(),
                  sede: _sede.text.trim(),
                  inicio: _inicio,
                  fin: _fin,
                  descripcion: _descripcion.text.trim(),
                ));
              },
        child: const Text('Guardar'),
      ),
    ],
  );
}
