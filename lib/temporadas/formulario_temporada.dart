import 'package:squadra/tema/carpeta.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:squadra/comun/fecha.dart';
import 'package:squadra/comun/identificador.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/tema/marco_club.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';

class FormularioTemporada extends StatefulWidget {
  const FormularioTemporada({
    super.key,
    required this.usuarioId,
    required this.alCaducar,
    this.temporada,
    this.servicio,
  });
  final String usuarioId;
  final VoidCallback alCaducar;
  final Temporada? temporada;
  final ServicioTemporadas? servicio;

  @override
  State<FormularioTemporada> createState() => _FormularioTemporadaState();
}

class _FormularioTemporadaState extends State<FormularioTemporada> {
  final _formulario = GlobalKey<FormState>();
  late final _servicio = widget.servicio ?? TemporadasSupabase();
  late final _datos = widget.temporada?.datos;
  late final _nombre = TextEditingController(text: _datos?.nombre);
  late final _equipo = TextEditingController(text: _datos?.equipo);
  late final _sede = TextEditingController(text: _datos?.sede);
  late final _inicio = TextEditingController(
    text: mostrarFecha(_datos?.inicio),
  );
  late final _fin = TextEditingController(text: mostrarFecha(_datos?.fin));
  late final _descripcion = TextEditingController(text: _datos?.descripcion);
  bool _guardando = false;
  // Mismo id en cada reintento: si se perdió la respuesta, no se duplica.
  final _idNueva = nuevoIdentificador();
  ErrorCuenta? _error;
  bool get _permiteEscribir => !_guardando && _error is! TemporadaSoloLectura;

  @override
  void dispose() {
    for (final campo in [
      _nombre,
      _equipo,
      _sede,
      _inicio,
      _fin,
      _descripcion,
    ]) {
      campo.dispose();
    }
    super.dispose();
  }

