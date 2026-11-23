import 'dart:async';

import 'package:flutter/material.dart';
import 'package:squadra/configuracion/servicio_arranque.dart';
import 'package:squadra/tema/marco_club.dart';

class PantallaArranque extends StatefulWidget {
  const PantallaArranque({
    super.key,
    required this.inicializar,
    required this.destino,
  });

  final Future<void> Function() inicializar;
  final Widget destino;

  @override
  State<PantallaArranque> createState() => _PantallaArranqueState();
}

class _PantallaArranqueState extends State<PantallaArranque> {
  bool _cargando = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_iniciar());
  }

  Future<void> _iniciar() async {
    if (_cargando) return;
    setState(() {
      _cargando = true;
      _error = null;
    });
    Object? error;
    try {
      await widget.inicializar();
    } catch (causa) {
      error = causa;
    }
    if (!mounted) return;
    setState(() {
      _cargando = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    if (!_cargando && error == null) return widget.destino;
    final titulo = switch (error) {
      ErrorConfiguracion() => 'Configuración pendiente',
      null => 'Preparando Squadra…',
      _ => 'No se pudo iniciar Squadra',
    };
    return MarcoClub(
      titulo: titulo,
      child: Semantics(
        liveRegion: true,
        label: titulo,
        child: error is ErrorConfiguracion
            ? Text(error.mensaje)
            : error != null
            ? FilledButton.icon(
                onPressed: _iniciar,
                icon: const Icon(Icons.refresh),
                label: const Text('Reintentar'),
              )
            : const Align(
                alignment: Alignment.centerLeft,
                child: CircularProgressIndicator(),
              ),
      ),
    );
  }
}
