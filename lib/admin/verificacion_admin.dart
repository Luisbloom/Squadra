import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:squadra/admin/panel_admin.dart';
import 'package:squadra/admin/servicio_admin.dart';
import 'package:squadra/tema/tema_squadra.dart';

/// Antes del panel, la verificación en dos pasos: la primera vez se escanea un
/// QR con una app como Google Authenticator o Duo Mobile. Para abrir el panel
/// se consulta al servidor cuánto tiempo sigue vigente el último código.
/// Con [paraPanel] en falso es el alta desde «Mi perfil»: al confirmar el
/// código cierra la pantalla devolviendo `true`.
class VerificacionAdmin extends StatefulWidget {
  const VerificacionAdmin({
    super.key,
    required this.servicio,
    this.paraPanel = true,
    this.factorParaConfirmar,
  });
  final ServicioAdmin servicio;
  final bool paraPanel;
  final String? factorParaConfirmar;

  @override
  State<VerificacionAdmin> createState() => _VerificacionAdminState();
}

class _VerificacionAdminState extends State<VerificacionAdmin>
    with WidgetsBindingObserver {
  final _codigo = TextEditingController();
  EstadoVerificacion? _estado;
  AltaVerificacion? _alta;
  String? _error;
  bool _ocupado = false;
  Timer? _caducidad;
  DateTime? _vence;
  String? _sesion;
  StreamSubscription<String?>? _cambios;
  bool _sesionCerrada = false;

  @override
  void initState() {
    super.initState();
    if (widget.paraPanel) {
      WidgetsBinding.instance.addObserver(this);
      _sesion = widget.servicio.sesionPanel;
      _cambios = widget.servicio.cambiosSesionPanel.listen((sesion) {
        if (sesion != _sesion) _cerrarSesion();
      }, onError: (Object _) => _cerrarSesion());
    }
    _cargar();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _caducidad?.cancel();
    _cambios?.cancel();
    _codigo.dispose();
    super.dispose();
  }

  bool get _mismaSesion =>
      mounted &&
      !_sesionCerrada &&
      _sesion != null &&
      widget.servicio.sesionPanel == _sesion;

  void _cerrarDialogos() {
    final ruta = ModalRoute.of(context);
    if (ruta != null && ruta.isActive && !ruta.isCurrent) {
      Navigator.of(context).popUntil((otra) => otra == ruta);
    }
  }

  void _cerrarSesion() {
    if (!mounted || _sesionCerrada) return;
    _sesionCerrada = true;
    _caducidad?.cancel();
    if (_estado is Verificada) _cerrarDialogos();
    _codigo.clear();
    setState(() {
      _estado = null;
      _alta = null;
      _error = 'La sesión ha cambiado. Vuelve a abrir el panel.';
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState estado) {
    final vence = _vence;
    if (estado == AppLifecycleState.resumed &&
        vence != null &&
        !DateTime.now().isBefore(vence)) {
      _bloquearPanel();
    }
  }

  void _bloquearPanel() {
    if (!mounted || _sesionCerrada) return;
    _vence = null;
    _caducidad?.cancel();
    _cerrarDialogos();
    _codigo.clear();
    setState(() {
      _estado = null;
      _alta = null;
      _error = null;
    });
    _cargar(pedirCodigo: true);
  }

  Future<void> _autorizar({required bool entrada}) async {
    if (!_mismaSesion) throw const ErrorAdmin('Vuelve a abrir el panel.');
    final inicio = DateTime.now();
    final segundos = await widget.servicio.vigenciaPanel();
    if (!_mismaSesion) throw const ErrorAdmin('Vuelve a abrir el panel.');
    if (entrada) await widget.servicio.registrarEntrada();
    if (!_mismaSesion) throw const ErrorAdmin('Vuelve a abrir el panel.');
    final vence = inicio.add(Duration(seconds: segundos));
    final plazo = vence.difference(DateTime.now());
    if (plazo <= Duration.zero) throw const CodigoAdminCaducado();
    _vence = vence;
    _caducidad?.cancel();
    _caducidad = Timer(plazo, _bloquearPanel);
  }

  Future<bool> _confirmarOperacion() async {
    if (!_mismaSesion || _estado is! Verificada) return false;
    final factor = await widget.servicio.factorPanel();
    if (!_mismaSesion || !mounted || _estado is! Verificada) return false;
    final confirmada = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => VerificacionAdmin(
          servicio: widget.servicio,
          paraPanel: false,
          factorParaConfirmar: factor,
        ),
      ),
    );
    if (confirmada != true || !_mismaSesion || _estado is! Verificada) {
      return false;
    }
    await _autorizar(entrada: false);
    return _mismaSesion && _estado is Verificada;
  }

  Future<void> _cargar({bool pedirCodigo = false}) async {
    try {
      if (widget.paraPanel && !_mismaSesion) {
        _cerrarSesion();
        return;
      }
      final factor = widget.factorParaConfirmar;
      var estado = factor != null
          ? FaltaCodigo(factor)
          : await widget.servicio.estadoVerificacion();
      if (!mounted || _sesionCerrada) return;
      if (widget.paraPanel && estado is Verificada) {
        if (!pedirCodigo) {
          try {
            await _autorizar(entrada: true);
          } catch (e) {
            if (!CodigoAdminCaducado.reconoce(e)) rethrow;
            pedirCodigo = true;
          }
        }
        if (pedirCodigo) {
          estado = FaltaCodigo(await widget.servicio.factorPanel());
        }
      }
      if (!mounted || _sesionCerrada) return;
      final alta = estado is SinVerificacion
          ? await widget.servicio.altaVerificacion()
          : null;
      if (mounted && !_sesionCerrada) {
        setState(() {
          _estado = estado;
          _alta = alta;
        });
      }
    } catch (_) {
      if (mounted && !_sesionCerrada) {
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
        if (ModalRoute.of(context)?.isCurrent == true) {
          Navigator.pop(context, true);
        }
        return;
      }
      _codigo.clear();
      if (_sesionCerrada) return;
      setState(() {
        _alta = null;
        _estado = null;
      });
      await _autorizar(entrada: true);
      if (mounted && !_sesionCerrada) {
        setState(() {
          _alta = null;
          _estado = const Verificada();
        });
      }
    } catch (e) {
      if (mounted && !_sesionCerrada) {
        _codigo.clear();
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
      return PanelAdmin(
        servicio: widget.servicio,
        confirmarCodigo: _confirmarOperacion,
      );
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
                        Text(
                          widget.factorParaConfirmar == null
                              ? 'Escribe el código de 6 cifras de tu app de verificación para entrar al panel.'
                              : 'Confirma la operación con un nuevo código de tu app de verificación.',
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
                      if (_error != null && _estado == null && !_sesionCerrada)
                        TextButton(
                          onPressed: () {
                            setState(() => _error = null);
                            _cargar();
                          },
                          child: const Text('Reintentar'),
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
