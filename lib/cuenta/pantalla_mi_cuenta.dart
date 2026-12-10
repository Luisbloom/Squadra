import 'package:squadra/admin/verificacion_admin.dart';
import 'package:squadra/admin/servicio_admin.dart';
import 'package:squadra/cuenta/interruptor_verificacion.dart';
import 'package:squadra/cuenta/avisos_push.dart';
import 'package:squadra/temporadas/marco_temporadas.dart';
import 'package:squadra/cuenta/encuadrar_foto.dart';
import 'package:squadra/cuenta/servicio_foto.dart';
import 'package:squadra/cuenta/textos_legales.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';
import 'package:squadra/plantilla/carta_jugador.dart';
import 'package:squadra/plantilla/compartir_carta.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:squadra/cuenta/formulario_acceso.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/tema/marco_club.dart';

class PantallaMiCuenta extends StatefulWidget {
  const PantallaMiCuenta({
    super.key,
    required this.sesion,
    required this.servicio,
    required this.alCaducar,
    this.servicioTemporadas,
    this.servicioEquipo,
    this.servicioFoto,
    this.servicioAvisos,
    this.servicioAdmin,
    this.elegirFoto = elegirFotoDePerfil,
    this.abrirEnlace = launchUrl,
  });
  final SesionCuenta sesion;
  final ServicioCuenta servicio;
  final VoidCallback alCaducar;
  final ServicioTemporadas? servicioTemporadas;
  final ServicioEquipo? servicioEquipo;
  final ServicioFoto? servicioFoto;
  final ServicioAvisos? servicioAvisos;
  final ServicioAdmin? servicioAdmin;
  final Future<Uint8List?> Function(BuildContext) elegirFoto;
  final Future<bool> Function(Uri) abrirEnlace;

  @override
  State<PantallaMiCuenta> createState() => _PantallaMiCuentaState();
}

class _PantallaMiCuentaState extends State<PantallaMiCuenta> {
  final _nombre = TextEditingController();
  final _formulario = GlobalKey<FormState>();
  bool _cargando = true;
  bool _guardando = false;
  String? _errorCarga;
  String? _aviso;
  String _nombreGuardado = '';
  bool _leyendoFoto = true;
  bool _falloLecturaFoto = false;
  String? _revisionFoto, _mensajeFoto;
  Uint8List? _fotoActual, _fotoPendiente;
  ServicioFoto get _fotos => widget.servicioFoto ?? FotosSupabase();
  late final ServicioAvisos _avisos =
      widget.servicioAvisos ?? avisosDeLaPlataforma();
  int _peticion = 0;
  late final Future<List<Temporada>> _listado =
      (widget.servicioTemporadas ?? TemporadasSupabase()).listar(
        widget.sesion.id,
      );
  late final Future<_Perfil> _inicial = _leerPerfil();
  late Future<_Perfil> _perfil = _inicial;
  late final ServicioAdmin? _admin = (() {
    try {
      return widget.servicioAdmin ?? AdminSupabase();
    } catch (_) {
      return null; // Sin Supabase inicializado (tests): no hay panel.
    }
  })();
  // Solo decide si se enseña el botón; cada función del panel lo comprueba.
  late final Future<bool> _soyAdmin = (() async {
    try {
      return await _admin?.soySuperadmin() ?? false;
    } catch (_) {
      return false;
    }
  })();

