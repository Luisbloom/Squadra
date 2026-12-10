import 'package:flutter/material.dart';
import 'package:squadra/admin/servicio_admin.dart';
import 'package:squadra/admin/verificacion_admin.dart';
import 'package:squadra/tema/marco_club.dart';
import 'package:squadra/temporadas/marco_temporadas.dart';

/// «Mi perfil» → «Verificación en dos pasos»: los métodos en su propia
/// pantalla, con lo que hacer si se pierde el móvil.
class PantallaVerificacion extends StatelessWidget {
  const PantallaVerificacion({super.key, required this.servicio});
  final ServicioAdmin servicio;

  @override
  Widget build(BuildContext context) => MarcoClub(
    titulo: 'Verificación en dos pasos',
    descripcion: 'Además de la contraseña, al entrar te pedimos un código.',
    alVolver: () => Navigator.maybePop(context),
    etiquetaVolver: 'Volver a mi perfil',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        const Text(
          'Elige de dónde sale ese código: de una app del móvil, de tu '
          'correo o de cualquiera de los dos. Con los dos activos, eliges '
          'al entrar.',
        ),
        InterruptorVerificacion(servicio: servicio),
        const Text(
          '¿Has perdido el móvil? Al entrar, en la pantalla del código, pulsa '
          '«¿Has perdido el móvil?»: te enviaremos un código a tu correo para '
          'entrar y quitar la app. El panel de administración se abrirá 24 '
          'horas después.',
        ),
      ],
    ),
  );
}

/// En «Mi perfil»: activar o quitar la verificación en dos pasos. Activarla
/// abre el QR para la app del móvil; desde entonces el servidor exige el
/// código en cada inicio de sesión (privado.antes_de_cada_peticion).
class InterruptorVerificacion extends StatefulWidget {
  const InterruptorVerificacion({
    super.key,
    required this.servicio,
    this.bloqueado = false,
  });
  final ServicioAdmin servicio;
  final bool bloqueado;

  @override
  State<InterruptorVerificacion> createState() =>
      _InterruptorVerificacionState();
}

class _InterruptorVerificacionState extends State<InterruptorVerificacion> {
  bool? _activa;
  bool? _correo;
  bool _ocupado = false;
  String? _aviso;

  @override
  void initState() {
    super.initState();
    _leer();
  }

  Future<void> _leer() async {
    try {
      final estado = await widget.servicio.estadoVerificacion();
      if (mounted) setState(() => _activa = estado is! SinVerificacion);
    } catch (_) {
      // Sin Supabase (tests) o sin red: no se ofrece el interruptor.
    }
    try {
      final correo = await widget.servicio.correoActivo();
      if (mounted) setState(() => _correo = correo);
    } catch (_) {}
  }

  Future<void> _cambiarCorreo(bool activar) async {
    if (!activar && !await _confirmarQuitar()) return;
    setState(() {
      _ocupado = true;
      _aviso = null;
    });
    try {
      await widget.servicio.usarCorreo(activar);
      if (mounted) {
        setState(() {
          _correo = activar;
          _aviso = activar
              ? 'Código por correo activado.'
              : 'Código por correo desactivado.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _aviso = 'No se pudo cambiar. Vuelve a intentarlo.');
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _cambiar(bool activar) async {
    setState(() {
      _ocupado = true;
      _aviso = null;
    });
    try {
      if (activar) {
        final hecha = await abrirPantallaTemporada<bool>(
          context,
          VerificacionAdmin(servicio: widget.servicio, paraPanel: false),
        );
        if (hecha == true && mounted) {
          setState(() {
            _activa = true;
            _aviso = 'App de verificación activada.';
          });
        }
      } else if (await _confirmarQuitar()) {
        await widget.servicio.desactivarVerificacion();
        if (mounted) {
          setState(() {
            _activa = false;
            _aviso = 'App de verificación desactivada.';
          });
        }
      }
    } catch (_) {
      if (mounted) {
        setState(() => _aviso = 'No se pudo cambiar. Vuelve a intentarlo.');
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<bool> _confirmarQuitar() async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('¿Quitar la verificación en dos pasos?'),
          content: const Text(
            'Si no te queda otro método, volverás a entrar solo con tu '
            'contraseña. Si alguien la consigue, podrá entrar en tu cuenta.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Quitar'),
            ),
          ],
        ),
      ) ??
      false;

  @override
  Widget build(BuildContext context) {
    final activa = _activa;
    if (activa == null) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: activa,
          onChanged: _ocupado || widget.bloqueado ? null : _cambiar,
          title: const Text('App de verificación'),
          subtitle: Text(
            activa
                ? 'Al entrar con tu contraseña te pedimos el código de tu app '
                      'de verificación.'
                : 'Pide también un código de una app del móvil, como Google '
                      'Authenticator o Duo Mobile, además de la contraseña.',
          ),
        ),
        if (_correo case final correo?)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: correo,
            onChanged: _ocupado || widget.bloqueado ? null : _cambiarCorreo,
            title: const Text('Código por correo'),
            subtitle: Text(
              correo
                  ? 'Al entrar puedes recibir el código en tu correo'
                        '${activa ? ' en lugar de usar la app.' : '.'}'
                  : 'Pide un código enviado a tu correo además de la '
                        'contraseña. Con la app también activa, eliges al '
                        'entrar.',
            ),
          ),
        if (_aviso case final aviso?)
          Semantics(liveRegion: true, child: Text(aviso)),
      ],
    );
  }
}
