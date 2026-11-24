import 'package:squadra/tema/marco_club.dart';
import 'package:squadra/plantilla/carta_jugador.dart';
import 'package:squadra/gastos/gasto.dart';
import 'package:squadra/gastos/servicio_gastos.dart';
import 'package:squadra/equipo/pista_plantilla.dart';
import 'package:flutter/material.dart';
import 'package:squadra/comun/fecha.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/equipo/formulario_invitacion.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/marco_temporadas.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';

class PanelEquipo extends StatefulWidget {
  const PanelEquipo({
    super.key,
    required this.usuarioId,
    required this.temporada,
    required this.alCaducar,
    required this.alActualizar,
    this.servicio,
    this.servicioGastos,
  });

  final ServicioGastos? servicioGastos;
  final String usuarioId;
  final Temporada temporada;
  final VoidCallback alCaducar;
  final VoidCallback alActualizar;
  final ServicioEquipo? servicio;

  @override
  State<PanelEquipo> createState() => _PanelEquipoState();
}

class _PanelEquipoState extends State<PanelEquipo> {
  late final _servicio = widget.servicio ?? EquipoSupabase();
  late final _miembros = _leer(
    () => _servicio.miembros(widget.usuarioId, widget.temporada.id),
  );
  late final _invitaciones = _leer(
    () => _servicio.invitaciones(widget.usuarioId, widget.temporada.id),
  );

  /// Las cartas de la plantilla. Si no se pueden leer los gastos, las cartas
  /// salen igual, con los saldos a cero.
  late final _cartas = _miembros.then((miembros) async {
    List<Gasto> gastos;
    try {
      gastos = await (widget.servicioGastos ?? GastosSupabase()).listar(
        widget.usuarioId,
        widget.temporada.id,
      );
    } catch (_) {
      gastos = const [];
    }
    return porOrdenDeAlta(cartasDelEquipo(gastos, miembros), miembros);
  });
  bool _gestionando = false;
  bool get _permiteCambios =>
      widget.temporada.esResponsable && !widget.temporada.archivada;

  Future<T> _leer<T>(Future<T> Function() consulta) async {
    try {
      return await consulta();
    } catch (causa) {
      final error = interpretarErrorEquipo(causa);
      if (mounted && error is SesionCaducada) widget.alCaducar();
      throw error;
    }
  }

  Future<void> _gestionar(Future<void> Function() abrir) async {
    if (_gestionando || !_permiteCambios) return;
    setState(() => _gestionando = true);
    try {
      await abrir();
    } finally {
      if (mounted) {
        setState(() => _gestionando = false);
        widget.alActualizar();
      }
    }
  }

  Future<void> _invitar() => _gestionar(
    () => abrirPantallaTemporada<void>(
      context,
      FormularioInvitacion.crear(
        usuarioId: widget.usuarioId,
        temporada: widget.temporada,
        servicio: _servicio,
        alCaducar: widget.alCaducar,
      ),
    ),
  );

