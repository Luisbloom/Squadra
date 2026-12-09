import 'package:squadra/tema/tema_squadra.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:squadra/agenda/actividad.dart';
import 'package:squadra/agenda/servicio_agenda.dart';
import 'package:squadra/comun/fecha.dart';
import 'package:squadra/comun/identificador.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/tema/marco_club.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';

class FormularioActividad extends StatefulWidget {
  const FormularioActividad({
    super.key,
    required this.cuenta,
    required this.temporada,
    required this.diaInicial,
    required this.alCaducar,
    required this.alCambiarPermiso,
    this.actividad,
    this.servicio,
  });

  final String cuenta;
  final Temporada temporada;
  final DateTime diaInicial;
  final Actividad? actividad;
  final ServicioAgenda? servicio;
  final VoidCallback alCaducar, alCambiarPermiso;

  @override
  State<FormularioActividad> createState() => _FormularioActividadState();
}

class _FormularioActividadState extends State<FormularioActividad> {
  final _formulario = GlobalKey<FormState>();
  late final _servicio = widget.servicio ?? AgendaSupabase();
  late final _anterior = widget.actividad;
  late final _id = _anterior?.id ?? nuevoIdentificador();
  late final _titulo = TextEditingController(text: _anterior?.titulo);
  late final _fecha = TextEditingController(
    text: mostrarFecha(_anterior?.fecha ?? widget.diaInicial),
  );
  late final _inicio = TextEditingController(text: _anterior?.inicio);
  late final _fin = TextEditingController(text: _anterior?.fin);
  late final _convocatoria = TextEditingController(
    text: _anterior?.convocatoria,
  );
  late final _pabellon = TextEditingController(text: _anterior?.pabellon);
  late final _direccion = TextEditingController(text: _anterior?.direccion);
  late final _equipamiento = TextEditingController(
    text: _anterior?.equipamiento,
  );
  late final _notas = TextEditingController(text: _anterior?.notas);
  late var _categoria =
      _anterior?.categoria ?? CategoriaActividad.entrenamiento;
  bool _guardando = false;
  ErrorCuenta? _error;
  bool get _editable => !_guardando && _error is! TemporadaSoloLectura;

  @override
  void dispose() {
    for (final campo in [
      _titulo,
      _fecha,
      _inicio,
      _fin,
      _convocatoria,
      _pabellon,
      _direccion,
      _equipamiento,
      _notas,
    ]) {
      campo.dispose();
    }
    super.dispose();
  }

