import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/tema/tema_squadra.dart';

enum _Modo { app, correo, perdida }

/// Si la cuenta tiene verificación en dos pasos, la contraseña sola no abre
/// Squadra: el servidor rechaza todo hasta que se escribe el código de 6
/// cifras de la app (Google Authenticator, Duo Mobile…) o del correo, según lo
/// que la cuenta haya elegido. Con el móvil perdido, un código por correo deja
/// entrar y quita la app. Al confirmar, la sesión cambia y la puerta abre.
class PedirCodigo extends StatefulWidget {
  const PedirCodigo({
    super.key,
    required this.servicio,
    this.conApp = true,
    this.conCorreo = false,
  });
  final ServicioCuenta servicio;
  final bool conApp;
  final bool conCorreo;

  @override
  State<PedirCodigo> createState() => _PedirCodigoState();
}

class _PedirCodigoState extends State<PedirCodigo> {
  final _codigo = TextEditingController();
  late _Modo _modo = widget.conApp ? _Modo.app : _Modo.correo;
  bool _enviado = false;
  String? _error;
  String? _aviso;
  bool _ocupado = false;

  @override
  void dispose() {
    _codigo.dispose();
    super.dispose();
  }

  Future<void> _verificar() async {
    final codigo = _codigo.text.trim();
    if (codigo.length != 6 || _ocupado) return;
    setState(() {
      _ocupado = true;
      _error = null;
    });
    try {
      if (_modo == _Modo.app) {
        await widget.servicio.confirmarCodigo(codigo);
      } else {
        await widget.servicio.confirmarCodigoCorreo(codigo);
      }
    } catch (e) {
      _codigo.clear();
      if (mounted) {
        setState(
          () => _error = e is ErrorCuenta
              ? e.mensaje
              : 'No se pudo comprobar el código. Vuelve a intentarlo.',
        );
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  void _cambiar(_Modo modo) => setState(() {
    _modo = modo;
    _enviado = false;
    _error = null;
    _aviso = null;
    _codigo.clear();
  });

  Future<void> _enviar() async {
    if (_ocupado) return;
    setState(() {
      _ocupado = true;
      _error = null;
      _aviso = null;
    });
    try {
      await widget.servicio.enviarCodigoCorreo(
        perdiLaApp: _modo == _Modo.perdida,
      );
      if (mounted) {
        setState(() {
          _enviado = true;
          _aviso = 'Te hemos enviado un código. Caduca en 15 minutos.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => _error = e is ErrorCuenta
              ? e.mensaje
              : 'No se pudo enviar el correo. Vuelve a intentarlo.',
        );
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  String get _explicacion => switch (_modo) {
    _Modo.app =>
      'Escribe el código de 6 cifras de tu app de verificación '
          'para entrar en Squadra.',
    _Modo.correo =>
      'Te enviaremos un código de 6 cifras a tu correo para '
          'entrar en Squadra.',
    _Modo.perdida =>
      'Te enviaremos un código a tu correo. Al escribirlo entrarás y '
          'se quitará tu app de verificación; después podrás activar otra '
          'en Mi perfil. Si eres administrador, el panel se abrirá 24 horas '
          'después.',
  };

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Verificación en dos pasos'),
      automaticallyImplyLeading: false,
      actions: [
        TextButton(
          onPressed: _ocupado ? null : widget.servicio.salir,
          child: const Text('Salir'),
        ),
      ],
    ),
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              const Icon(
                Icons.verified_user_outlined,
                size: 40,
                color: TemaSquadra.accion,
              ),
              Text(_explicacion, textAlign: TextAlign.center),
              if (_modo != _Modo.app)
                OutlinedButton(
                  onPressed: _ocupado ? null : _enviar,
                  child: Text(
                    _enviado
                        ? 'Enviar otro código'
                        : 'Enviar código a mi correo',
                  ),
                ),
              if (_aviso case final aviso?)
                Semantics(
                  liveRegion: true,
                  child: Text(aviso, textAlign: TextAlign.center),
                ),
              if (_modo == _Modo.app || _enviado) ...[
                TextField(
                  controller: _codigo,
                  autofocus: true,
                  enabled: !_ocupado,
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  maxLength: 6,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 24, letterSpacing: 8),
                  decoration: const InputDecoration(
                    labelText: 'Código de 6 cifras',
                    counterText: '',
                  ),
                  onChanged: (v) {
                    if (v.length == 6) _verificar();
                  },
                  onSubmitted: (_) => _verificar(),
                ),
                if (_error != null)
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: TemaSquadra.negativo),
                    ),
                  ),
                FilledButton(
                  onPressed: _ocupado ? null : _verificar,
                  child: const Text('Verificar'),
                ),
              ],
              if (_modo != _Modo.app && widget.conApp)
                TextButton(
                  onPressed: _ocupado ? null : () => _cambiar(_Modo.app),
                  child: const Text('Usar mi app de verificación'),
                ),
              if (_modo != _Modo.correo && widget.conCorreo)
                TextButton(
                  onPressed: _ocupado ? null : () => _cambiar(_Modo.correo),
                  child: const Text('Recibir un código por correo'),
                ),
              if (_modo == _Modo.app)
                TextButton(
                  onPressed: _ocupado ? null : () => _cambiar(_Modo.perdida),
                  child: const Text('¿Has perdido el móvil?'),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
