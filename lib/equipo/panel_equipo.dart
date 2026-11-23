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
  });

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

  @override
  Widget build(BuildContext context) {
    final miembros = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Plantilla',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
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
        ),
        const SizedBox(height: 12),
        _lista(_miembros, 'miembros', 'No hay miembros visibles.', _miembro),
      ],
    );
    if (!widget.temporada.esResponsable) return miembros;
    final invitaciones = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            'Invitaciones',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
        ),
        const SizedBox(height: 12),
        _lista(
          _invitaciones,
          'invitaciones',
          'Aún no hay invitaciones para esta temporada.',
          _invitacion,
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, limites) =>
          limites.maxWidth >= 860 &&
              MediaQuery.textScalerOf(context).scale(16) <= 23
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 6, child: miembros),
                const SizedBox(width: 48),
                Expanded(flex: 5, child: invitaciones),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [miembros, const SizedBox(height: 24), invitaciones],
            ),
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
