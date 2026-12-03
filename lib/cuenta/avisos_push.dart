import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:squadra/cuenta/navegador_push.dart' as navegador;
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Avisos push en este dispositivo: activarlos, saber si lo están y quitarlos.
abstract interface class ServicioAvisos {
  bool get disponible;
  bool get bloqueados;
  Future<bool> activos(String cuenta);
  Future<void> activar(String cuenta);
  Future<void> desactivar(String cuenta);
}

class AvisosNavegador implements ServicioAvisos {
  AvisosNavegador({this.cliente});

  final SupabaseClient? cliente;
  SupabaseClient get _supabase => cliente ?? Supabase.instance.client;

  void _comprobarCuenta(String cuenta) {
    if (_supabase.auth.currentUser?.id != cuenta) throw const SesionCaducada();
  }

  @override
  bool get disponible => navegador.pushAdmitido;

  @override
  bool get bloqueados => navegador.pushDenegado;

  Future<String?> _endpoint() async {
    final actual = await navegador.suscripcionActual();
    if (actual.isEmpty) return null;
    return (jsonDecode(actual) as Map<String, dynamic>)['endpoint'] as String?;
  }

  @override
  Future<bool> activos(String cuenta) async {
    _comprobarCuenta(cuenta);
    final endpoint = await _endpoint();
    if (endpoint == null) return false;
    return await _supabase.rpc<bool>(
      'push_activo',
      params: {'p_endpoint': endpoint},
    );
  }

  @override
  Future<void> activar(String cuenta) async {
    _comprobarCuenta(cuenta);
    final clave = await _supabase.rpc<String?>('clave_push');
    if (clave == null) {
      throw const ErrorCuenta('Los avisos aún no están configurados.');
    }
    final datos = jsonDecode(
      await navegador.suscribirPush(clave),
    ) as Map<String, dynamic>;
    final claves = datos['keys'] as Map<String, dynamic>;
    _comprobarCuenta(cuenta);
    await _supabase.rpc<void>(
      'activar_push',
      params: {
        'p_endpoint': datos['endpoint'],
        'p_p256dh': claves['p256dh'],
        'p_auth': claves['auth'],
      },
    );
  }

  @override
  Future<void> desactivar(String cuenta) async {
    final endpoint = await _endpoint();
    if (endpoint != null && _supabase.auth.currentUser?.id == cuenta) {
      await _supabase.rpc<void>(
        'desactivar_push',
        params: {'p_endpoint': endpoint},
      );
    }
    await navegador.cancelarPush();
  }
}

String _mensaje(Object causa) => switch (causa) {
  ErrorCuenta(:final mensaje) => mensaje,
  PostgrestException(:final message)
      when const {
        'Este navegador usa un servicio de avisos no admitido.',
        'Suscripción de avisos no válida.',
        'Ya tienes los avisos activados en 10 dispositivos.',
      }.contains(message) =>
    message,
  _ when causa.toString().contains('bloqueado las notificaciones') =>
    'Has bloqueado las notificaciones de Squadra en este navegador. '
        'Permítelas desde el candado de la barra de direcciones.',
  _ => 'No se pudieron cambiar los avisos. Vuelve a intentarlo.',
};

/// Interruptor de Mi perfil. No se muestra donde no hay avisos.
class InterruptorAvisos extends StatefulWidget {
  const InterruptorAvisos({
    super.key,
    required this.cuenta,
    required this.servicio,
    required this.alCaducar,
  });

  final String cuenta;
  final ServicioAvisos servicio;
  final VoidCallback alCaducar;

  @override
  State<InterruptorAvisos> createState() => _InterruptorAvisosState();
}

class _InterruptorAvisosState extends State<InterruptorAvisos> {
  bool? _activos;
  bool _ocupado = false;
  String? _aviso;

  @override
  void initState() {
    super.initState();
    if (widget.servicio.disponible) _leer();
  }

  Future<void> _leer() async {
    try {
      final activos = await widget.servicio.activos(widget.cuenta);
      if (mounted) setState(() => _activos = activos);
    } catch (causa) {
      if (!mounted) return;
      if (causa is SesionCaducada) return widget.alCaducar();
      setState(() {
        _activos = false;
        _aviso = 'No se pudo comprobar si los avisos están activos.';
      });
    }
  }

  Future<void> _cambiar(bool activar) async {
    setState(() {
      _ocupado = true;
      _aviso = null;
    });
    try {
      if (activar) {
        await widget.servicio.activar(widget.cuenta);
      } else {
        await widget.servicio.desactivar(widget.cuenta);
      }
      if (!mounted) return;
      setState(() {
        _activos = activar;
        _aviso = activar
            ? 'Avisos activados en este dispositivo.'
            : 'Avisos desactivados en este dispositivo.';
      });
    } catch (causa) {
      if (!mounted) return;
      if (causa is SesionCaducada) return widget.alCaducar();
      setState(() => _aviso = _mensaje(causa));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.servicio.disponible) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _activos ?? false,
          onChanged: _activos == null || _ocupado ? null : _cambiar,
          title: const Text('Avisos en este dispositivo'),
          subtitle: Text(
            widget.servicio.bloqueados
                ? 'Las notificaciones están bloqueadas en este navegador. '
                      'Permítelas desde el candado de la barra de direcciones.'
                : 'Cuando entres en una convocatoria, seas el primero de la '
                      'lista de espera y la víspera de cada partido.',
          ),
        ),
        if (_aviso case final aviso?)
          Semantics(liveRegion: true, child: Text(aviso)),
      ],
    );
  }
}