  Future<void> _cambiarCargo(MiembroEquipo miembro) => _gestionar(
    () => showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (_) => _ConfirmarGestion(
        titulo: 'Cambiar cargo',
        detalle: miembro.nombre,
        cargoActual: miembro.cargo,
        alCaducar: widget.alCaducar,
        guardar: (cargo) => _servicio.cambiarCargo(
          widget.usuarioId,
          widget.temporada.id,
          miembro.usuarioId,
          cargo!,
        ),
      ),
    ),
  );

  Future<void> _revocar(InvitacionEquipo invitacion) => _gestionar(
    () => showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (_) => _ConfirmarGestion(
        titulo: '¿Revocar invitación?',
        detalle:
            '${invitacion.correo} ya no podrá usar este código para unirse al equipo.',
        alCaducar: widget.alCaducar,
        guardar: (_) => _servicio.revocar(
          widget.usuarioId,
          widget.temporada.id,
          invitacion.id,
        ),
      ),
    ),
  );

  Widget _lista<T>(
    Future<List<T>> consulta,
    String etiqueta,
    String vacio,
    Widget Function(T) fila,
  ) => FutureBuilder<List<T>>(
    future: consulta,
    builder: (context, respuesta) {
      if (respuesta.connectionState != ConnectionState.done) {
        return LinearProgressIndicator(semanticsLabel: 'Cargando $etiqueta');
      }
      if (respuesta.hasError) {
        return ErrorLecturaTemporada(
          interpretarErrorEquipo(respuesta.error!).mensaje,
          reintentar: widget.alActualizar,
        );
      }
      final elementos = respuesta.requireData;
      if (elementos.isEmpty) return Text(vacio);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final elemento in elementos) ...[
            const Divider(height: 1),
            fila(elemento),
          ],
        ],
      );
    },
  );

  Widget _miembro(MiembroEquipo miembro) {
    final propio = miembro.usuarioId == widget.usuarioId;
    final editable =
        _permiteCambios && !propio && miembro.cargo != 'responsable';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          CircleAvatar(
            radius: 19,
            backgroundColor: TemaSquadra.tonoPersona(miembro.usuarioId).$1,
            foregroundColor: TemaSquadra.tonoPersona(miembro.usuarioId).$2,
            child: ExcludeSemantics(
              child: Text(
                miembro.nombre.characters.firstOrNull?.toUpperCase() ?? '·',
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  propio ? '${miembro.nombre} · Tú' : miembro.nombre,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text(
                  '${nombreCargoEquipo(miembro.cargo)} · ${nombreRolEquipo(miembro.cargo)}',
                ),
              ],
            ),
          ),
          if (editable)
            IconButton(
              onPressed: _gestionando ? null : () => _cambiarCargo(miembro),
              tooltip: 'Cambiar cargo de ${miembro.nombre}',
              icon: const Icon(Icons.manage_accounts_outlined),
            ),
        ],
      ),
    );
  }

  Widget _invitacion(InvitacionEquipo invitacion) {
    final fecha = fechaCorta(invitacion.caducaEl);
    final estado = switch (invitacion.estado) {
      'pendiente' => 'Pendiente · Caduca el $fecha',
      'caducada' => 'Caducada el $fecha',
      'revocada' => 'Revocada',
      'aceptada' => 'Aceptada',
      _ => invitacion.estado,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  invitacion.correo,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                Text('${nombreCargoEquipo(invitacion.cargo)} · $estado'),
              ],
            ),
          ),
          if (_permiteCambios && invitacion.estado == 'pendiente')
            IconButton(
              onPressed: _gestionando ? null : () => _revocar(invitacion),
              tooltip: 'Revocar invitación a ${invitacion.correo}',
              icon: const Icon(Icons.link_off_outlined),
            ),
        ],
      ),
    );
  }

  bool _puedeEditarFicha(MiembroEquipo miembro) =>
      !widget.temporada.archivada &&
      (widget.temporada.esResponsable || miembro.usuarioId == widget.usuarioId);

  Future<void> _editarFicha(MiembroEquipo miembro) async {
    if (_gestionando || !_puedeEditarFicha(miembro)) return;
    setState(() => _gestionando = true);
    try {
      await showDialog<void>(
        context: context,
        useRootNavigator: false,
        builder: (_) => EditorFicha(
          miembro: miembro,
          alCaducar: widget.alCaducar,
          guardar: (posicion, dorsal) => _servicio.cambiarFicha(
            widget.usuarioId,
            widget.temporada.id,
            miembro.usuarioId,
            posicion: posicion,
            dorsal: dorsal,
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _gestionando = false);
        widget.alActualizar();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final cabecera = Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        TituloHoja(
          'Plantilla',
          nota: widget.temporada.archivada
              ? 'El quinteto en la pista.'
              : widget.temporada.esResponsable
              ? 'Toca una carta para cambiar su posición y su dorsal.'
              : 'Toca tu carta para cambiar tu posición y tu dorsal.',
        ),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          children: [
            if (_permiteCambios)
              FilledButton.icon(
                onPressed: _gestionando ? null : _invitar,
                icon: const Icon(Icons.person_add_alt_1_outlined),
                label: const Text('Invitar al equipo'),
              ),
            IconButton(
              onPressed: _gestionando ? null : widget.alActualizar,
              tooltip: 'Actualizar equipo',
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
      ],
    );
    final quinteto = FutureBuilder<List<(MiembroEquipo, DatosCarta)>>(
      future: _cartas,
      builder: (context, respuesta) {
        final cartas = respuesta.data;
        if (cartas == null || cartas.isEmpty) return const SizedBox.shrink();
        final (:pista, :banquillo, :libres) = alinear(cartas);
        // El cuerpo técnico no juega: va aparte y no cuenta como jugador.
        final suplentes = [
          for (final b in banquillo)
            if (b.$1.cargo != 'entrenador') b,
        ];
        final tecnicos = [
          for (final b in banquillo)
            if (b.$1.cargo == 'entrenador') b,
        ];
        final jugadores = pista.length + suplentes.length;
        const plazasBanquillo = maximoEnActa - jugadoresEnPista;
        Widget carta((MiembroEquipo, DatosCarta) c, double ancho) =>
            CartaPulsable(
              datos: c.$2,
              ancho: ancho,
              etiqueta: c.$1.nombre,
              alPulsar: _puedeEditarFicha(c.$1)
                  ? () => _editarFicha(c.$1)
                  : null,
            );
        Widget banco(double ancho) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            TituloHoja(
              'Banquillo',
              nota: '${suplentes.length} de $plazasBanquillo suplentes',
              tamano: 22,
            ),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final s in suplentes) carta(s, ancho),
                for (var i = suplentes.length; i < plazasBanquillo; i++)
                  HuecoVacio(abreviatura: 'SUP', ancho: ancho),
              ],
            ),
            if (tecnicos.isNotEmpty) ...[
              const SizedBox(height: 4),
              const TituloHoja('Cuerpo técnico', tamano: 22),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [for (final t in tecnicos) carta(t, ancho)],
              ),
            ],
          ],
        );
        final campo = PistaPlantilla(
          pista: pista,
          libres: libres,
          puedeEditar: _puedeEditarFicha,
          alPulsar: _editarFicha,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            Wrap(
              spacing: 28,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                _Recuento('En pista', pista.length, jugadoresEnPista),
                _Recuento('Jugadores', jugadores, maximoEnActa),
                Text(
                  jugadores > maximoEnActa
                      ? 'Sois más de $maximoEnActa: en cada partido solo '
                            'entran $maximoEnActa en el acta.'
                      : 'Hasta $maximoEnActa en el acta de cada partido: '
                            '$jugadoresEnPista en pista y '
                            '$plazasBanquillo suplentes.',
                  style: const TextStyle(color: TemaSquadra.tenue),
                ),
              ],
            ),
            // Con sitio, el banquillo va junto a la pista y se ve todo a la vez.
            LayoutBuilder(
              builder: (context, limites) => limites.maxWidth >= 600
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 18,
                      children: [
                        Flexible(flex: 3, child: campo),
                        Expanded(flex: 2, child: banco(68)),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 14,
                      children: [campo, banco(76)],
                    ),
            ),
          ],
        );
      },
    );
    final cargos = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const TituloHoja('Cargos', tamano: 24),
        const SizedBox(height: 8),
        _lista(_miembros, 'miembros', 'No hay miembros visibles.', _miembro),
      ],
    );
    final invitaciones = !widget.temporada.esResponsable
        ? null
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: const TituloHoja('Invitaciones', tamano: 24),
              ),
              const SizedBox(height: 8),
              _lista(
                _invitaciones,
                'invitaciones',
                'Aún no hay invitaciones para esta temporada.',
                _invitacion,
              ),
            ],
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        cabecera,
        LayoutBuilder(
          builder: (context, limites) =>
              limites.maxWidth >= 860 &&
                  MediaQuery.textScalerOf(context).scale(16) <= 23
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 36,
                  children: [
                    Expanded(flex: 5, child: quinteto),
                    Expanded(
                      flex: 4,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 24,
                        children: [cargos, ?invitaciones],
                      ),
                    ),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 24,
                  children: [quinteto, cargos, ?invitaciones],
                ),
        ),
      ],
    );
  }
}

