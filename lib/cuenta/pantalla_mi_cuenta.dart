import 'package:squadra/tema/tema_squadra.dart';
import 'package:flutter/material.dart';
import 'package:squadra/cuenta/formulario_acceso.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/tema/marco_club.dart';

class PantallaMiCuenta extends StatefulWidget {
  const PantallaMiCuenta({
    super.key,
    required this.sesion,
    required this.servicio,
    required this.alCaducar,
  });
  final SesionCuenta sesion;
  final ServicioCuenta servicio;
  final VoidCallback alCaducar;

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
  int _peticion = 0;

  @override
  void initState() {
    super.initState();
    _cargar();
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
      _nombre.text = nombre;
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

  Future<void> _actualizar({bool salir = false}) async {
    if (_guardando || (!salir && !_formulario.currentState!.validate())) return;
    setState(() {
      _guardando = true;
      _aviso = null;
    });
    try {
      if (salir) {
        await widget.servicio.salir();
      } else {
        await widget.servicio.guardarNombre(
          widget.sesion.id,
          _nombre.text.trim(),
        );
        if (mounted) {
          FocusManager.instance.primaryFocus?.unfocus();
          setState(() => _aviso = 'Nombre actualizado.');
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

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_guardando,
    child: MarcoClub(
      color: TemaSquadra.accion,
      titulo: 'Mi perfil',
      descripcion: widget.sesion.correo,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_cargando)
            const LinearProgressIndicator(semanticsLabel: 'Cargando')
          else if (_errorCarga != null) ...[
            Semantics(liveRegion: true, child: Text(_errorCarga!)),
            TextButton.icon(
              onPressed: _cargar,
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar'),
            ),
          ] else ...[
            Form(
              key: _formulario,
              child: TextFormField(
                controller: _nombre,
                enabled: !_guardando,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Nombre visible',
                  prefixIcon: Icon(Icons.badge_outlined),
                ),
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _actualizar(),
                validator: validarNombre,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _guardando ? null : _actualizar,
              child: const Text('Guardar nombre'),
            ),
          ],
          if (_aviso != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Semantics(liveRegion: true, child: Text(_aviso!)),
            ),
          const SizedBox(height: 16),
          const Divider(),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _guardando ? null : () => Navigator.maybePop(context),
              icon: const Icon(Icons.arrow_back),
              label: const Text('Mis temporadas'),
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _guardando ? null : () => _actualizar(salir: true),
              icon: const Icon(Icons.logout),
              label: const Text('Cerrar sesión'),
            ),
          ),
        ],
      ),
    ),
  );
}
