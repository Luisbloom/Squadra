import 'dart:async';

import 'package:squadra/comun/avisos.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
  }) : temporada = null;

  const FormularioInvitacion.crear({
    super.key,
    required this.usuarioId,
    required Temporada this.temporada,
    required this.alCaducar,
    this.servicio,
  }) : correoCuenta = null,
       alPerfil = null;

  final String usuarioId;
  final String? correoCuenta;
  final VoidCallback? alPerfil;
  final VoidCallback alCaducar;
  final Temporada? temporada;
  final ServicioEquipo? servicio;

  @override
  State<FormularioInvitacion> createState() => _FormularioInvitacionState();
}

class _FormularioInvitacionState extends State<FormularioInvitacion> {
  final _formulario = GlobalKey<FormState>();
  final _campo = TextEditingController();
  late final _servicio = widget.servicio ?? EquipoSupabase();
  String _cargo = 'jugador';
  ({String correo, String cargo, String codigo})? _intento;
  bool _enviando = false, _creada = false, _copiado = false;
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
    final valor = _campo.text.trim().toLowerCase();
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

  Future<void> _copiar() async {
    try {
      await Clipboard.setData(ClipboardData(text: _intento!.codigo));
      if (mounted) {
        setState(() {
          _copiado = true;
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
                  'Comparte este código con ${_intento!.correo}. Podrá usarlo en «Unirse con código» desde Mis temporadas.',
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
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: SelectableText(
                          _intento!.codigo,
                          semanticsLabel:
                              'Código de invitación · ${_intento!.codigo}',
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
                  icon: Icon(_copiado ? Icons.check : Icons.copy_outlined),
                  label: Text(_copiado ? 'Código copiado' : 'Copiar código'),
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
                      return esCodigoInvitacion(valor.toLowerCase())
                          ? null
                          : 'Pega el código de invitación completo.';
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
