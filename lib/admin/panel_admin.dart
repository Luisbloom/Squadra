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

/// Administración de toda la plataforma, solo para el super admin: menú
/// lateral, cifras, gráficas, tablas con búsqueda y orden, y acciones que
/// quedan en el registro.
class PanelAdmin extends StatefulWidget {
  const PanelAdmin({super.key, required this.servicio});
  final ServicioAdmin servicio;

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
    _sistema = _s.sistema()..ignore();
  }

  void _ir(_Seccion s) => setState(() {
    _seccion = s;
    _filtro = 'todas';
    _busqueda.clear();
  });

  String _mensaje(Object causa) => causa is PostgrestException
      ? causa.message
      : interpretarErrorCuenta(causa).mensaje;

  void _avisar(String texto) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  Future<void> _hacer(Future<void> Function() accion, String hecho) async {
    setState(() => _ocupado = true);
    try {
      await accion();
      _avisar(hecho);
      _recargar();
    } catch (causa) {
      _avisar(_mensaje(causa));
    }
    if (mounted) setState(() => _ocupado = false);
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

  Future<void> _verMiembros(TemporadaAdmin t) async {
    final miembros = await _leerMiembros(t);
    if (miembros == null || !mounted) return;
    await showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (context) => AlertDialog(
        title: Text('Plantilla de «${t.nombre}»'),
        content: SizedBox(
          width: 420,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final m in miembros)
                ListTile(
                  dense: true,
                  leading: _Inicial(m.nombre),
                  title: Text(m.nombre),
                  trailing: _Pastilla(
                    _cargos[m.cargo] ?? m.cargo,
                    m.cargo == 'responsable'
                        ? TemaSquadra.accion
                        : TemaSquadra.tenue,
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
                  PopupMenuItem(
                    value: () => _verMiembros(t),
                    child: const Text('Ver plantilla'),
                  ),
                  PopupMenuItem(
                    value: () => _cambiarResponsable(t),
                    child: const Text('Cambiar responsable'),
                  ),
                  PopupMenuItem(
                    value: () => _archivar(t),
                    child: Text(t.archivada ? 'Reactivar' : 'Archivar'),
                  ),
                ],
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
                      'Super admin',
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
              (u) => u.eliminado || u.superadmin
                  ? const SizedBox(width: 40)
                  : IconButton(
                      tooltip: u.bloqueado
                          ? 'Desbloquear a ${u.nombre}'
                          : 'Bloquear a ${u.nombre}',
                      icon: Icon(
                        u.bloqueado ? Icons.lock_open : Icons.block,
                        size: 20,
                      ),
                      onPressed: _ocupado ? null : () => _bloquear(u),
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
              'Super admin',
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
