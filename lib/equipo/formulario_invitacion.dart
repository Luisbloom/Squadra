import 'dart:async';

import 'package:squadra/comun/avisos.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/tema/marco_club.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';

class SelectorCargo extends StatelessWidget {
  const SelectorCargo({
    super.key,
    required this.valor,
    required this.alCambiar,
  });

  final String valor;
  final ValueChanged<String?>? alCambiar;

  @override
  Widget build(BuildContext context) => DropdownButtonFormField<String>(
    initialValue: valor,
    isExpanded: true,
    decoration: const InputDecoration(labelText: 'Cargo en el equipo'),
    items: [
      for (final cargo in ['jugador', 'capitan', 'entrenador'])
        DropdownMenuItem(
          value: cargo,
          child: Text(
            '${nombreCargoEquipo(cargo)} · ${nombreRolEquipo(cargo)}',
          ),
        ),
    ],
    onChanged: alCambiar,
  );
}

class FormularioInvitacion extends StatefulWidget {
  const FormularioInvitacion.unirse({
    super.key,
    required this.usuarioId,
    required this.correoCuenta,
    required this.alPerfil,
    required this.alCaducar,
    this.servicio,
    this.codigo,
  }) : temporada = null;

  const FormularioInvitacion.crear({
    super.key,
    required this.usuarioId,
    required Temporada this.temporada,
    required this.alCaducar,
    this.servicio,
  }) : correoCuenta = null,
       alPerfil = null,
       codigo = null;

  final String usuarioId;
  final String? correoCuenta;
  final VoidCallback? alPerfil;
  final VoidCallback alCaducar;
  final Temporada? temporada;
  final ServicioEquipo? servicio;

  /// Código que llega del enlace o del QR de la invitación.
  final String? codigo;

  @override
  State<FormularioInvitacion> createState() => _FormularioInvitacionState();
}

class _FormularioInvitacionState extends State<FormularioInvitacion> {
  final _formulario = GlobalKey<FormState>();
  late final _campo = TextEditingController(text: widget.codigo);
  late final _servicio = widget.servicio ?? EquipoSupabase();
  String _cargo = 'jugador';
  ({String correo, String cargo, String codigo})? _intento;
  bool _enviando = false, _creada = false;
  bool? _copiadoEnlace; // null: aún no se ha copiado nada
  String? _estadoCorreo;
  ErrorCuenta? _error;

  bool get _crear => widget.temporada != null;
  bool get _soloLectura => _crear && _error is TemporadaSoloLectura;

  @override
  void dispose() {
    _campo.dispose();
    super.dispose();
  }

