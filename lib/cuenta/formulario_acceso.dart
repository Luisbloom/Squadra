import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:squadra/cuenta/que_es_squadra.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/cuenta/textos_legales.dart';
import 'package:squadra/plantilla/carta_jugador.dart';
import 'package:squadra/tema/carpeta.dart';
import 'package:squadra/tema/marco_club.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:url_launcher/url_launcher.dart';

enum _Paso { entrar, alta, pedirEnlace, cambiarClave }

class FormularioAcceso extends StatefulWidget {
  const FormularioAcceso({
    super.key,
    required this.servicio,
    this.recuperacion,
    this.avisoInicial,
    required this.alCambiarClave,
    required this.alCaducar,
    this.abrirEnlace = launchUrl,
  });
  final ServicioCuenta servicio;
  final SesionCuenta? recuperacion;
  final String? avisoInicial;
  final VoidCallback alCambiarClave;
  final VoidCallback alCaducar;
  final Future<bool> Function(Uri) abrirEnlace;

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
  bool _acepta = false;

  void _ir(_Paso paso, {String? mensaje}) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _paso = paso;
      _formulario = GlobalKey<FormState>();
      _clave.clear();
      _nombre.clear();
      _oculta = true;
      _acepta = false;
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
              ancho: 150,
            ),
          );
    final cabecera = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Semantics(
          header: true,
          child: Text(
            titulo.toUpperCase(),
            style: TextStyle(
              fontFamily: TemaSquadra.titular,
              fontSize: amplio ? 34 : 30,
              letterSpacing: .5,
              color: TemaSquadra.tinta,
            ),
          ),
        ),
        Text(
          descripcion,
          style: const TextStyle(fontSize: 16, color: TemaSquadra.tenue),
        ),
      ],
    );
    final formulario = AutofillGroup(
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
            if (_paso == _Paso.alta) ...[
              const SizedBox(height: 12),
              FormField<bool>(
                // Lo exige el RGPD: 14 años es la edad del consentimiento
                // digital en España (art. 7 LOPDGDD).
                validator: (_) => _acepta
                    ? null
                    : 'Para crear la cuenta tienes que aceptarlo.',
                builder: (campo) => Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    CheckboxListTile(
                      value: _acepta,
                      onChanged: _enviando
                          ? null
                          : (valor) {
                              setState(() => _acepta = valor ?? false);
                              campo.didChange(_acepta);
                            },
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Tengo 14 años o más y acepto los Términos de uso y la Política de privacidad.',
                        style: TextStyle(fontSize: 15),
                      ),
                    ),
                    if (campo.errorText != null)
                      Text(
                        campo.errorText!,
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    EnlacesLegales(abrir: widget.abrirEnlace),
                  ],
                ),
              ),
            ],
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
              const ExcludeSemantics(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 14),
                  child: Row(
                    spacing: 12,
                    children: [
                      Expanded(child: Divider(color: TemaSquadra.borde)),
                      Text(
                        'o',
                        style: TextStyle(
                          fontSize: 13,
                          color: TemaSquadra.icono,
                        ),
                      ),
                      Expanded(child: Divider(color: TemaSquadra.borde)),
                    ],
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: _enviando ? null : () => _enviar(conGoogle: true),
                style: OutlinedButton.styleFrom(
                  // Botón de Google en su versión oscura neutra.
                  backgroundColor: const Color(0xff131314),
                  foregroundColor: const Color(0xffe3e3e3),
                  side: const BorderSide(color: Color(0xff8e918f)),
                  minimumSize: const Size(0, 50),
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
              const SizedBox(height: 8),
              const Text(
                'Si continúas con Google, confirmas que tienes 14 años o más y aceptas los Términos de uso y la Política de privacidad.',
                style: TextStyle(fontSize: 13, color: TemaSquadra.tenue),
              ),
              if (_paso == _Paso.entrar)
                EnlacesLegales(abrir: widget.abrirEnlace),
            ],
            if (_paso != _Paso.cambiarClave) ...[
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    _paso == _Paso.entrar
                        ? '¿No tienes cuenta?'
                        : '¿Ya tienes cuenta?',
                    style: const TextStyle(
                      fontSize: 15,
                      color: TemaSquadra.tenue,
                    ),
                  ),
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
              ),
            ],
          ],
        ),
      ),
    );
    final hoja = ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 380),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 18,
        children: [
          if (carta != null && amplio) Center(child: carta),
          cabecera,
          formulario,
        ],
      ),
    );
    // Quien llega sin conocer la app ve qué es antes de entrar o inscribirse:
    // en portátil, un panel a la izquierda; en móvil, plegable encima.
    final presenta = _paso == _Paso.entrar || _paso == _Paso.alta;
    final marca = Row(
      spacing: 12,
      children: [
        MarcaSquadra(tamano: amplio ? 40 : 34),
        Text(
          'SQUADRA',
          style: TextStyle(
            fontFamily: TemaSquadra.titular,
            fontSize: amplio ? 26 : 22,
            letterSpacing: 2,
            color: TemaSquadra.tinta,
          ),
        ),
      ],
    );
    final cuerpo = amplio
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // El panel mide lo que su contenido (640 + márgenes); el resto
              // es foto y formulario, así no queda un hueco oscuro vacío.
              SizedBox(
                width: min(768, MediaQuery.sizeOf(context).width * .6),
                child: DecoratedBox(
                  // Casi opaco: la foto del pabellón apenas asoma por detrás.
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xf222262d), Color(0xe614171c)],
                      stops: [0, .7],
                    ),
                    border: Border(right: BorderSide(color: TemaSquadra.borde)),
                  ),
                  // La marca arriba y el texto centrado en el alto que sobra
                  // (una Column con alto mínimo reparte el espacio libre).
                  child: LayoutBuilder(
                    builder: (context, limites) => SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(64, 56, 64, 56),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: limites.maxHeight - 112,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          spacing: 36,
                          children: [
                            marca,
                            if (presenta) const QueEsSquadra(),
                            // Contrapeso de la marca para centrar el texto.
                            const SizedBox(height: 40),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.all(48),
                    child: hoja,
                  ),
                ),
              ),
            ],
          )
        : SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(22, 28, 22, 36),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 22,
              children: [
                marca,
                if (presenta) const QueEsSquadra(plegable: true),
                hoja,
              ],
            ),
          );
    return PopScope(
      canPop:
          (_paso == _Paso.entrar || _paso == _Paso.cambiarClave) && !_enviando,
      onPopInvokedWithResult: (salio, _) {
        if (!salio) _volver();
      },
      child: ColorSeccion(
        color: TemaSquadra.accion,
        child: Scaffold(
          backgroundColor: TemaSquadra.fondo,
          body: Stack(
            fit: StackFit.expand,
            children: [
              Image.asset(
                'recursos/imagenes/acceso.jpg',
                fit: BoxFit.cover,
                alignment: const Alignment(.4, 0),
                excludeFromSemantics: true,
              ),
              // Velo oscuro para que el formulario se lea sobre la foto.
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: amplio ? Alignment.centerLeft : Alignment.topCenter,
                    end: amplio
                        ? Alignment.centerRight
                        : Alignment.bottomCenter,
                    colors: const [Color(0xf014171c), Color(0xc414171c)],
                  ),
                ),
              ),
              SafeArea(child: cuerpo),
            ],
          ),
        ),
      ),
    );
  }
}

String? validarNombre(String? valor) {
  final nombre = valor?.trim() ?? '';
  if (nombre.isEmpty) return 'Escribe el nombre que verá tu equipo.';
  if (nombre.runes.length > 100) return 'Usa un máximo de 100 caracteres.';
  return null;
}
