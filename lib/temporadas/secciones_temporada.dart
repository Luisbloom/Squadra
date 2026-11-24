import 'package:flutter/material.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/servicio_secciones.dart';

export 'servicio_secciones.dart';

class SeccionesTemporada extends StatefulWidget {
  const SeccionesTemporada({
    super.key,
    required this.temporadaId,
    required this.alCaducar,
    this.servicio,
    this.inicial = SeccionTemporada.agenda,
    this.alSeleccionar,
    this.miembros,
    this.agenda,
    this.gastos,
    this.balance,
    this.documentos,
    this.mostrarSelector = true,
  });
  final String temporadaId;
  final VoidCallback alCaducar;
  final ServicioSecciones? servicio;
  final SeccionTemporada inicial;
  final ValueChanged<SeccionTemporada>? alSeleccionar;
  final Widget? miembros;
  final Widget? agenda;
  final Widget? gastos;
  final Widget? balance;
  final Widget? documentos;

  /// En pantallas estrechas la ficha muestra la barra inferior en su lugar.
  final bool mostrarSelector;

  @override
  State<SeccionesTemporada> createState() => _SeccionesTemporadaState();
}

class _SeccionesTemporadaState extends State<SeccionesTemporada> {
  SeccionTemporada _seleccion = SeccionTemporada.agenda;
  List<FilaSeccion> _filas = [];
  int _peticion = 0;
  bool _hayMas = false, _cargando = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar(widget.inicial);
  }

  @override
  void didUpdateWidget(SeccionesTemporada anterior) {
    super.didUpdateWidget(anterior);
    if (anterior.temporadaId != widget.temporadaId ||
        anterior.servicio != widget.servicio) {
      _cargando = false;
      _cargar(widget.inicial);
    } else if (anterior.inicial != widget.inicial &&
        widget.inicial != _seleccion) {
      _cargar(widget.inicial);
    }
  }

  Widget? _panel(SeccionTemporada seccion) => switch (seccion) {
    SeccionTemporada.agenda => widget.agenda,
    SeccionTemporada.miembros => widget.miembros,
    SeccionTemporada.gastos => widget.gastos,
    SeccionTemporada.balance => widget.balance,
    SeccionTemporada.documentos => widget.documentos,
  };

  Future<void> _cargar(SeccionTemporada seccion, {bool ampliar = false}) async {
    if (_cargando && _seleccion == seccion) return;
    final actual = ++_peticion;
    final panel = _panel(seccion);
    setState(() {
      _seleccion = seccion;
      _error = null;
      _cargando = panel == null;
      if (!ampliar) {
        _filas = [];
        _hayMas = false;
      }
    });
    widget.alSeleccionar?.call(seccion);
    if (panel != null) return;
    try {
      final servicio = widget.servicio ?? SeccionesSupabase();
      final pagina = await servicio.consultar(
        widget.temporadaId,
        seccion,
        _filas.length,
      );
      if (!mounted || actual != _peticion) return;
      setState(() {
        _filas = [..._filas, ...pagina.take(tamanoPaginaSeccion)];
        _hayMas = pagina.length > tamanoPaginaSeccion;
        _cargando = false;
      });
    } catch (causa) {
      if (!mounted || actual != _peticion) return;
      final error = interpretarErrorCuenta(causa);
      if (error is SesionCaducada) {
        widget.alCaducar();
        return;
      }
      setState(() {
        _error = error.mensaje;
        _cargando = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final seccion = _seleccion;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.mostrarSelector) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final opcion in SeccionTemporada.values)
                ChoiceChip(
                  label: Text(opcion.etiqueta),
                  avatar: Icon(opcion.icono, size: 18),
                  selected: seccion == opcion,
                  onSelected: (_) => _cargar(opcion),
                ),
            ],
          ),
          const SizedBox(height: 16),
        ],
        if (_panel(seccion) case final panel?)
          panel
        else ...[
          if (_cargando)
            LinearProgressIndicator(
              semanticsLabel: 'Cargando ${seccion.etiqueta.toLowerCase()}',
            ),
          for (final fila in _filas)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: const BorderSide(color: TemaSquadra.borde),
                ),
                leading: Icon(seccion.icono),
                title: Text(fila.titulo),
                subtitle: Text(fila.detalle),
              ),
            ),
          if (_error != null) ...[
            Semantics(liveRegion: true, child: Text(_error!)),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _cargar(seccion, ampliar: _filas.isNotEmpty),
                icon: const Icon(Icons.refresh),
                label: const Text('Reintentar'),
              ),
            ),
          ] else if (!_cargando && _filas.isEmpty)
            Semantics(liveRegion: true, child: Text(seccion.vacio))
          else if (!_cargando && _hayMas)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => _cargar(seccion, ampliar: true),
                child: const Text('Ver más'),
              ),
            ),
        ],
      ],
    );
  }
}