  /// Tus temporadas y tu carta en [temporada] (por defecto, la primera
  /// activa). Acompañan al formulario: si no se pueden leer, la pantalla sigue
  /// sirviendo para editar y salir.
  Future<_Perfil> _leerPerfil([String? temporada]) async {
    final id = widget.sesion.id;
    final temporadas = await _listado;
    final activa =
        temporadas.where((t) => t.id == temporada).firstOrNull ??
        temporadas.where((t) => !t.archivada).firstOrNull ??
        temporadas.firstOrNull;
    if (activa == null) {
      return (temporadas: temporadas, carta: null, en: null, cifras: false);
    }
    try {
      final equipo = widget.servicioEquipo ?? EquipoSupabase();
      final miembros = equipo.miembros(id, activa.id)..ignore();
      // Sin estadísticas la carta sigue saliendo, en plata, pero no se
      // comparte: el póster enseñaría ceros como si fueran reales.
      var cifras = true;
      final estadisticas = Future.sync(() => equipo.estadisticas(id, activa.id))
          .then(
            (v) => v,
            onError: (_) {
              cifras = false;
              return const <String, EstadisticasCarta>{};
            },
          );
      final mia = cartasDelEquipo(
        await miembros,
        estadisticas: await estadisticas,
      ).where((c) => c.$1.usuarioId == id).firstOrNull;
      return (temporadas: temporadas, carta: mia, en: activa, cifras: cifras);
    } catch (_) {
      return (temporadas: temporadas, carta: null, en: activa, cifras: false);
    }
  }

  @override
  void initState() {
    super.initState();
    _cargar();
    _cargarFoto();
  }

  @override
  void dispose() {
    _nombre.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    final peticion = ++_peticion;
    setState(() {
      _errorCarga = null;
      _aviso = null;
      _cargando = true;
    });
    final id = widget.sesion.id;
    try {
      final nombre = await widget.servicio.leerNombre(id);
      if (!mounted || peticion != _peticion) return;
      _nombre.text = _nombreGuardado = nombre;
    } catch (causa) {
      if (!mounted || peticion != _peticion) return;
      final error = interpretarErrorCuenta(causa);
      if (error is SesionCaducada) {
        widget.alCaducar();
        return;
      }
      _errorCarga = error.mensaje;
    }
    if (mounted && peticion == _peticion) setState(() => _cargando = false);
  }

  Future<void> _cargarFoto() async {
    final cuenta = widget.sesion.id;
    setState(() {
      _leyendoFoto = true;
      _falloLecturaFoto = false;
      _mensajeFoto = null;
    });
    try {
      final fotos = _fotos;
      final revision = await fotos.revision(cuenta);
      final bytes = revision == null
          ? null
          : await fotos.leer(cuenta, revision);
      if (!mounted) return;
      setState(() {
        _revisionFoto = revision;
        _fotoActual = bytes;
      });
    } catch (causa) {
      if (!mounted) return;
      if (interpretarErrorCuenta(causa) is SesionCaducada) {
        widget.alCaducar();
        return;
      }
      setState(() {
        _falloLecturaFoto = true;
        _mensajeFoto = 'No se pudo cargar tu foto.';
      });
    } finally {
      if (mounted) setState(() => _leyendoFoto = false);
    }
  }