  Future<void> _guardar() async {
    if (!_editable || !_formulario.currentState!.validate()) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _guardando = true;
      _error = null;
    });
    String? opcional(TextEditingController controlador) {
      final texto = controlador.text.trim();
      return texto.isEmpty ? null : texto;
    }

    final actividad = Actividad(
      id: _id,
      autorId: _anterior?.autorId ?? widget.cuenta,
      titulo: _titulo.text.trim(),
      fecha: leerFecha(_fecha.text)!,
      inicio: normalizarHora(_inicio.text)!,
      fin: normalizarHora(_fin.text),
      convocatoria: normalizarHora(_convocatoria.text),
      categoria: _categoria,
      pabellon: opcional(_pabellon),
      direccion: opcional(_direccion),
      equipamiento: opcional(_equipamiento),
      notas: opcional(_notas),
    );
    try {
      await _servicio.guardar(
        widget.cuenta,
        widget.temporada.id,
        actividad,
        editar: _anterior != null,
      );
      if (mounted) Navigator.pop(context, actividad);
    } catch (causa) {
      if (!mounted) return;
      final error = interpretarErrorAgenda(causa);
      if (error is SesionCaducada) {
        widget.alCaducar();
        return;
      }
      if (error is TemporadaSoloLectura) widget.alCambiarPermiso();
      setState(() {
        _error = error;
        _guardando = false;
      });
    }
  }

  bool _enTemporada(DateTime fecha) =>
      !fecha.isBefore(widget.temporada.datos.inicio) &&
      !fecha.isAfter(widget.temporada.datos.fin);

  Future<void> _elegirFecha() async {
    final escrita = leerFecha(_fecha.text);
    final elegida = await showDatePicker(
      context: context,
      useRootNavigator: false,
      initialDate: escrita != null && _enTemporada(escrita)
          ? escrita
          : widget.diaInicial,
      firstDate: widget.temporada.datos.inicio,
      lastDate: widget.temporada.datos.fin,
    );
    if (mounted && elegida != null) _fecha.text = mostrarFecha(elegida);
  }

  Widget _hora(TextEditingController campo, String etiqueta) => TextFormField(
    controller: campo,
    enabled: _editable,
    keyboardType: TextInputType.datetime,
    textInputAction: TextInputAction.next,
    decoration: InputDecoration(
      labelText: etiqueta,
      hintText: 'hh:mm',
      suffixIcon: IconButton(
        tooltip: 'Elegir ${etiqueta.toLowerCase()}',
        icon: const Icon(Icons.schedule),
        onPressed: !_editable
            ? null
            : () async {
                final hora = normalizarHora(campo.text);
                final seleccion = await showTimePicker(
                  context: context,
                  useRootNavigator: false,
                  initialTime: hora == null
                      ? TimeOfDay.now()
                      : TimeOfDay(
                          hour: int.parse(hora.substring(0, 2)) % 24,
                          minute: int.parse(hora.substring(3, 5)),
                        ),
                  builder: (context, child) => MediaQuery(
                    data: MediaQuery.of(context)
                        .copyWith(alwaysUse24HourFormat: true),
                    child: child!,
                  ),
                );
                if (mounted && seleccion != null) {
                  campo.text =
                      '${seleccion.hour.toString().padLeft(2, '0')}:${seleccion.minute.toString().padLeft(2, '0')}';
                }
              },
      ),
    ),
    validator: (valor) {
      final texto = (valor ?? '').trim();
      if (texto.isEmpty) {
        return campo == _inicio ? 'Indica la hora de inicio.' : null;
      }
      final hora = normalizarHora(texto);
      if (hora == null) return 'Escribe una hora válida en formato hh:mm.';
      final inicio = normalizarHora(_inicio.text);
      if (campo == _fin && inicio != null && hora.compareTo(inicio) <= 0) {
        return 'El fin debe ser posterior al inicio, en el mismo día.';
      }
      return null;
    },
  );

  Widget _texto(
    TextEditingController campo,
    String etiqueta, {
    bool multilinea = false,
  }) => TextFormField(
    controller: campo,
    enabled: _editable,
    // Los mismos topes que la base de datos.
    inputFormatters: [
      LengthLimitingTextInputFormatter(
        multilinea ? 1000 : (campo == _direccion ? 200 : 120),
      ),
    ],
    textCapitalization: TextCapitalization.sentences,
    textInputAction: multilinea
        ? TextInputAction.newline
        : TextInputAction.next,
    minLines: multilinea ? 2 : 1,
    maxLines: multilinea ? 5 : 1,
    decoration: InputDecoration(labelText: etiqueta),
    validator: campo == _titulo
        ? (valor) => (valor ?? '').trim().isEmpty ? 'Escribe un título.' : null
        : null,
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_guardando,
    child: MarcoClub(
      panel: true,
      color: TemaSquadra.colorAgenda,
      titulo: _anterior == null ? 'Nueva actividad' : 'Editar actividad',
      descripcion: 'Hora local de ${widget.temporada.datos.sede}.',
      etiquetaVolver: 'Volver a la agenda',
      alVolver: _guardando ? null : () => Navigator.pop(context),
      child: Form(
        key: _formulario,
        autovalidateMode: AutovalidateMode.onUserInteractionIfError,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 16,
          children: [
            // El tipo arriba, como chips: se ve de un vistazo y se cambia de un toque.
            Semantics(
              container: true,
              label: 'Categoría',
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final tipo in CategoriaActividad.values)
                    ChoiceChip(
                      label: Text(tipo.etiqueta),
                      selected: _categoria == tipo,
                      onSelected: _editable
                          ? (_) => setState(() => _categoria = tipo)
                          : null,
                    ),
                ],
              ),
            ),
            _texto(_titulo, 'Título'),
            TextFormField(
              controller: _fecha,
              enabled: _editable,
              textInputAction: TextInputAction.next,
              keyboardType: TextInputType.datetime,
              decoration: InputDecoration(
                labelText: 'Fecha',
                hintText: 'dd/mm/aaaa',
                suffixIcon: IconButton(
                  onPressed: _editable ? _elegirFecha : null,
                  tooltip: 'Elegir fecha',
                  icon: const Icon(Icons.calendar_today_outlined),
                ),
              ),
              validator: (valor) {
                final dia = leerFecha(valor ?? '');
                if (dia == null) {
                  return 'Escribe una fecha válida en formato dd/mm/aaaa.';
                }
                if (!_enTemporada(dia)) {
                  return 'La fecha debe estar dentro de la temporada.';
                }
                return null;
              },
            ),
            _hora(_inicio, 'Hora de inicio'),
            _hora(_fin, 'Hora de fin (opcional)'),
            _hora(_convocatoria, 'Convocatoria (opcional)'),
            _texto(_pabellon, 'Pabellón (opcional)'),
            _texto(_direccion, 'Dirección (opcional)'),
            _texto(_equipamiento, 'Equipamiento (opcional)', multilinea: true),
            _texto(_notas, 'Notas (opcional)', multilinea: true),
            if (_error != null)
              Semantics(
                liveRegion: true,
                child: Text(
                  _error!.mensaje,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (_guardando)
              const LinearProgressIndicator(
                semanticsLabel: 'Guardando actividad',
              ),
            if (_error is TemporadaSoloLectura)
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Volver a la agenda'),
              )
            else
              FilledButton(
                onPressed: _editable ? _guardar : null,
                child: Text(
                  _anterior == null ? 'Crear actividad' : 'Guardar cambios',
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
