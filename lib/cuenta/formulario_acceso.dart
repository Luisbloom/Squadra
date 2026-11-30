import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/plantilla/carta_jugador.dart';
import 'package:squadra/tema/marco_club.dart';
import 'package:squadra/tema/tema_squadra.dart';

enum _Paso { entrar, alta, pedirEnlace, cambiarClave }

class FormularioAcceso extends StatefulWidget {
  const FormularioAcceso({
    super.key,
    required this.servicio,
    this.recuperacion,
    this.avisoInicial,
    required this.alCambiarClave,
    required this.alCaducar,
  });
  final ServicioCuenta servicio;
  final SesionCuenta? recuperacion;
  final String? avisoInicial;
  final VoidCallback alCambiarClave;
  final VoidCallback alCaducar;

  @override
  State<FormularioAcceso> createState() => _FormularioAccesoState();
}

class _FormularioAccesoState extends State<FormularioAcceso> {
  late _Paso _paso = widget.recuperacion == null
      ? _Paso.entrar
      : _Paso.cambiarClave;
  var _formulario = GlobalKey<FormState>();
  final _nombre = TextEditingController();
  final _correo = TextEditingController();
  final _clave = TextEditingController();
  late String? _mensaje = widget.avisoInicial;
  late bool _esError = _mensaje != null;
  bool _enviando = false;
  bool _oculta = true;

