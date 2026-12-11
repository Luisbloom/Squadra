import 'package:squadra/agenda/servicio_agenda.dart';

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:squadra/comun/ubicacion.dart';
import 'package:squadra/cuenta/formulario_acceso.dart';
import 'package:squadra/cuenta/pantalla_mi_cuenta.dart';
import 'package:squadra/cuenta/pedir_codigo.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/tema/marco_club.dart';
import 'package:squadra/temporadas/marco_temporadas.dart';
import 'package:squadra/temporadas/mis_temporadas.dart';
import 'package:squadra/temporadas/secciones_temporada.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';

class PuertaCuenta extends StatefulWidget {
  const PuertaCuenta({
    super.key,
    this.servicio,
    this.servicioTemporadas,
    this.servicioSecciones,
    this.servicioEquipo,
    this.servicioAgenda,
  });
  final ServicioCuenta? servicio;
  final ServicioTemporadas? servicioTemporadas;
  final ServicioSecciones? servicioSecciones;
  final ServicioEquipo? servicioEquipo;
  final ServicioAgenda? servicioAgenda;

  @override
  State<PuertaCuenta> createState() => _PuertaCuentaState();
}

class _PuertaCuentaState extends State<PuertaCuenta> {
  late final _servicio = widget.servicio ?? CuentaSupabase();
  late final StreamSubscription<SesionCuenta?> _escucha;
  SesionCuenta? _sesion;
  bool _esperando = true;
  String? _aviso;
  int _acceso = 0;

  @override
  void initState() {
    super.initState();
    _escucha = _servicio.observarSesion().listen(
      (sesion) {
        if (!mounted) return;
        setState(() {
          if (_sesion != null && sesion == null) {
            _acceso++;
          }
          if (sesion != null) _aviso = null;
          _sesion = sesion;
          _esperando = false;
        });
      },
      onError: (Object causa) {
        final error = interpretarErrorCuenta(causa);
        if (!mounted) return;
        if (error is SesionCaducada || _sesion == null) {
          _volverAlAcceso(error.mensaje);
        } else {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(error.mensaje)));
        }
      },
    );
  }

  void _volverAlAcceso(String aviso) {
    setState(() {
      _sesion = null;
      _esperando = false;
      _aviso = aviso;
      _acceso++;
    });
  }

  Future<void> _caducar(String? id) async {
    if (id == null || _sesion?.id != id) return;
    _volverAlAcceso(const SesionCaducada().mensaje);
    try {
      await _servicio.salir();
    } catch (_) {
      // Supabase limpia la sesión local antes de solicitar el cierre remoto.
    }
  }

  @override
  void dispose() {
    _escucha.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sesion = _sesion;
    if (_esperando) {
      return const MarcoClub(
        titulo: 'Abriendo el club',
        child: LinearProgressIndicator(semanticsLabel: 'Comprobando la sesión'),
      );
    }
    // Va antes que la recuperación: sin el código, Auth tampoco deja cambiar
    // la contraseña (insufficient_aal).
    if (sesion != null && sesion.faltaCodigo) {
      return PedirCodigo(
        key: ValueKey(sesion.id),
        servicio: _servicio,
        conApp: sesion.conApp,
        conCorreo: sesion.conCorreo,
      );
    }
    if (sesion == null || sesion.recuperando) {
      return FormularioAcceso(
        key: ValueKey((sesion?.id, _acceso)),
        servicio: _servicio,
        recuperacion: sesion,
        avisoInicial: _aviso,
        alCaducar: () => _caducar(sesion?.id),
        alCambiarClave: () {
          if (sesion == null || _sesion?.id != sesion.id) return;
          setState(() => _sesion = SesionCuenta(sesion.id, sesion.correo));
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Contraseña actualizada.')),
          );
        },
      );
    }
    return _AreaCuenta(
      key: ValueKey(sesion.id),
      sesion: sesion,
      servicio: _servicio,
      servicioTemporadas: widget.servicioTemporadas,
      servicioSecciones: widget.servicioSecciones,
      servicioEquipo: widget.servicioEquipo,
      servicioAgenda: widget.servicioAgenda,
      alCaducar: () => _caducar(sesion.id),
    );
  }
}

// Todas las rutas privadas, incluidos los diálogos, pertenecen a esta sesión.
class _AreaCuenta extends StatefulWidget {
  const _AreaCuenta({
    super.key,
    required this.sesion,
    required this.servicio,
    required this.servicioTemporadas,
    required this.servicioSecciones,
    required this.servicioEquipo,
    required this.servicioAgenda,
    required this.alCaducar,
  });
  final SesionCuenta sesion;
  final ServicioCuenta servicio;
  final ServicioTemporadas? servicioTemporadas;
  final ServicioSecciones? servicioSecciones;
  final ServicioEquipo? servicioEquipo;
  final ServicioAgenda? servicioAgenda;
  final VoidCallback alCaducar;
  @override
  State<_AreaCuenta> createState() => _AreaCuentaState();
}

class _AreaCuentaState extends State<_AreaCuenta> {
  final _navegador = GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) => NavigatorPopHandler<Object?>(
    onPopWithResult: (_) => _navegador.currentState?.maybePop(),
    child: Navigator(
      key: _navegador,
      onGenerateRoute: (ajustes) => MaterialPageRoute<void>(
        settings: ajustes,
        builder: (context) => MisTemporadas(
          usuarioId: widget.sesion.id,
          correo: widget.sesion.correo,
          servicio: widget.servicioTemporadas,
          servicioSecciones: widget.servicioSecciones,
          servicioEquipo: widget.servicioEquipo,
          servicioAgenda: widget.servicioAgenda,
          alCaducar: widget.alCaducar,
          alPerfil: () async {
            final antes = UbicacionWeb.actual;
            UbicacionWeb.ir(UbicacionWeb.rutaPerfil, titulo: 'Mi perfil');
            await abrirPantallaTemporada<void>(
              context,
              PantallaMiCuenta(
                sesion: widget.sesion,
                servicio: widget.servicio,
                alCaducar: widget.alCaducar,
                servicioTemporadas: widget.servicioTemporadas,
                servicioEquipo: widget.servicioEquipo,
              ),
            );
            // Al cerrar sesión desde aquí, la dirección ya es la del acceso.
            if (UbicacionWeb.actual?.ruta != UbicacionWeb.rutaPerfil) return;
            if (antes == null) return UbicacionWeb.guardar(null);
            UbicacionWeb.ir(antes.ruta, titulo: antes.titulo);
          },
        ),
      ),
    ),
  );
}