  Future<void> _cambiarFoto({bool reintentar = false}) async {
    if (_guardando) return;
    setState(() {
      _guardando = true;
      _mensajeFoto = null;
    });
    try {
      final bytes = reintentar
          ? _fotoPendiente
          : await widget.elegirFoto(context);
      if (!mounted || bytes == null) return;
      setState(() {
        _fotoPendiente = bytes;
        _mensajeFoto = 'Guardando foto…';
      });
      final revision = await _fotos.guardar(widget.sesion.id, bytes);
      if (!mounted) return;
      setState(() {
        _revisionFoto = revision;
        _fotoActual = bytes;
        _fotoPendiente = null;
        _falloLecturaFoto = false;
        _mensajeFoto = 'Foto guardada.';
      });
    } catch (causa) {
      if (!mounted) return;
      final error = interpretarErrorCuenta(causa);
      if (error is SesionCaducada) {
        widget.alCaducar();
      } else {
        setState(
          () => _mensajeFoto = _fotoPendiente == null ? error.mensaje : 'No se pudo guardar la foto. Puedes reintentar con el mismo encuadre.',
        );
      }
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _quitarFoto() async {
    if (_guardando) return;
    final quitar = await showDialog<bool>(
      useRootNavigator: false,
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('¿Quitar tu foto?'),
        content: const Text('Tus cartas volverán a mostrar la camiseta.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Quitar foto'),
          ),
        ],
      ),
    );
    if (!mounted || quitar != true) return;
    setState(() => _guardando = true);
    try {
      await _fotos.quitar(widget.sesion.id);
      if (!mounted) return;
      setState(() {
        _revisionFoto = null;
        _fotoActual = null;
        _fotoPendiente = null;
        _mensajeFoto = 'Foto eliminada.';
      });
    } catch (causa) {
      if (!mounted) return;
      final error = interpretarErrorCuenta(causa);
      if (error is SesionCaducada) {
        widget.alCaducar();
      } else {
        setState(
          () =>
              _mensajeFoto = 'No se pudo quitar la foto. Vuelve a intentarlo.',
        );
      }
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _actualizar({bool salir = false}) async {
    if (_guardando || (!salir && !_formulario.currentState!.validate())) return;
    setState(() {
      _guardando = true;
      _aviso = null;
    });
    try {
      if (salir) {
        // Quien use después este navegador no debe recibir tus avisos.
        if (_avisos.disponible) {
          await _avisos
              .desactivar(widget.sesion.id)
              .timeout(const Duration(seconds: 5))
              .catchError((_) {});
        }
        await widget.servicio.salir();
      } else {
        await widget.servicio.guardarNombre(
          widget.sesion.id,
          _nombre.text.trim(),
        );
        if (mounted) {
          FocusManager.instance.primaryFocus?.unfocus();
          setState(() {
            _nombreGuardado = _nombre.text.trim();
            _aviso = 'Nombre actualizado.';
          });
        }
      }
    } catch (causa) {
      if (!mounted) return;
      final error = interpretarErrorCuenta(causa);
      if (error is SesionCaducada) {
        widget.alCaducar();
      } else {
        setState(() => _aviso = error.mensaje);
      }
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _eliminarCuenta() async {
    if (_guardando) return;
    final confirmado = await showDialog<bool>(
      useRootNavigator: false,
      context: context,
      builder: (context) => const _DialogoEliminarCuenta(),
    );
    if (!mounted || confirmado != true) return;
    setState(() {
      _guardando = true;
      _aviso = null;
    });
    final mensajero = ScaffoldMessenger.of(context);
    try {
      await widget.servicio.eliminarCuenta(widget.sesion.id);
      // La sesión se cierra y la puerta vuelve al acceso; el aviso queda.
      mensajero.showSnackBar(
        const SnackBar(content: Text('Tu cuenta se ha eliminado.')),
      );
    } catch (causa) {
      if (!mounted) return;
      final error = interpretarErrorCuenta(causa);
      if (error is SesionCaducada) {
        widget.alCaducar();
      } else {
        setState(() => _aviso = error.mensaje);
      }
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  /// Elegir, cambiar o quitar la foto: va pegado a la carta, que es donde se ve.
  Widget _controlesFoto() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 6,
    children: [
      if (_leyendoFoto)
        const LinearProgressIndicator(semanticsLabel: 'Cargando foto')
      else
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            OutlinedButton.icon(
              onPressed: _guardando ? null : _cambiarFoto,
              icon: const Icon(Icons.add_a_photo_outlined),
              label: Text(
                _revisionFoto == null ? 'Elegir foto' : 'Cambiar foto',
              ),
            ),
            if (_fotoPendiente != null)
              TextButton(
                onPressed: _guardando
                    ? null
                    : () => _cambiarFoto(reintentar: true),
                child: const Text('Reintentar subida'),
              )
            else if (_falloLecturaFoto)
              TextButton(
                onPressed: _guardando ? null : _cargarFoto,
                child: const Text('Recargar foto'),
              )
            else if (_revisionFoto != null)
              TextButton(
                onPressed: _guardando ? null : _quitarFoto,
                child: const Text('Quitar foto'),
              ),
          ],
        ),
      if (_mensajeFoto != null)
        Semantics(
          liveRegion: true,
          child: Text(_mensajeFoto!, textAlign: TextAlign.center),
        ),
      const Text(
        'La foto la ve quien comparte temporada contigo.',
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 13, color: TemaSquadra.tenue),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final amplio = MediaQuery.sizeOf(context).width >= anchoAmplio;
    final libre = !_guardando;
    return PopScope(
      canPop: libre,
      child: MarcoClub(
        color: TemaSquadra.accion,
        titulo: 'Mi perfil',
        descripcion: widget.sesion.correo,
        alVolver: libre ? () => Navigator.maybePop(context) : null,
        etiquetaVolver: 'Volver a mis temporadas',
        lado: amplio
            ? Column(
                spacing: 16,
                children: [_carta(grande: true), _controlesFoto()],
              )
            : null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            if (!amplio)
              _Bloque(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 14,
                  children: [_carta(grande: false), _controlesFoto()],
                ),
              ),
            _Bloque(
              titulo: 'Tus datos',
              child: _cargando
                  ? const LinearProgressIndicator(semanticsLabel: 'Cargando')
                  : _errorCarga != null
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Semantics(liveRegion: true, child: Text(_errorCarga!)),
                        TextButton.icon(
                          onPressed: _cargar,
                          icon: const Icon(Icons.refresh),
                          label: const Text('Reintentar'),
                        ),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 12,
                      children: [
                        Form(
                          key: _formulario,
                          child: TextFormField(
                            controller: _nombre,
                            enabled: libre,
                            inputFormatters: [
                              LengthLimitingTextInputFormatter(100),
                            ],
                            textCapitalization: TextCapitalization.words,
                            decoration: const InputDecoration(
                              labelText: 'Nombre visible',
                              helperText: 'Es el que sale en tu carta y en las convocatorias.',
                              prefixIcon: Icon(Icons.badge_outlined),
                            ),
                            textInputAction: TextInputAction.done,
                            onFieldSubmitted: (_) => _actualizar(),
                            validator: validarNombre,
                          ),
                        ),
                        Align(
                          alignment: Alignment.centerRight,
                          child: FilledButton(
                            onPressed: libre ? _actualizar : null,
                            child: const Text('Guardar nombre'),
                          ),
                        ),
                        if (_aviso != null)
                          Semantics(liveRegion: true, child: Text(_aviso!)),
                      ],
                    ),
            ),
            _Bloque(
              titulo: 'Avisos y seguridad',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  InterruptorAvisos(
                    cuenta: widget.sesion.id,
                    servicio: _avisos,
                    alCaducar: widget.alCaducar,
                  ),
                  if (_admin case final servicio?)
                    _Fila(
                      icono: Icons.verified_user_outlined,
                      titulo: 'Verificación en dos pasos',
                      texto: 'Un código de tu app de autenticación al entrar.',
                      alPulsar: libre
                          ? () => mostrarVerificacion(context, servicio)
                          : null,
                    ),
                  FutureBuilder<bool>(
                    future: _soyAdmin,
                    builder: (context, admin) => admin.data != true
                        ? const SizedBox.shrink()
                        : _Fila(
                            icono: Icons.admin_panel_settings_outlined,
                            titulo: 'Panel de administración',
                            texto: 'Verificaciones y datos de la plataforma.',
                            alPulsar: libre
                                ? () => abrirPantallaTemporada<void>(
                                    context,
                                    VerificacionAdmin(servicio: _admin!),
                                  )
                                : null,
                          ),
                  ),
                ],
              ),
            ),
            _TusTemporadas(perfil: _inicial),
            _Bloque(
              titulo: 'Cuenta y privacidad',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  EnlacesLegales(abrir: widget.abrirEnlace, completos: true),
                  const Divider(height: 16),
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: libre
                            ? () => _actualizar(salir: true)
                            : null,
                        icon: const Icon(Icons.logout),
                        label: const Text('Cerrar sesión'),
                      ),
                      TextButton.icon(
                        onPressed: libre ? _eliminarCuenta : null,
                        style: TextButton.styleFrom(
                          foregroundColor: Theme.of(context).colorScheme.error,
                        ),
                        icon: const Icon(Icons.delete_forever_outlined),
                        label: const Text('Eliminar mi cuenta'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _carta({required bool grande}) {
    final bytes = _fotoPendiente ?? _fotoActual;
    return _TuCarta(
      perfil: _perfil,
      grande: grande,
      alElegir: (temporada) => setState(() {
        _perfil = _leerPerfil(temporada);
      }),
      nombre: _nombreGuardado,
      foto: bytes == null ? null : MemoryImage(bytes),
    );
  }
}

/// Un apartado del perfil: caja algo más clara que la hoja, con su título.
class _Bloque extends StatelessWidget {
  const _Bloque({this.titulo, required this.child});
  final String? titulo;
  final Widget child;

  @override
  // Material y no Container: las filas pulsables pintan su efecto encima.
  Widget build(BuildContext context) => Material(
    color: TemaSquadra.elevada,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: const BorderSide(color: TemaSquadra.borde),
    ),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          if (titulo case final t?) TituloHoja(t, tamano: 22),
          // Las filas van sobre el bloque, sin su propio fondo.
          ListTileTheme.merge(tileColor: Colors.transparent, child: child),
        ],
      ),
    ),
  );
}