class _ConfirmarGestion extends StatefulWidget {
  const _ConfirmarGestion({
    required this.titulo,
    required this.detalle,
    required this.guardar,
    required this.alCaducar,
    this.cargoActual,
  });
  final String titulo;
  final String detalle;
  final String? cargoActual;
  final Future<void> Function(String?) guardar;
  final VoidCallback alCaducar;

  @override
  State<_ConfirmarGestion> createState() => _ConfirmarGestionState();
}

class _ConfirmarGestionState extends State<_ConfirmarGestion> {
  late String? _cargo = widget.cargoActual;
  bool _guardando = false;
  ErrorCuenta? _error;

  Future<void> _guardar() async {
    if (_guardando || _error is TemporadaSoloLectura) return;
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      await widget.guardar(_cargo);
      if (mounted) Navigator.pop(context);
    } catch (causa) {
      if (!mounted) return;
      final error = interpretarErrorEquipo(causa);
      if (error is SesionCaducada) {
        widget.alCaducar();
      } else {
        setState(() {
          _error = error;
          _guardando = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final permiteGuardar = !_guardando && _error is! TemporadaSoloLectura;
    return PopScope(
      canPop: !_guardando,
      child: AlertDialog(
        scrollable: true,
        title: Text(widget.titulo),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            Text(widget.detalle),
            if (_cargo case final String cargo)
              SelectorCargo(
                valor: cargo,
                alCambiar: permiteGuardar
                    ? (nuevo) => setState(() => _cargo = nuevo!)
                    : null,
              ),
            if (_error case final error?)
              Semantics(liveRegion: true, child: Text(error.mensaje)),
            if (_guardando)
              const LinearProgressIndicator(semanticsLabel: 'Guardando cambio'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _guardando ? null : () => Navigator.pop(context),
            child: Text(
              _error is TemporadaSoloLectura ? 'Volver al equipo' : 'Cancelar',
            ),
          ),
          if (_error is! TemporadaSoloLectura)
            FilledButton(
              onPressed:
                  !permiteGuardar ||
                      _cargo != null && _cargo == widget.cargoActual
                  ? null
                  : _guardar,
              child: Text(_cargo == null ? 'Revocar' : 'Guardar cargo'),
            ),
        ],
      ),
    );
  }
}

/// Cifra de marcador con su tope: «3/5».
class _Recuento extends StatelessWidget {
  const _Recuento(this.etiqueta, this.valor, this.maximo);
  final String etiqueta;
  final int valor, maximo;

  @override
  Widget build(BuildContext context) => Semantics(
    label: '$etiqueta: $valor de $maximo',
    excludeSemantics: true,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          etiqueta.toUpperCase(),
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: .6,
            color: TemaSquadra.tenue,
          ),
        ),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: '$valor',
                style: TextStyle(
                  color: valor > maximo
                      ? TemaSquadra.negativo
                      : TemaSquadra.colorPlantilla,
                ),
              ),
              TextSpan(
                text: '/$maximo',
                style: const TextStyle(color: TemaSquadra.tenue),
              ),
            ],
          ),
          style: const TextStyle(
            fontFamily: TemaSquadra.marcador,
            fontWeight: FontWeight.w600,
            fontSize: 40,
            height: 1,
            fontFeatures: TemaSquadra.cifras,
          ),
        ),
      ],
    ),
  );
}
