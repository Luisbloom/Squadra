import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:squadra/admin/panel_admin.dart';
import 'package:squadra/admin/servicio_admin.dart';
import 'package:squadra/tema/tema_squadra.dart';

/// Antes del panel, la verificación en dos pasos: la primera vez se escanea un
/// QR con una app como Google Authenticator o Duo Mobile; después, cada vez
/// que se entra con contraseña, se pide el código de 6 cifras de esa app. La
/// base de datos rechaza las funciones del panel sin este paso.
/// Con [paraPanel] en falso es el alta desde «Mi perfil»: al confirmar el
/// código cierra la pantalla devolviendo `true`.
class VerificacionAdmin extends StatefulWidget {
  const VerificacionAdmin({
    super.key,
    required this.servicio,
    this.paraPanel = true,
  });
  final ServicioAdmin servicio;
  final bool paraPanel;

  @override
  State<VerificacionAdmin> createState() => _VerificacionAdminState();
}

class _VerificacionAdminState extends State<VerificacionAdmin> {
  final _codigo = TextEditingController();
  EstadoVerificacion? _estado;
  AltaVerificacion? _alta;
  String? _error;
  bool _ocupado = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _codigo.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    try {
      final estado = await widget.servicio.estadoVerificacion();
      final alta = estado is SinVerificacion
          ? await widget.servicio.altaVerificacion()
          : null;
      if (mounted) {
        setState(() {
          _estado = estado;
          _alta = alta;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _error =
              'No se pudo preparar la verificación. Vuelve a intentarlo.',
        );
      }
    }
  }

  Future<void> _verificar() async {
    final codigo = _codigo.text.trim();
    final factor = _alta?.factor ?? (_estado as FaltaCodigo?)?.factor;
    if (factor == null || codigo.length != 6 || _ocupado) return;
    setState(() {
      _ocupado = true;
      _error = null;
    });
    try {
      await widget.servicio.verificar(factor, codigo);
      if (!mounted) return;
      if (!widget.paraPanel) {
        Navigator.pop(context, true);
        return;
      }
      setState(() => _estado = const Verificada());
    } catch (e) {
      _codigo.clear();
      if (mounted) {
        setState(
          () => _error = e is ErrorAdmin
              ? e.mensaje
              : 'No se pudo comprobar el código. Vuelve a intentarlo.',
        );
      }
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_estado is Verificada && widget.paraPanel) {
      return PanelAdmin(servicio: widget.servicio);
    }
    final alta = _alta;
    return Scaffold(
      appBar: AppBar(title: const Text('Verificación en dos pasos')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: _estado == null && _error == null
                ? const CircularProgressIndicator()
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 16,
                    children: [
                      const Icon(
                        Icons.verified_user_outlined,
                        size: 40,
                        color: TemaSquadra.accion,
                      ),
                      if (alta != null) ...[
                        Text(
                          widget.paraPanel
                              ? 'Protege el panel de administración'
                              : 'Protege tu cuenta',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Text(
                          '1. Instala Google Authenticator, Duo Mobile u otra '
                          'app de verificación en tu móvil.\n'
                          '2. Añade una cuenta escaneando este código QR.\n'
                          '3. Escribe el código de 6 cifras que te muestra.',
                        ),
                        if (!widget.paraPanel)
                          const Text(
                            'Desde entonces, al entrar con tu contraseña te '
                            'pediremos también el código de la app.',
                            style: TextStyle(fontSize: 13),
                          ),
                        Center(
                          child: Container(
                            color: Colors.white,
                            padding: const EdgeInsets.all(12),
                            child: QrImageView(
                              data: alta.enlace,
                              size: 200,
                              semanticsLabel:
                                  'Código QR para la app de verificación',
                            ),
                          ),
                        ),
                        const Text(
                          '¿No puedes escanearlo? Escribe esta clave en la app:',
                          style: TextStyle(fontSize: 13),
                        ),
                        SelectableText(
                          alta.clave,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontFeatures: [FontFeature.tabularFigures()],
                            letterSpacing: 1.5,
                          ),
                        ),
                      ] else if (_estado is FaltaCodigo)
                        const Text(
                          'Escribe el código de 6 cifras de tu app de '
                          'verificación para entrar al panel.',
                          textAlign: TextAlign.center,
                        ),
                      if (_estado != null)
                        TextField(
                          controller: _codigo,
                          autofocus: true,
                          enabled: !_ocupado,
                          keyboardType: TextInputType.number,
                          autofillHints: const [AutofillHints.oneTimeCode],
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                          ],
                          maxLength: 6,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 24,
                            letterSpacing: 8,
                          ),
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
                      if (_estado != null)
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
}