/// Una opción que abre otra cosa: icono, título, explicación y flecha.
class _Fila extends StatelessWidget {
  const _Fila({
    required this.icono,
    required this.titulo,
    required this.texto,
    required this.alPulsar,
  });
  final IconData icono;
  final String titulo, texto;
  final VoidCallback? alPulsar;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    leading: Icon(icono, color: TemaSquadra.acento),
    title: Text(titulo),
    subtitle: Text(texto),
    trailing: const Icon(Icons.chevron_right),
    onTap: alPulsar,
  );
}

typedef _Perfil = ({
  List<Temporada> temporadas,
  (MiembroEquipo, DatosCarta)? carta,
  Temporada? en,
  bool cifras,
});

const _estiloNota = TextStyle(
  fontFamily: TemaSquadra.mano,
  fontSize: 17,
  height: 1.3,
  color: TemaSquadra.destacado,
);

/// Tu carta en la temporada elegida (al abrir, la primera activa).
class _TuCarta extends StatelessWidget {
  const _TuCarta({
    required this.perfil,
    required this.alElegir,
    required this.grande,
    required this.nombre,
    required this.foto,
  });
  final Future<_Perfil> perfil;
  final ValueChanged<String> alElegir;
  final bool grande;
  final String nombre;
  final ImageProvider? foto;

