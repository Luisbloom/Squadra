import 'package:squadra/comun/lectura.dart';
import 'package:squadra/documentos/panel_documentos.dart';
import 'package:squadra/documentos/servicio_documentos.dart';
import 'package:squadra/gastos/reparto.dart';
import 'package:squadra/balance/balance.dart';
import 'package:squadra/agenda/panel_agenda.dart';
import 'package:squadra/agenda/servicio_agenda.dart';
import 'package:squadra/balance/panel_balance.dart';
import 'package:flutter/material.dart';
import 'package:squadra/comun/fecha.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/equipo/panel_equipo.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/gastos/panel_gastos.dart';
import 'package:squadra/gastos/servicio_gastos.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/formulario_temporada.dart';
import 'package:squadra/temporadas/marco_temporadas.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';
import 'package:squadra/temporadas/portada_temporada.dart';
import 'package:squadra/tema/carpeta.dart';
import 'package:squadra/tema/marco_club.dart';
import 'package:squadra/temporadas/secciones_temporada.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';

class FichaTemporada extends StatefulWidget {
  const FichaTemporada({
    super.key,
    required this.usuarioId,
    required this.temporadaId,
    required this.alCaducar,
    this.servicio,
    this.servicioSecciones,
    this.servicioEquipo,
    this.servicioAgenda,
    this.servicioGastos,
    this.servicioDocumentos,
    this.incorporacion = false,
  });
  final String usuarioId;
  final String temporadaId;
  final VoidCallback alCaducar;
  final ServicioTemporadas? servicio;
  final ServicioSecciones? servicioSecciones;
  final ServicioEquipo? servicioEquipo;
  final ServicioAgenda? servicioAgenda;
  final ServicioGastos? servicioGastos;
  final ServicioDocumentos? servicioDocumentos;
  final bool incorporacion;

  @override
  State<FichaTemporada> createState() => _FichaTemporadaState();
}

class _FichaTemporadaState extends State<FichaTemporada> {
  late final _servicio = widget.servicio ?? TemporadasSupabase();
  Future<Temporada>? _consulta;
  bool _gestionando = false;
  late String? _aviso = widget.incorporacion
      ? 'Ya formas parte del equipo.'
      : null;

  /// `null` es la portada de la temporada.
  late SeccionTemporada? _seccion = widget.incorporacion
      ? SeccionTemporada.miembros
      : null;

  Future<Temporada> _leer() async {
    try {
      return await _servicio.leer(widget.usuarioId, widget.temporadaId);
    } catch (causa) {
      final error = interpretarErrorTemporada(causa);
      if (mounted && error is SesionCaducada) widget.alCaducar();
      throw error;
    }
  }

  // Sube con cada recarga para que los paneles vuelvan a leer sus datos.
  int _version = 0;

  void _recargar() => setState(() {
    _aviso = null;
    _consulta = null;
    _version++;
  });

  Future<void> _editar(Temporada temporada) async {
    if (_gestionando) return;
    setState(() => _gestionando = true);
    await abrirPanel<String>(
      context,
      FormularioTemporada(
        usuarioId: widget.usuarioId,
        temporada: temporada,
        servicio: _servicio,
        alCaducar: widget.alCaducar,
      ),
    );
    if (!mounted) return;
    setState(() => _gestionando = false);
    _recargar();
  }