  Future<void> _guardar() async {
    if (!_permiteEscribir || !_formulario.currentState!.validate()) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _guardando = true;
      _error = null;
    });
    final datos = DatosTemporada(
      nombre: _nombre.text.trim(),
      equipo: _equipo.text.trim(),
      sede: _sede.text.trim(),
      inicio: leerFecha(_inicio.text)!,
      fin: leerFecha(_fin.text)!,
      descripcion: _descripcion.text.trim().isEmpty
          ? null
          : _descripcion.text.trim(),
    );
    try {
      var id = widget.temporada?.id;
      if (id == null) {
        id = await _servicio.crear(widget.usuarioId, datos, id: _idNueva);
      } else {
        await _servicio.editar(widget.usuarioId, id, datos);
      }
      if (mounted) Navigator.of(context).pop(id);
    } catch (causa) {
      if (!mounted) return;
      final error = interpretarErrorTemporada(causa);
      if (error is SesionCaducada) {
        widget.alCaducar();
      } else {
        setState(() {
          _error = error;
          _guardando = false;
        });
      }
    }
  }

  Widget _campo(
    TextEditingController controlador,
    String etiqueta,
    String error,
  ) => TextFormField(
    controller: controlador,
    enabled: _permiteEscribir,
    inputFormatters: [LengthLimitingTextInputFormatter(120)],
    textCapitalization: TextCapitalization.sentences,
    textInputAction: TextInputAction.next,
    decoration: InputDecoration(labelText: etiqueta),
    validator: (valor) => (valor ?? '').trim().isEmpty ? error : null,
  );

  Widget _fecha(TextEditingController controlador, {required bool esFin}) {
    final etiqueta = esFin ? 'Fecha de fin' : 'Fecha de inicio';
    return TextFormField(
      controller: controlador,
      enabled: _permiteEscribir,
      keyboardType: TextInputType.datetime,
      textInputAction: TextInputAction.next,
      decoration: InputDecoration(
        labelText: etiqueta,
        hintText: 'dd/mm/aaaa',
        suffixIcon: IconButton(
          tooltip: 'Elegir ${etiqueta.toLowerCase()}',
          onPressed: !_permiteEscribir
              ? null
              : () async {
                  FocusManager.instance.primaryFocus?.unfocus();
                  final seleccion = await showDatePicker(
                    context: context,
                    useRootNavigator: false,
                    initialDate:
                        leerFecha(controlador.text) ??
                        leerFecha(_inicio.text) ??
                        DateTime.now(),
                    firstDate: DateTime(1),
                    lastDate: DateTime(9999, 12, 31),
                    helpText: etiqueta,
                  );
                  if (mounted && seleccion != null) {
                    controlador.text = mostrarFecha(seleccion);
                  }
                },
          icon: const Icon(Icons.calendar_today_outlined),
        ),
      ),
      validator: (valor) {
        if (valor == null || valor.trim().isEmpty) {
          return 'Indica la ${etiqueta.toLowerCase()}.';
        }
        final fecha = leerFecha(valor);
        if (fecha == null) {
          return 'Escribe una fecha válida en formato dd/mm/aaaa.';
        }
        final inicio = leerFecha(_inicio.text);
        if (esFin && inicio != null && fecha.isBefore(inicio)) {
          return 'El fin debe ser igual o posterior al inicio.';
        }
        return null;
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final nueva = widget.temporada == null;
    return PopScope(
      canPop: !_guardando,
      child: MarcoClub(
        panel: true,
        color: TemaSquadra.accion,
        titulo: nueva ? 'Nueva temporada' : 'Editar temporada',
        descripcion: nueva
            ? 'Tú serás la persona responsable; después invitas al equipo.'
            : null,
        // Cómo quedará el bloque en Mis temporadas mientras escribes.
        lado: ListenableBuilder(
          listenable: Listenable.merge([
            _nombre,
            _equipo,
            _sede,
            _inicio,
            _fin,
          ]),
          builder: (context, _) {
            final inicio = leerFecha(_inicio.text);
            final fin = leerFecha(_fin.text);
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                const SizedBox(height: 30),
                SizedBox(
                  height: 200,
                  child: MosaicoPortada(
                    color: TemaSquadra.colorBalance,
                    titulo: _nombre.text.trim().isEmpty
                        ? 'Tu temporada'
                        : _nombre.text.trim(),
                    mayusculas: false,
                    subtitulo: [
                      if (_equipo.text.trim().isNotEmpty) _equipo.text.trim(),
                      if (_sede.text.trim().isNotEmpty) _sede.text.trim(),
                    ].join(' · '),
                    child: Align(
                      alignment: Alignment.bottomLeft,
                      child: FittedBox(
                        child: Text(
                          inicio == null || fin == null
                              ? 'FECHAS'
                              : '${fechaCorta(inicio)} – ${fechaCorta(fin)}'
                                    .toUpperCase(),
                          style: const TextStyle(
                            fontFamily: TemaSquadra.marcador,
                            fontWeight: FontWeight.w600,
                            fontSize: 40,
                            color: TemaSquadra.linea,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const Text(
                  'Así se verá en Mis temporadas.',
                  style: TextStyle(
                    fontFamily: TemaSquadra.mano,
                    fontSize: 17,
                    color: TemaSquadra.tenue,
                  ),
                ),
              ],
            );
          },
        ),
        alVolver: _guardando ? null : () => Navigator.pop(context),
        etiquetaVolver: 'Volver',
        child: Form(
          key: _formulario,
          autovalidateMode: AutovalidateMode.onUserInteractionIfError,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              _campo(
                _nombre,
                'Nombre de la temporada',
                'Escribe el nombre de la temporada.',
              ),
              _campo(
                _equipo,
                'Nombre del equipo',
                'Escribe el nombre del equipo.',
              ),
              _campo(_sede, 'Sede', 'Indica la sede del equipo.'),
              _fecha(_inicio, esFin: false),
              _fecha(_fin, esFin: true),
              TextFormField(
                controller: _descripcion,
                enabled: _permiteEscribir,
                inputFormatters: [LengthLimitingTextInputFormatter(1000)],
                minLines: 2,
                maxLines: 5,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  labelText: 'Descripción (opcional)',
                ),
              ),
              if (_error != null)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _error!.mensaje,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              if (_guardando)
                const LinearProgressIndicator(
                  semanticsLabel: 'Guardando temporada',
                ),
              if (_error is TemporadaSoloLectura)
                FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Volver a la ficha'),
                )
              else
                FilledButton(
                  onPressed: _guardando ? null : _guardar,
                  child: Text(nueva ? 'Crear temporada' : 'Guardar cambios'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
