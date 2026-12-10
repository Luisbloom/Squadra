import 'package:flutter/material.dart';
import 'package:squadra/admin/graficas_admin.dart';
import 'package:squadra/admin/servicio_admin.dart';
import 'package:squadra/comun/fecha.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/gastos/reparto.dart';
import 'package:squadra/tema/marco_club.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Todas las temporadas y todos los usuarios de Squadra, para el super admin.
class PanelAdmin extends StatefulWidget {
  const PanelAdmin({super.key, required this.servicio});
  final ServicioAdmin servicio;

  @override
  State<PanelAdmin> createState() => _PanelAdminState();
}

class _PanelAdminState extends State<PanelAdmin> {
  late Future<(Map<String, dynamic>, List<TemporadaAdmin>, List<UsuarioAdmin>)>
  _datos = _leer();
  bool _ocupado = false;
  String? _aviso;

  Future<(Map<String, dynamic>, List<TemporadaAdmin>, List<UsuarioAdmin>)>
  _leer() async {
    final cifras = widget.servicio.estadisticas();
    final temporadas = widget.servicio.temporadas();
    final usuarios = widget.servicio.usuarios();
    return (await cifras, await temporadas, await usuarios);
  }

  String _mensaje(Object causa) => causa is PostgrestException
      ? causa.message
      : interpretarErrorCuenta(causa).mensaje;

  Future<void> _hacer(Future<void> Function() accion, String hecho) async {
    setState(() {
      _ocupado = true;
      _aviso = null;
    });
    try {
      await accion();
      _aviso = hecho;
      _datos = _leer();
    } catch (causa) {
      _aviso = _mensaje(causa);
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
      () => widget.servicio.archivar(t.id, archivar),
      archivar ? 'Temporada archivada.' : 'Temporada reactivada.',
    );
  }

  Future<void> _cambiarResponsable(TemporadaAdmin t) async {
    final List<MiembroAdmin> miembros;
    try {
      miembros = await widget.servicio.miembros(t.id);
    } catch (causa) {
      setState(() => _aviso = _mensaje(causa));
      return;
    }
    if (!mounted) return;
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
              child: Text('${m.nombre} · ${m.cargo}'),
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
      () => widget.servicio.cambiarResponsable(t.id, elegido.id),
      'Responsable cambiado.',
    );
  }

  @override
  Widget build(BuildContext context) => MarcoClub(
    titulo: 'Administración',
    descripcion: 'Estadísticas, temporadas y usuarios de Squadra',
    alVolver: () => Navigator.maybePop(context),
    etiquetaVolver: 'Volver a mi perfil',
    child: FutureBuilder(
      future: _datos,
      builder: (context, respuesta) {
        if (respuesta.hasError) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_mensaje(respuesta.error!)),
              TextButton.icon(
                onPressed: () => setState(() => _datos = _leer()),
                icon: const Icon(Icons.refresh),
                label: const Text('Reintentar'),
              ),
            ],
          );
        }
        final datos = respuesta.data;
        if (datos == null) {
          return const LinearProgressIndicator(semanticsLabel: 'Cargando');
        }
        final (cifras, temporadas, usuarios) = datos;
        String n(num v) => '$v';
        String eur(num v) => euros(v.toInt());
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_ocupado) const LinearProgressIndicator(),
            if (_aviso != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Semantics(liveRegion: true, child: Text(_aviso!)),
              ),
            const TituloHoja('Resumen', tamano: 24),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                CifraAdmin('${cifras['usuarios']}', 'usuarios'),
                CifraAdmin('${cifras['activos_30d']}', 'activos en 30 días'),
                CifraAdmin(
                  '${cifras['temporadas_activas']}',
                  'temporadas activas · ${cifras['temporadas_archivadas']} archivadas',
                ),
                CifraAdmin('${cifras['actividades']}', 'actividades'),
                CifraAdmin(
                  '${cifras['partidos_jugados']}',
                  'partidos con acta',
                ),
                CifraAdmin('${cifras['documentos']}', 'documentos'),
                CifraAdmin(
                  eur(cifras['cobrado_tarjeta'] as num),
                  'cobrado con tarjeta',
                ),
                CifraAdmin(eur(cifras['gastos'] as num), 'en gastos'),
              ],
            ),
            const SizedBox(height: 20),
            ColumnasMes(
              titulo: 'Altas de usuarios',
              serie: cifras['altas_por_mes'] as List,
              formato: n,
            ),
            const SizedBox(height: 20),
            ColumnasMes(
              titulo: 'Cobros confirmados',
              serie: cifras['cobros_por_mes'] as List,
              formato: eur,
            ),
            const SizedBox(height: 20),
            ColumnasMes(
              titulo: 'Actividades en la agenda',
              serie: cifras['actividades_por_mes'] as List,
              formato: n,
            ),
            const SizedBox(height: 20),
            BarrasReparto(
              titulo: 'Miembros por cargo',
              valores: Map<String, dynamic>.from(cifras['cargos'] as Map),
              formato: n,
              nombres: const {
                'responsable': 'Responsable',
                'entrenador': 'Entrenador',
                'capitan': 'Capitán',
                'jugador': 'Jugador',
              },
            ),
            const SizedBox(height: 20),
            BarrasReparto(
              titulo: 'Cobrado por método',
              valores: Map<String, dynamic>.from(cifras['metodos'] as Map),
              formato: eur,
              nombres: const {
                'tarjeta': 'Tarjeta',
                'bizum': 'Bizum',
                'efectivo': 'Efectivo',
                'transferencia': 'Transferencia',
              },
            ),
            const SizedBox(height: 24),
            TituloHoja('Temporadas (${temporadas.length})', tamano: 24),
            for (final t in temporadas)
              _Fila(
                titulo: t.nombre,
                detalle:
                    '${t.equipo} · ${t.responsable ?? 'sin responsable'}'
                    ' · ${t.miembros} miembros',
                pastilla: t.archivada ? 'Archivada' : null,
                acciones: PopupMenuButton<void Function()>(
                  enabled: !_ocupado,
                  tooltip: 'Acciones de ${t.nombre}',
                  onSelected: (accion) => accion(),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: () => _archivar(t),
                      child: Text(t.archivada ? 'Reactivar' : 'Archivar'),
                    ),
                    PopupMenuItem(
                      value: () => _cambiarResponsable(t),
                      child: const Text('Cambiar responsable'),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 24),
            TituloHoja('Usuarios (${usuarios.length})', tamano: 24),
            for (final u in usuarios)
              _Fila(
                titulo: u.nombre,
                detalle:
                    '${u.correo} · ${u.temporadas} temporadas · '
                    'alta ${mostrarFecha(u.alta.toLocal())} · último acceso '
                    '${u.ultimoAcceso == null ? 'nunca' : mostrarFecha(u.ultimoAcceso!.toLocal())}',
                pastilla: u.superadmin ? 'Super admin' : null,
              ),
          ],
        );
      },
    ),
  );
}

class _Fila extends StatelessWidget {
  const _Fila({
    required this.titulo,
    required this.detalle,
    this.pastilla,
    this.acciones,
  });
  final String titulo, detalle;
  final String? pastilla;
  final Widget? acciones;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 9),
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: TemaSquadra.borde)),
    ),
    child: Row(
      spacing: 10,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(titulo, style: const TextStyle(fontWeight: FontWeight.w700)),
              Text(
                detalle,
                style: const TextStyle(fontSize: 13, color: TemaSquadra.tenue),
              ),
            ],
          ),
        ),
        if (pastilla != null) PastillaSquadra(pastilla!),
        ?acciones,
      ],
    ),
  );
}