  Future<void> _archivar(Temporada temporada) async {
    if (_gestionando) return;
    setState(() {
      _gestionando = true;
      _aviso = null;
    });
    final archivar = !temporada.archivada;
    try {
      if (archivar) {
        final confirmado = await showDialog<bool>(
          context: context,
          useRootNavigator: false,
          builder: (context) => AlertDialog(
            title: const Text('¿Archivar temporada?'),
            content: const Text(
              'El equipo conservará el acceso de lectura. Puedes reactivarla cuando quieras.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Archivar'),
              ),
            ],
          ),
        );
        if (!mounted || confirmado != true) return;
      }
      await _servicio.archivar(widget.usuarioId, temporada.id, archivar);
      if (mounted) _recargar();
    } catch (causa) {
      if (!mounted) return;
      final error = interpretarErrorTemporada(causa);
      if (error is SesionCaducada) {
        widget.alCaducar();
      } else {
        setState(() {
          _aviso = error.mensaje;
          _consulta = null;
        });
      }
    } finally {
      if (mounted) setState(() => _gestionando = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Temporada>(
    future: _consulta ??= _leer(),
    builder: (context, respuesta) {
      final cargando = respuesta.connectionState != ConnectionState.done;
      // Al volver a leer (tras cualquier acción) se queda lo que había: el
      // FutureBuilder conserva el último dato y solo la primera vez se vacía.
      final temporada = respuesta.hasError ? null : respuesta.data;
      final amplio = MediaQuery.sizeOf(context).width >= anchoAmplio;
      void elegir(SeccionTemporada? seccion) =>
          setState(() => _seccion = seccion);
      final Widget contenido;
      if (temporada == null && cargando) {
        contenido = const LinearProgressIndicator(
          semanticsLabel: 'Cargando temporada',
        );
      } else if (temporada == null) {
        contenido = ErrorLecturaTemporada(
          interpretarErrorTemporada(respuesta.error!).mensaje,
          reintentar: _recargar,
        );
      } else if (_seccion case final seccion?) {
        contenido = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            if (temporada.archivada)
              const _Dato(
                Icons.inventory_2_outlined,
                'Archivada · Solo lectura',
              ),
            if (_aviso != null)
              Semantics(liveRegion: true, child: Text(_aviso!)),
            ColorSeccion(
              color: colorSeccion(seccion),
              child: CarpetaEntrenador(
                color: colorSeccion(seccion),
                child: _secciones(temporada, seccion),
              ),
            ),
          ],
        );
      } else {
        contenido = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            PortadaTemporada(
              key: ValueKey(('portada', temporada.id, _version)),
              cuenta: widget.usuarioId,
              temporada: temporada,
              alIr: elegir,
              servicioAgenda: widget.servicioAgenda,
              servicioGastos: widget.servicioGastos,
              servicioEquipo: widget.servicioEquipo,
            ),
            const SizedBox(height: 20),
            HojaCuadriculada(
              color: TemaSquadra.accion,
              child: _cabecera(temporada),
            ),
          ],
        );
      }
      final desplazable = SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          amplio ? 24 : 12,
          amplio ? 14 : 16,
          amplio ? 24 : 12,
          32,
        ),
        child: amplio && temporada != null
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  // La barra cede este dato a las pestañas.
                  Text(
                    '${temporada.datos.nombre} · ${temporada.nombreCargo.toLowerCase()}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: TemaSquadra.tenue,
                    ),
                  ),
                  contenido,
                ],
              )
            : contenido,
      );
      return Scaffold(
        bottomNavigationBar: !amplio && temporada != null
            ? _BarraSecciones(seleccion: _seccion, alElegir: elegir)
            : null,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _BarraFicha(
                temporada: temporada,
                cargando: cargando || _gestionando,
                alVolver: () => Navigator.maybePop(context),
                alRecargar: _recargar,
                pestanas: temporada == null
                    ? null
                    : _PestanasBarra(seleccion: _seccion, alElegir: elegir),
                moneda: temporada == null
                    ? null
                    : _MonedaSaldo(
                        key: ValueKey(('moneda', temporada.id, _version)),
                        cuenta: widget.usuarioId,
                        temporada: temporada.id,
                        servicioGastos: widget.servicioGastos,
                        servicioEquipo: widget.servicioEquipo,
                      ),
              ),
              // Barra fina mientras se actualiza, sin mover el contenido.
              SizedBox(
                height: 2,
                child: cargando && temporada != null
                    ? const LinearProgressIndicator(
                        minHeight: 2,
                        semanticsLabel: 'Actualizando temporada',
                      )
                    : null,
              ),
              Expanded(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1400),
                    child: desplazable,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _cabecera(Temporada temporada) {
    final textos = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Semantics(
          header: true,
          child: Text(temporada.datos.nombre, style: textos.headlineLarge),
        ),
        DefaultTextStyle.merge(
          style: const TextStyle(color: TemaSquadra.tenue),
          child: IconTheme.merge(
            data: const IconThemeData(color: TemaSquadra.icono),
            child: Wrap(
              spacing: 18,
              runSpacing: 6,
              children: [
                _Dato(Icons.shield_outlined, temporada.datos.equipo),
                _Dato(Icons.location_on_outlined, temporada.datos.sede),
                _Dato(
                  Icons.calendar_month_outlined,
                  '${fechaCorta(temporada.datos.inicio)} – ${fechaCorta(temporada.datos.fin)}',
                ),
                _Dato(Icons.badge_outlined, temporada.nombreCargo),
                if (temporada.archivada)
                  const _Dato(
                    Icons.inventory_2_outlined,
                    'Archivada · Solo lectura',
                  ),
              ],
            ),
          ),
        ),
        if (temporada.datos.descripcion case final descripcion?
            when descripcion.trim().isNotEmpty)
          Text(descripcion, style: textos.bodySmall?.copyWith(fontSize: 15)),
        if (temporada.esResponsable)
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (!temporada.archivada)
                FilledButton.icon(
                  onPressed: _gestionando ? null : () => _editar(temporada),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Editar temporada'),
                ),
              TextButton.icon(
                onPressed: _gestionando ? null : () => _archivar(temporada),
                icon: Icon(
                  temporada.archivada
                      ? Icons.unarchive_outlined
                      : Icons.archive_outlined,
                ),
                label: Text(
                  temporada.archivada
                      ? 'Reactivar temporada'
                      : 'Archivar temporada',
                ),
              ),
            ],
          ),
        if (_aviso != null) Semantics(liveRegion: true, child: Text(_aviso!)),
      ],
    );
  }

  Widget _secciones(Temporada temporada, SeccionTemporada seccion) =>
      SeccionesTemporada(
        temporadaId: temporada.id,
        alCaducar: widget.alCaducar,
        servicio: widget.servicioSecciones,
        inicial: seccion,
        mostrarSelector: false,
        alSeleccionar: (elegida) {
          if (_seccion != elegida) setState(() => _seccion = elegida);
        },
        agenda: PanelAgenda(
          key: ValueKey((widget.usuarioId, temporada.id)),
          cuenta: widget.usuarioId,
          temporada: temporada,
          servicio: widget.servicioAgenda,
          alCaducar: widget.alCaducar,
          alActualizarFicha: _recargar,
        ),
        gastos: PanelGastos(
          key: ValueKey(('gastos', widget.usuarioId, temporada.id, _version)),
          cuenta: widget.usuarioId,
          temporada: temporada,
          servicio: widget.servicioGastos,
          servicioEquipo: widget.servicioEquipo,
          alCaducar: widget.alCaducar,
          alActualizarFicha: _recargar,
        ),
        balance: PanelBalance(
          key: ValueKey(('balance', widget.usuarioId, temporada.id, _version)),
          cuenta: widget.usuarioId,
          temporada: temporada,
          servicio: widget.servicioGastos,
          servicioEquipo: widget.servicioEquipo,
          alCaducar: widget.alCaducar,
          alActualizarFicha: _recargar,
        ),
        documentos: PanelDocumentos(
          key: ValueKey((
            'documentos',
            widget.usuarioId,
            temporada.id,
            _version,
          )),
          cuenta: widget.usuarioId,
          temporada: temporada,
          servicio: widget.servicioDocumentos,
          servicioEquipo: widget.servicioEquipo,
          alCaducar: widget.alCaducar,
          alActualizarFicha: _recargar,
        ),
        miembros: PanelEquipo(
          key: ValueKey(('equipo', widget.usuarioId, temporada.id, _version)),
          usuarioId: widget.usuarioId,
          temporada: temporada,
          servicio: widget.servicioEquipo,
          servicioGastos: widget.servicioGastos,
          alCaducar: widget.alCaducar,
          alActualizar: _recargar,
        ),
      );
}