  @override
  Widget build(BuildContext context) => FutureBuilder<_Perfil>(
    future: perfil,
    builder: (context, respuesta) {
      final datos = respuesta.data;
      final carta = datos?.carta;
      final modelo = DatosCarta(
        escudo: datos?.en?.escudo,
        nombre: nombre.isEmpty ? carta?.$2.nombre ?? 'Tu carta' : nombre,
        posicion: carta?.$2.posicion ?? 'JUG',
        dorsal: carta?.$2.dorsal,
        usuarioId: carta?.$2.usuarioId,
        fotoRevision: carta?.$2.fotoRevision,
        estadisticas: carta?.$2.estadisticas,
      );
      final en = datos?.en;
      final temporadas = datos?.temporadas ?? const <Temporada>[];
      final Widget? nota = en == null
          ? null
          : temporadas.length < 2
          ? Text(en.datos.nombre, style: _estiloNota)
          : DropdownButton<String>(
              value: en.id,
              isExpanded: true,
              underline: const SizedBox.shrink(),
              style: _estiloNota,
              iconEnabledColor: TemaSquadra.destacado,
              onChanged: (id) {
                if (id != null && id != en.id) alElegir(id);
              },
              items: [
                for (final t in temporadas)
                  DropdownMenuItem(
                    value: t.id,
                    child: Text(
                      t.archivada
                          ? '${t.datos.nombre} (archivada)'
                          : t.datos.nombre,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
            );
      final compartir = carta == null || en == null || !datos!.cifras
          ? null
          : TextButton.icon(
              onPressed: () => showDialog<void>(
                useRootNavigator: false,
                context: context,
                builder: (_) => DialogoCompartirCarta(
                  datos: modelo,
                  equipo: en.datos.equipo,
                  temporada: en.datos.nombre,
                  foto: foto,
                ),
              ),
              icon: const Icon(Icons.ios_share),
              label: const Text('Compartir mi carta'),
            );
      if (grande) {
        return Column(
          spacing: 14,
          children: [
            const SizedBox(height: 20),
            CartaJugador(modelo, ancho: 240, foto: foto),
            const TituloHoja('Tu carta'),
            ?nota,
            ?compartir,
          ],
        );
      }
      return Row(
        spacing: 14,
        children: [
          CartaJugador(modelo, ancho: 110, foto: foto),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const TituloHoja('Tu carta', tamano: 24),
                ?nota,
                ?compartir,
              ],
            ),
          ),
        ],
      );
    },
  );
}

