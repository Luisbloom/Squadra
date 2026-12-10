import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/tema/tema_squadra.dart';

/// Si la cuenta tiene una app de verificación (Google Authenticator, Duo
/// Mobile…), la contraseña sola no abre Squadra: el servidor rechaza todo
/// hasta que se escribe el código de 6 cifras. Al confirmarlo, la sesión
/// cambia y la puerta muestra la app.
class PedirCodigo extends StatefulWidget {
  const PedirCodigo({super.key, required this.servicio});
  final ServicioCuenta servicio;

  @override
  State<PedirCodigo> createState() => _PedirCodigoState();
}

class _PedirCodigoState extends State<PedirCodigo> {
  final _codigo = TextEditingController();
  String? _error;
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
      await widget.servicio.confirmarCodigo(codigo);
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
              const Text(
                'Escribe el código de 6 cifras de tu app de verificación '
                'para entrar en Squadra.',
                textAlign: TextAlign.center,
              ),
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
          ),
        ),
      ),
    ),
  );
}