class _Dato extends StatelessWidget {
  const _Dato(this.icono, this.texto);
  final IconData icono;
  final String texto;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icono, size: 18),
      const SizedBox(width: 6),
      Flexible(child: Text(texto, style: const TextStyle(fontSize: 15))),
    ],
  );
}

/// Barra superior de la ficha: volver, la marca, el equipo y actualizar.
class _BarraFicha extends StatelessWidget {
  const _BarraFicha({
    required this.temporada,
    required this.cargando,
    required this.alVolver,
    required this.alRecargar,
    required this.moneda,
    this.pestanas,
  });

  final Temporada? temporada;
  final bool cargando;
  final VoidCallback alVolver, alRecargar;
  final Widget? moneda, pestanas;

  @override
  Widget build(BuildContext context) => BarraSquadra(
    nombre: temporada?.datos.equipo ?? 'Squadra',
    detalle: temporada == null
        ? null
        : '${temporada!.datos.nombre} · ${temporada!.nombreCargo.toLowerCase()}',
    alVolver: alVolver,
    etiquetaVolver: 'Volver a mis temporadas',
    pestanas: pestanas,
    accion: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        ?moneda,
        IconButton(
          onPressed: cargando ? null : alRecargar,
          tooltip: 'Actualizar ficha',
          icon: const Icon(Icons.refresh),
        ),
      ],
    ),
  );
}

