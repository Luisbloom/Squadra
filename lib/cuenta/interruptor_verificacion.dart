import 'package:flutter/material.dart';
import 'package:squadra/admin/servicio_admin.dart';
import 'package:squadra/admin/verificacion_admin.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/marco_temporadas.dart';

/// «Mi perfil» → «Verificación en dos pasos»: los métodos en una ventana,
/// con lo que hacer si se pierde el móvil.
Future<void> mostrarVerificacion(
  BuildContext context,
  ServicioAdmin servicio,
) => showDialog<void>(
  context: context,
  builder: (context) => _DialogoVerificacion(servicio: servicio),
);

class _DialogoVerificacion extends StatelessWidget {
  const _DialogoVerificacion({required this.servicio});
  final ServicioAdmin servicio;

  @override
  Widget build(BuildContext context) {
    final estrecho = MediaQuery.sizeOf(context).width < 480;
    final textos = Theme.of(context).textTheme;
    return Dialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: estrecho ? 12 : 40,
        vertical: 24,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: SingleChildScrollView(
          padding: EdgeInsets.all(estrecho ? 16 : 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              Row(
                spacing: 12,
                children: [
                  const CircleAvatar(
                    radius: 22,
                    backgroundColor: TemaSquadra.acentoSuave,
                    child: Icon(
                      Icons.verified_user_outlined,
                      color: TemaSquadra.accion,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      'Verificación en dos pasos',
                      style: textos.titleLarge,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cerrar',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              Text(
                'Además de la contraseña, al entrar te pedimos un código. '
                'Elige de dónde sale: de una app del móvil, de tu correo o '
                'de los dos (entonces eliges al entrar).',
                style: textos.bodyMedium?.copyWith(color: TemaSquadra.tenue),
              ),
              InterruptorVerificacion(servicio: servicio),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: TemaSquadra.elevada,
                  borderRadius: BorderRadius.circular(10),
                  border: const Border(
                    left: BorderSide(color: TemaSquadra.accion, width: 3),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 10,
                    children: [
                      const Icon(
                        Icons.phonelink_erase_outlined,
                        color: TemaSquadra.accion,
                        size: 20,
                      ),
                      Expanded(
                        child: Text(
                          '¿Has perdido el móvil? Al entrar, en la pantalla '
                          'del código, pulsa «¿Has perdido el móvil?»: te '
                          'enviaremos un código a tu correo para entrar y '
                          'quitar la app. El panel de administración se '
                          'abrirá 24 horas después.',
                          style: textos.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Cada método como una tarjeta con su icono e interruptor.
class _Metodo extends StatelessWidget {
  const _Metodo({
    required this.icono,
    required this.titulo,
    required this.detalle,
    required this.valor,
    required this.alCambiar,
  });
  final IconData icono;
  final String titulo;
  final String detalle;
  final bool valor;
  final ValueChanged<bool>? alCambiar;

  @override
  Widget build(BuildContext context) => Material(
    color: valor ? TemaSquadra.acentoSuave : TemaSquadra.elevada,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
      side: BorderSide(color: valor ? TemaSquadra.accion : TemaSquadra.borde),
    ),
    child: SwitchListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      secondary: Icon(
        icono,
        color: valor ? TemaSquadra.accion : TemaSquadra.icono,
      ),
      value: valor,
      onChanged: alCambiar,
      title: Text(titulo),
      subtitle: Text(detalle),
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
      spacing: 10,
      children: [
        _Metodo(
          icono: Icons.phone_android_outlined,
          titulo: 'App de verificación',
          valor: activa,
          alCambiar: _ocupado || widget.bloqueado ? null : _cambiar,
          detalle: activa
              ? 'Activa. Al entrar te pedimos el código de tu app.'
              : 'Un código de Google Authenticator, Duo Mobile u otra app '
                    'del móvil.',
        ),
        if (_correo case final correo?)
          _Metodo(
            icono: Icons.mark_email_read_outlined,
            titulo: 'Código por correo',
            valor: correo,
            alCambiar: _ocupado || widget.bloqueado ? null : _cambiarCorreo,
            detalle: correo
                ? 'Activo. Al entrar puedes recibir el código en tu correo.'
                : 'Te enviamos un código de 6 cifras a tu correo al entrar.',
          ),
        if (_aviso case final aviso?)
          Semantics(liveRegion: true, child: Text(aviso)),
      ],
    );
  }
}