  Future<void> _enviar() async {
    if (_enviando ||
        _creada ||
        _soloLectura ||
        !_formulario.currentState!.validate()) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _enviando = true;
      _error = null;
    });
    final valor = _crear
        ? _campo.text.trim().toLowerCase()
        : leerCodigoInvitacion(_campo.text)!;
    try {
      final temporada = widget.temporada;
      if (temporada == null) {
        final id = await _servicio.aceptar(widget.usuarioId, valor);
        if (mounted) Navigator.pop(context, id);
      } else {
        // Una respuesta perdida se reintenta con el mismo código y destinatario.
        if (_intento?.correo != valor || _intento?.cargo != _cargo) {
          _intento = (
            correo: valor,
            cargo: _cargo,
            codigo: nuevoCodigoInvitacion(),
          );
        }
        final invitacion = await _servicio.crear(
          widget.usuarioId,
          temporada.id,
          valor,
          _cargo,
          _intento!.codigo,
        );
        if (mounted) setState(() => _creada = true);
        unawaited(_notificar(invitacion, _intento!.codigo));
      }
    } catch (causa) {
      if (!mounted) return;
      final error = interpretarErrorEquipo(causa);
      if (error is SesionCaducada) {
        widget.alCaducar();
      } else {
        setState(() => _error = error);
      }
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  Future<void> _notificar(String invitacion, String codigo) async {
    String mensaje;
    try {
      await avisarPorCorreo('invitacion', invitacion, codigo: codigo);
      mensaje = 'El servicio de correo ha aceptado el aviso.';
    } catch (_) {
      mensaje = 'Envío del correo sin confirmar. Puedes compartir el código.';
    }
    if (mounted) setState(() => _estadoCorreo = mensaje);
  }

  Future<void> _copiar({bool enlace = false}) async {
    final codigo = _intento!.codigo;
    try {
      await Clipboard.setData(
        ClipboardData(
          text: enlace
              ? enlaceInvitacion(codigo)
              : mostrarCodigoInvitacion(codigo),
        ),
      );
      if (mounted) {
        setState(() {
          _copiadoEnlace = enlace;
          _error = null;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _error = const ErrorCuenta(
            'Selecciona el código para copiarlo manualmente.',
          );
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final disponible = !_enviando && !_soloLectura;
    return PopScope(
      canPop: !_enviando,
      child: MarcoClub(
        panel: true,
        color: TemaSquadra.colorPlantilla,
        titulo: _creada
            ? 'Invitación creada'
            : _crear
            ? 'Invitar al equipo'
            : 'Unirse con código',
        descripcion: _crear
            ? widget.temporada!.datos.nombre
            : 'Usa el código con la cuenta a la que invitaron.',
        alVolver: _enviando ? null : () => Navigator.pop(context),
        etiquetaVolver: _crear ? 'Volver al equipo' : 'Volver a mis temporadas',
        child: Form(
          key: _formulario,
          autovalidateMode: AutovalidateMode.onUserInteractionIfError,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              if (_creada) ...[
                Semantics(
                  liveRegion: true,
                  child: Text(_estadoCorreo ?? 'Enviando el aviso por correo…'),
                ),
                Text(
                  'Que ${_intento!.correo} escanee el QR con la cámara del móvil, o compártele el código o el enlace. También puede escribirlo en «Unirse con código», en Mis temporadas.',
                ),
                // El código grande, para pasarlo por el grupo del equipo.
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(
                      color: TemaSquadra.colorPlantilla,
                      width: 2,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      const Text(
                        'Código de invitación',
                        style: TextStyle(color: TemaSquadra.tenue),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        color: Colors.white,
                        padding: const EdgeInsets.all(10),
                        child: QrImageView(
                          data: enlaceInvitacion(_intento!.codigo),
                          size: 180,
                          semanticsLabel: 'Código QR de la invitación',
                        ),
                      ),
                      const SizedBox(height: 8),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: SelectableText(
                          mostrarCodigoInvitacion(_intento!.codigo),
                          semanticsLabel:
                              'Código de invitación · ${mostrarCodigoInvitacion(_intento!.codigo)}',
                          style: const TextStyle(
                            fontFamily: TemaSquadra.marcador,
                            fontWeight: FontWeight.w600,
                            fontSize: 44,
                            letterSpacing: 1.5,
                            color: TemaSquadra.colorPlantilla,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Text(
                  'Copia el código antes de salir. Caduca en siete días.',
                ),
                FilledButton.icon(
                  onPressed: _copiar,
                  icon: Icon(
                    _copiadoEnlace == false ? Icons.check : Icons.copy_outlined,
                  ),
                  label: Text(
                    _copiadoEnlace == false
                        ? 'Código copiado'
                        : 'Copiar código',
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => _copiar(enlace: true),
                  icon: Icon(_copiadoEnlace == true ? Icons.check : Icons.link),
                  label: Text(
                    _copiadoEnlace == true ? 'Enlace copiado' : 'Copiar enlace',
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Volver al equipo'),
                ),
              ] else ...[
                if (widget.correoCuenta case final String correo
                    when correo.isNotEmpty)
                  Text('Cuenta actual · $correo'),
                TextFormField(
                  controller: _campo,
                  enabled: disponible,
                  inputFormatters: [LengthLimitingTextInputFormatter(254)],
                  autocorrect: false,
                  enableSuggestions: false,
                  keyboardType: _crear
                      ? TextInputType.emailAddress
                      : TextInputType.text,
                  textInputAction: _crear
                      ? TextInputAction.next
                      : TextInputAction.done,
                  onFieldSubmitted: _crear ? null : (_) => _enviar(),
                  decoration: InputDecoration(
                    labelText: _crear
                        ? 'Correo de la persona invitada'
                        : 'Código de invitación',
                  ),
                  validator: (entrada) {
                    final valor = entrada?.trim() ?? '';
                    if (!_crear) {
                      return esCodigoInvitacion(valor)
                          ? null
                          : 'Escribe el código de 8 caracteres (por ejemplo, K7QM-2XPA).';
                    }
                    return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(valor)
                        ? null
                        : 'Escribe un correo válido.';
                  },
                ),
                if (_crear) ...[
                  SelectorCargo(
                    valor: _cargo,
                    alCambiar: disponible
                        ? (valor) => setState(() => _cargo = valor!)
                        : null,
                  ),
                  Text(
                    _cargo == 'jugador'
                        ? 'El jugador puede consultar el contenido de la temporada.'
                        : 'Puede añadir actividades, gastos y documentos, y editar los que cree.',
                  ),
                ],
              ],
              if (_error case final error?)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    error.mensaje,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              if (_enviando)
                const LinearProgressIndicator(
                  semanticsLabel: 'Procesando invitación',
                ),
              if (!_creada)
                FilledButton(
                  onPressed: _soloLectura
                      ? () => Navigator.pop(context)
                      : _enviando
                      ? null
                      : _enviar,
                  child: Text(
                    _soloLectura
                        ? 'Volver al equipo'
                        : _crear
                        ? 'Crear invitación'
                        : 'Unirme al equipo',
                  ),
                ),
              if (!_crear && _error != null)
                TextButton(
                  onPressed: _enviando ? null : widget.alPerfil,
                  child: const Text('Ir a mi perfil'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