/// Tu saldo en la temporada como las monedas de un juego, en la barra.
class _MonedaSaldo extends StatefulWidget {
  const _MonedaSaldo({
    super.key,
    required this.cuenta,
    required this.temporada,
    this.servicioGastos,
    this.servicioEquipo,
  });

  final String cuenta, temporada;
  final ServicioGastos? servicioGastos;
  final ServicioEquipo? servicioEquipo;

  @override
  State<_MonedaSaldo> createState() => _MonedaSaldoState();
}

class _MonedaSaldoState extends State<_MonedaSaldo> {
  late final Future<(int?,)> _saldo = _leer().then((saldo) => (saldo,));

  Future<int?> _leer() async {
    final miembros = (widget.servicioEquipo ?? EquipoSupabase()).miembros(
      widget.cuenta,
      widget.temporada,
    )..ignore();
    final servicio = widget.servicioGastos ?? GastosSupabase();
    final transferencias = servicio.transferencias(
      widget.cuenta,
      widget.temporada,
    )..ignore();
    final gastos = await servicio.listar(widget.cuenta, widget.temporada);
    final saldos = calcularBalance(gastos, [
      for (final m in await miembros) m.usuarioId,
    ], await transferencias);
    return saldos.where((s) => s.usuarioId == widget.cuenta).firstOrNull?.saldo;
  }

  @override
  Widget build(BuildContext context) => Lectura<(int?,)>(
    clave: ('moneda', widget.cuenta, widget.temporada),
    futuro: _saldo,
    // La moneda acompaña; si no se puede leer, la barra sigue sin ella.
    cargando: const SizedBox.shrink(),
    error: (_) => const SizedBox.shrink(),
    datos: (datos) {
      final saldo = datos.$1;
      if (saldo == null) return const SizedBox.shrink();
      final estrecho = MediaQuery.sizeOf(context).width < 420;
      return Semantics(
        label:
            'Tu saldo: ${estadoSaldo(saldo).toLowerCase()} ${euros(saldo.abs())}',
        excludeSemantics: true,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: TemaSquadra.elevada,
            border: Border.all(color: TemaSquadra.borde),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text.rich(
            TextSpan(
              children: [
                if (!estrecho) const TextSpan(text: 'Tu saldo '),
                TextSpan(
                  text: euros(saldo, signo: true),
                  style: TextStyle(
                    color: saldo < 0
                        ? TemaSquadra.negativo
                        : TemaSquadra.destacado,
                  ),
                ),
              ],
            ),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      );
    },
  );
}

/// Pestañas de la carpeta para portátil: la portada y cada sección con su color.
/// Secciones en la barra superior del portátil, como el menú de FIFA: la
/// activa rellena con el color de su sección e inclinada; las demás, con un
/// cuadrito de ese color.
class _PestanasBarra extends StatelessWidget {
  const _PestanasBarra({required this.seleccion, required this.alElegir});
  final SeccionTemporada? seleccion;
  final ValueChanged<SeccionTemporada?> alElegir;