/// Las temporadas en las que estás, con tu cargo en cada una.
class _TusTemporadas extends StatelessWidget {
  const _TusTemporadas({required this.perfil});
  final Future<_Perfil> perfil;

  @override
  Widget build(BuildContext context) => FutureBuilder<_Perfil>(
    future: perfil,
    builder: (context, respuesta) {
      final temporadas = respuesta.data?.temporadas;
      if (temporadas == null || temporadas.isEmpty) {
        return const SizedBox.shrink();
      }
      return _Bloque(
        titulo: 'Tus temporadas',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, t) in temporadas.indexed)
              Container(
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  border: i == temporadas.length - 1
                      ? null
                      : const Border(
                          bottom: BorderSide(color: TemaSquadra.borde),
                        ),
                ),
                child: Row(
                  spacing: 10,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            t.datos.nombre,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            t.archivada
                                ? '${t.datos.equipo} · archivada'
                                : t.datos.equipo,
                            style: const TextStyle(
                              fontSize: 13,
                              color: TemaSquadra.tenue,
                            ),
                          ),
                        ],
                      ),
                    ),
                    PastillaSquadra(t.nombreCargo),
                  ],
                ),
              ),
          ],
        ),
      );
    },
  );
}

/// Confirmación fuerte: hay que escribir ELIMINAR.
class _DialogoEliminarCuenta extends StatefulWidget {
  const _DialogoEliminarCuenta();

  @override
  State<_DialogoEliminarCuenta> createState() => _DialogoEliminarCuentaState();
}

class _DialogoEliminarCuentaState extends State<_DialogoEliminarCuenta> {
  final _texto = TextEditingController();

  @override
  void dispose() {
    _texto.dispose();
    super.dispose();
  }

  bool get _listo => _texto.text.trim() == 'ELIMINAR';

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('¿Eliminar tu cuenta?'),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 12,
        children: [
          const Text(
            'Se borran tu correo, tu acceso, tu foto, tus avisos y tus '
            'respuestas a actividades futuras, y las temporadas en las que '
            'estás solo y sin pagos cobrados. En tus equipos aparecerás como '
            '«Usuario eliminado» y se conservan los gastos y pagos, porque de '
            'ellos dependen los saldos de tus compañeros; los pagos con recibo '
            'se guardan 6 años por ley. No se puede deshacer.',
          ),
          const Text(
            'Si eres responsable de una temporada con más miembros, antes '
            'cede el cargo desde el panel del equipo. ¿Dudas? Escribe a '
            '$correoPrivacidad.',
            style: TextStyle(color: TemaSquadra.tenue),
          ),
          TextField(
            controller: _texto,
            autofocus: true,
            autocorrect: false,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'Escribe ELIMINAR para confirmar',
            ),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) {
              if (_listo) Navigator.pop(context, true);
            },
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
        onPressed: _listo ? () => Navigator.pop(context, true) : null,
        style: FilledButton.styleFrom(
          backgroundColor: Theme.of(context).colorScheme.error,
          foregroundColor: Theme.of(context).colorScheme.onError,
        ),
        child: const Text('Eliminar cuenta'),
      ),
    ],
  );
}