  void _ir(_Paso paso, {String? mensaje}) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _paso = paso;
      _formulario = GlobalKey<FormState>();
      _clave.clear();
      _nombre.clear();
      _oculta = true;
      _mensaje = mensaje;
      _esError = false;
    });
  }

  @override
  void dispose() {
    _nombre.dispose();
    _correo.dispose();
    _clave.dispose();
    super.dispose();
  }

  Future<void> _enviar({bool conGoogle = false}) async {
    if (_enviando || (!conGoogle && !_formulario.currentState!.validate())) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _enviando = true;
      _mensaje = null;
    });
    final correo = _correo.text.trim();
    try {
      if (conGoogle) {
        await widget.servicio.entrarConGoogle();
        return;
      }
      switch (_paso) {
        case _Paso.entrar:
          await widget.servicio.entrar(correo, _clave.text);
          TextInput.finishAutofillContext();
        case _Paso.alta:
          final conectada = await widget.servicio.registrar(
            _nombre.text.trim(),
            correo,
            _clave.text,
          );
          TextInput.finishAutofillContext();
          if (mounted && !conectada) {
            _ir(
              _Paso.entrar,
              mensaje: 'Revisa tu correo para confirmar la cuenta y entrar.',
            );
          }
        case _Paso.pedirEnlace:
          await widget.servicio.pedirEnlace(correo);
          if (mounted) {
            _ir(
              _Paso.entrar,
              mensaje: 'Si hay una cuenta con ese correo, recibirás un enlace. Ábrelo en este mismo navegador o dispositivo.',
            );
          }
        case _Paso.cambiarClave:
          await widget.servicio.cambiarClave(
            widget.recuperacion!.id,
            _clave.text,
          );
          TextInput.finishAutofillContext();
          if (mounted) widget.alCambiarClave();
      }
    } catch (causa) {
      if (!mounted) return;
      final error = interpretarErrorCuenta(causa);
      if (error is SesionCaducada && widget.recuperacion != null) {
        widget.alCaducar();
      } else {
        setState(() {
          _mensaje = error.mensaje;
          _esError = true;
        });
      }
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  bool get _esClaveNueva => _paso == _Paso.alta || _paso == _Paso.cambiarClave;

  void _volver() {
    if (_enviando) return;
    if (_paso != _Paso.entrar && _paso != _Paso.cambiarClave) {
      _ir(_Paso.entrar);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (titulo, accion) = switch (_paso) {
      _Paso.entrar => ('Entrar al club', 'Entrar'),
      _Paso.alta => ('Ficha de inscripción', 'Crear cuenta'),
      _Paso.pedirEnlace => ('Recuperar acceso', 'Enviar enlace'),
      _Paso.cambiarClave => ('Nueva contraseña', 'Guardar contraseña'),
    };
    final descripcion = switch (_paso) {
      _Paso.entrar => 'Con la cuenta que usas en el equipo.',
      _Paso.alta =>
        'Rellénala una vez; luego te unes a las temporadas con un código.',
      _Paso.pedirEnlace =>
        'Te enviaremos un enlace para cambiar tu contraseña.',
      _Paso.cambiarClave =>
        'Elige una contraseña para ${widget.recuperacion!.correo}.',
    };
    final amplio = MediaQuery.sizeOf(context).width >= anchoAmplio;
    final pestanas = _paso == _Paso.cambiarClave
        ? null
        : _Pestanas(
            paso: _paso,
            vertical: amplio,
            alElegir: _enviando ? null : _ir,
          );
    // Al inscribirte se ve la carta con la que empiezas.
    final carta = _paso != _Paso.alta
        ? null
        : ListenableBuilder(
            listenable: _nombre,
            builder: (context, _) => CartaJugador(
              DatosCarta(
                nombre: _nombre.text.trim().isEmpty
                    ? 'Tú'
                    : _nombre.text.trim(),
                posicion: 'NUE',
              ),
              ancho: 190,
            ),
          );
    final cuerpo = MarcoClub(
      foto: 'recursos/imagenes/acceso.jpg',
      titulo: titulo,
      descripcion: descripcion,
      encima: amplio ? null : pestanas,
      lado: !amplio || pestanas == null
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 28,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 48),
                  child: pestanas,
                ),
                if (carta != null) ...[
                  Center(child: carta),
                  const Text(
                    'Así empieza tu carta: plata, al día. Cambia con lo que '
                    'pagues y te toque en cada temporada.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: TemaSquadra.mano,
                      fontSize: 17,
                      color: TemaSquadra.tenue,
                    ),
                  ),
                ],
              ],
            ),
      child: AutofillGroup(
        onDisposeAction: AutofillContextAction.cancel,
        child: Form(
          key: _formulario,
          autovalidateMode: AutovalidateMode.onUserInteraction,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_paso == _Paso.alta) ...[
                TextFormField(
                  controller: _nombre,
                  enabled: !_enviando,
                  decoration: const InputDecoration(
                    labelText: 'Nombre visible',
                    prefixIcon: Icon(Icons.badge_outlined),
                  ),
                  autofillHints: const [AutofillHints.nickname],
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.next,
                  validator: validarNombre,
                ),
                const SizedBox(height: 16),
              ],
              if (_paso != _Paso.cambiarClave) ...[
                TextFormField(
                  controller: _correo,
                  enabled: !_enviando,
                  autocorrect: false,
                  autofillHints: const [AutofillHints.email],
                  keyboardType: TextInputType.emailAddress,
                  textInputAction: _paso == _Paso.pedirEnlace
                      ? TextInputAction.done
                      : TextInputAction.next,
                  onFieldSubmitted: _paso == _Paso.pedirEnlace
                      ? (_) => _enviar()
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'Correo electrónico',
                    prefixIcon: Icon(Icons.alternate_email),
                  ),
                  validator: (valor) =>
                      RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                          .hasMatch(valor?.trim() ?? '')
                      ? null
                      : 'Escribe un correo válido.',
                ),
                const SizedBox(height: 16),
              ],
              if (_paso != _Paso.pedirEnlace)
                TextFormField(
                  controller: _clave,
                  enabled: !_enviando,
                  autocorrect: false,
                  enableSuggestions: false,
                  obscureText: _oculta,
                  autofillHints: [
                    _esClaveNueva
                        ? AutofillHints.newPassword
                        : AutofillHints.password,
                  ],
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _enviar(),
                  decoration: InputDecoration(
                    labelText: 'Contraseña',
                    prefixIcon: const Icon(Icons.lock_outline),
                    helperText: _esClaveNueva ? 'Al menos 6 caracteres' : null,
                    suffixIcon: IconButton(
                      tooltip: _oculta
                          ? 'Mostrar contraseña'
                          : 'Ocultar contraseña',
                      onPressed: () => setState(() => _oculta = !_oculta),
                      icon: Icon(
                        _oculta
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                      ),
                    ),
                  ),
                  validator: (valor) {
                    if (valor == null || valor.isEmpty) {
                      return 'Escribe tu contraseña.';
                    }
                    if (_esClaveNueva && valor.length < 6) {
                      return 'Usa al menos 6 caracteres.';
                    }
                    return null;
                  },
                ),
              if (_paso == _Paso.entrar)
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: _enviando ? null : () => _ir(_Paso.pedirEnlace),
                    child: const Text('¿Olvidaste tu contraseña?'),
                  ),
                ),
              if (_mensaje != null) ...[
                const SizedBox(height: 10),
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _mensaje!,
                    style: TextStyle(
                      color: _esError
                          ? Theme.of(context).colorScheme.error
                          : null,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _enviando ? null : _enviar,
                child: _enviando
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          semanticsLabel: 'Enviando',
                        ),
                      )
                    : Text(accion),
              ),
              if (_paso == _Paso.entrar || _paso == _Paso.alta) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _enviando ? null : () => _enviar(conGoogle: true),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: const Color(0xff1f1f1f),
                    side: const BorderSide(color: Color(0xff747775)),
                    minimumSize: const Size(0, 48),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    textStyle: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  icon: Image.asset(
                    'recursos/imagenes/google-g.png',
                    width: 20,
                    height: 20,
                    fit: BoxFit.contain,
                    excludeFromSemantics: true,
                  ),
                  label: const Text('Continuar con Google'),
                ),
              ],
              if (_paso != _Paso.cambiarClave) ...[
                const SizedBox(height: 8),
                TextButton(
                  onPressed: _enviando
                      ? null
                      : () => _ir(
                          _paso == _Paso.entrar ? _Paso.alta : _Paso.entrar,
                        ),
                  child: Text(
                    _paso == _Paso.entrar
                        ? 'Crear una cuenta'
                        : 'Volver al acceso',
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
    return PopScope(
      canPop:
          (_paso == _Paso.entrar || _paso == _Paso.cambiarClave) && !_enviando,
      onPopInvokedWithResult: (salio, _) {
        if (!salio) _volver();
      },
      child: cuerpo,
    );
  }
}

String? validarNombre(String? valor) {
  final nombre = valor?.trim() ?? '';
  if (nombre.isEmpty) return 'Escribe el nombre que verá tu equipo.';
  if (nombre.runes.length > 100) return 'Usa un máximo de 100 caracteres.';
  return null;
}

/// Pestañas de la carpeta de acceso: en portátil, en columna junto a la hoja;
/// en móvil, en fila encima.
class _Pestanas extends StatelessWidget {
  const _Pestanas({
    required this.paso,
    required this.vertical,
    required this.alElegir,
  });

  final _Paso paso;
  final bool vertical;
  final void Function(_Paso)? alElegir;

  static const _pasos = [
    (_Paso.entrar, 'Acceso'),
    (_Paso.alta, 'Inscripción'),
  ];

  @override
  Widget build(BuildContext context) {
    if (!vertical) {
      return Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final (p, etiqueta) in _pasos)
            ChoiceChip(
              label: Text(etiqueta),
              selected: p == paso,
              // Activo aunque sea el actual, para que no parezca desactivado.
              onSelected: alElegir == null
                  ? null
                  : (_) => p == paso ? null : alElegir!(p),
            ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      spacing: 8,
      children: [
        for (final (p, etiqueta) in _pasos)
          Semantics(
            selected: p == paso,
            button: true,
            child: Material(
              color: p == paso ? TemaSquadra.pista : TemaSquadra.superficie,
              shape: const RoundedRectangleBorder(
                borderRadius: BorderRadius.horizontal(
                  left: Radius.circular(10),
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: alElegir == null || p == paso
                    ? null
                    : () => alElegir!(p),
                child: Container(
                  width: p == paso ? 200 : 186,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 13,
                  ),
                  decoration: const BoxDecoration(
                    border: Border(
                      left: BorderSide(color: TemaSquadra.accion, width: 4),
                    ),
                  ),
                  child: Text(
                    etiqueta,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: p == paso ? TemaSquadra.tinta : TemaSquadra.tenue,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