  @override
  Widget build(BuildContext context) {
    // Entre 900 y 1280 px, más justas para que quepan las seis.
    final justa = MediaQuery.sizeOf(context).width < 1280;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _pestana(null, 'Inicio', TemaSquadra.accion, justa),
        for (final seccion in SeccionTemporada.values)
          _pestana(seccion, seccion.etiqueta, colorSeccion(seccion), justa),
      ],
    );
  }

  Widget _pestana(
    SeccionTemporada? seccion,
    String etiqueta,
    Color color,
    bool justa,
  ) {
    final activa = seccion == seleccion;
    final texto = Text(
      etiqueta.toUpperCase(),
      style: TextStyle(
        fontFamily: TemaSquadra.marcador,
        fontWeight: FontWeight.w600,
        fontSize: justa ? 22 : 26,
        height: 1,
        color: activa ? TemaSquadra.sobreSeccion : TemaSquadra.tenue,
      ),
    );
    return Semantics(
      selected: activa,
      button: true,
      label: etiqueta,
      excludeSemantics: true,
      child: Transform(
        alignment: Alignment.center,
        // Inclinada como las pestañas de un menú de juego; el texto, recto.
        transform: Matrix4.skewX(activa ? -.21 : 0),
        child: Material(
          color: activa ? color : Colors.transparent,
          child: InkWell(
            onTap: () => alElegir(seccion),
            child: Container(
              height: 64,
              padding: EdgeInsets.symmetric(horizontal: justa ? 11 : 18),
              alignment: Alignment.center,
              child: activa
                  ? Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.skewX(.21),
                      child: texto,
                    )
                  : Row(
                      spacing: justa ? 6 : 8,
                      children: [
                        SizedBox.square(
                          dimension: justa ? 7 : 8,
                          child: ColoredBox(color: color),
                        ),
                        texto,
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Barra inferior de móvil: la portada y las secciones, cada una con su color.
class _BarraSecciones extends StatelessWidget {
  const _BarraSecciones({required this.seleccion, required this.alElegir});
  final SeccionTemporada? seleccion;
  final ValueChanged<SeccionTemporada?> alElegir;

  @override
  Widget build(BuildContext context) => Material(
    color: TemaSquadra.superficie,
    child: SafeArea(
      top: false,
      child: SizedBox(
        height: 62,
        child: Row(
          children: [
            _boton(null, 'Inicio', Icons.home_outlined, TemaSquadra.accion),
            for (final s in SeccionTemporada.values)
              _boton(s, s.etiqueta, s.icono, colorSeccion(s)),
          ],
        ),
      ),
    ),
  );

  Widget _boton(
    SeccionTemporada? seccion,
    String etiqueta,
    IconData icono,
    Color color,
  ) {
    final activa = seccion == seleccion;
    return Expanded(
      child: Semantics(
        selected: activa,
        button: true,
        child: InkWell(
          onTap: () => alElegir(seccion),
          child: Container(
            decoration: BoxDecoration(
              color: activa ? TemaSquadra.pista : null,
              border: Border(
                top: BorderSide(
                  color: activa ? color : Colors.transparent,
                  width: 3,
                ),
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: 2,
              children: [
                Icon(
                  icono,
                  size: 20,
                  color: activa ? color : TemaSquadra.icono,
                ),
                Text(
                  etiqueta,
                  maxLines: 1,
                  overflow: TextOverflow.fade,
                  softWrap: false,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: activa ? TemaSquadra.tinta : TemaSquadra.tenue,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
