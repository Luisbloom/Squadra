import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:squadra/comun/fecha.dart';
import 'package:squadra/comun/identificador.dart';
import 'package:squadra/cuenta/servicio_cuenta.dart';
import 'package:squadra/equipo/servicio_equipo.dart';
import 'package:squadra/gastos/gasto.dart';
import 'package:squadra/gastos/reparto.dart';
import 'package:squadra/gastos/servicio_gastos.dart';
import 'package:squadra/tema/marco_club.dart';
import 'package:squadra/tema/tema_squadra.dart';
import 'package:squadra/temporadas/modelo_temporada.dart';
import 'package:squadra/temporadas/servicio_temporadas.dart';

class FormularioGasto extends StatefulWidget {
  const FormularioGasto({
    super.key,
    required this.cuenta,
    required this.temporada,
    required this.miembros,
    required this.alCaducar,
    required this.alCambiarPermiso,
    this.servicio,
    this.original,
  });

  final String cuenta;
  final Temporada temporada;
  final List<MiembroEquipo> miembros;
  final ServicioGastos? servicio;
  final Gasto? original;
  final VoidCallback alCaducar, alCambiarPermiso;

  @override
  State<FormularioGasto> createState() => _FormularioGastoState();
}

class _FormularioGastoState extends State<FormularioGasto> {
  final _formulario = GlobalKey<FormState>();
  late final _servicio = widget.servicio ?? GastosSupabase();
  // Un reintento conserva el identificador del gasto.
  late final _id = nuevoIdentificador();
  final _concepto = TextEditingController();
  final _importe = TextEditingController();
  final _fecha = TextEditingController(text: mostrarFecha(DateTime.now()));
  CategoriaGasto? _categoria;
  late var _pagador = widget.cuenta;
  var _personalizado = false;
  final _orden = <String>[];
  late final _partes = {
    for (final m in widget.miembros) m.usuarioId: TextEditingController(),
  };
  bool _guardando = false, _intentado = false;
  ErrorCuenta? _error;
  bool get _editable => !_guardando && _error is! TemporadaSoloLectura;

  @override
  void initState() {
    super.initState();
    final original = widget.original;
    if (original == null) return;
    _concepto.text = original.concepto;
    _importe.text = eurosEditables(original.importe);
    _fecha.text = mostrarFecha(original.fecha);
    _categoria = original.categoria;
    _pagador = original.pagadorId;
    _personalizado = original.personalizado;
    for (final parte in original.partes) {
      _orden.add(parte.usuarioId);
      _partes[parte.usuarioId]!.text = eurosEditables(parte.importe);
    }
  }

  @override
  void dispose() {
    for (final campo in [_concepto, _importe, _fecha, ..._partes.values]) {
      campo.dispose();
    }
    super.dispose();
  }

  int? get _total => leerEuros(_importe.text);

  List<int?> get _importes => _personalizado
      ? [for (final id in _orden) leerEuros(_partes[id]!.text)]
      : repartirIgual(_total ?? 0, _orden.length);

  String? get _errorReparto {
    final total = _total;
    if (total == null || total <= 0) return null;
    return validarReparto(total, _importes);
  }

  void _marcar(String usuarioId, bool marcado) => setState(() {
    marcado ? _orden.add(usuarioId) : _orden.remove(usuarioId);
  });

  Future<void> _guardar() async {
    if (!_editable) return;
    setState(() => _intentado = true);
    final valido = _formulario.currentState!.validate();
    if (!valido || _categoria == null || _errorReparto != null) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _guardando = true;
      _error = null;
    });
    final importes = _importes;
    final gasto = Gasto(
      id: widget.original?.id ?? _id,
      autorId: widget.original?.autorId ?? widget.cuenta,
      revision: widget.original?.revision ?? 0,
      pagadorId: _pagador,
      concepto: _concepto.text.trim(),
      importe: _total!,
      fecha: leerFecha(_fecha.text)!,
      categoria: _categoria!,
      personalizado: _personalizado,
      partes: [
        for (var i = 0; i < _orden.length; i++)
          (usuarioId: _orden[i], importe: importes[i]!),
      ],
    );
    try {
      if (widget.original == null) {
        await _servicio.guardar(widget.cuenta, widget.temporada.id, gasto);
      } else {
        await _servicio.rectificar(
          widget.cuenta,
          widget.temporada.id,
          gasto,
          _id,
        );
      }
      if (mounted) Navigator.pop(context, gasto);
    } catch (causa) {
      if (!mounted) return;
      final error = interpretarErrorGasto(causa);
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

  Future<void> _elegirFecha() async {
    final elegida = await showDatePicker(
      context: context,
      useRootNavigator: false,
      initialDate: leerFecha(_fecha.text) ?? DateTime.now(),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (mounted && elegida != null) _fecha.text = mostrarFecha(elegida);
  }

  @override
  Widget build(BuildContext context) {
    final textos = Theme.of(context).textTheme;
    final importes = _importes;
    final errorReparto = _errorReparto;
    final suma = importes.fold<int>(0, (a, b) => a + (b ?? 0));
    return PopScope(
      canPop: !_guardando,
      child: MarcoClub(
        color: TemaSquadra.colorGastos,
        panel: true,
        lateral: true,
        titulo: widget.original == null ? 'Nuevo gasto' : 'Rectificar gasto',
        descripcion: widget.original == null
            ? 'Importes en euros. Quien registra el gasto puede ser distinto de quien lo pagó.'
            : 'La versión anterior quedará en el historial del gasto.',
        etiquetaVolver: 'Volver a los gastos',
        alVolver: _guardando ? null : () => Navigator.pop(context),
        child: Form(
          key: _formulario,
          autovalidateMode: AutovalidateMode.onUserInteractionIfError,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 16,
            children: [
              TextFormField(
                controller: _concepto,
                enabled: _editable,
                inputFormatters: [LengthLimitingTextInputFormatter(120)],
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(labelText: 'Concepto'),
                validator: (valor) => (valor ?? '').trim().isEmpty
                    ? 'Escribe el concepto del gasto.'
                    : null,
              ),
              TextFormField(
                controller: _importe,
                enabled: _editable,
                textInputAction: TextInputAction.next,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                style: const TextStyle(fontFeatures: TemaSquadra.cifras),
                decoration: const InputDecoration(
                  labelText: 'Importe',
                  suffixText: '€',
                  hintText: '0,00',
                ),
                onChanged: (_) => setState(() {}),
                validator: (valor) {
                  final total = leerEuros(valor ?? '');
                  if (total == null) {
                    return 'Escribe un importe como 10,50.';
                  }
                  if (total <= 0) return 'El importe debe ser positivo.';
                  return null;
                },
              ),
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
                validator: (valor) => leerFecha(valor ?? '') == null
                    ? 'Escribe una fecha válida en formato dd/mm/aaaa.'
                    : null,
              ),
              DropdownButtonFormField<String>(
                initialValue:
                    widget.miembros.any((m) => m.usuarioId == _pagador)
                    ? _pagador
                    : null,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Pagó'),
                items: [
                  for (final m in widget.miembros)
                    DropdownMenuItem(
                      value: m.usuarioId,
                      child: Text(
                        m.usuarioId == widget.cuenta
                            ? '${m.nombre} (tú)'
                            : m.nombre,
                      ),
                    ),
                ],
                validator: (valor) =>
                    valor == null ? 'Indica quién pagó.' : null,
                onChanged: _editable
                    ? (id) => setState(() => _pagador = id!)
                    : null,
              ),
              Semantics(
                container: true,
                label: 'Categoría',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    Text('Categoría', style: textos.labelMedium),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final tipo in CategoriaGasto.values)
                          ChoiceChip(
                            label: Text(tipo.etiqueta),
                            selected: _categoria == tipo,
                            onSelected: _editable
                                ? (_) => setState(() => _categoria = tipo)
                                : null,
                          ),
                      ],
                    ),
                    if (_intentado && _categoria == null)
                      Text(
                        'Elige una categoría.',
                        style: textos.bodySmall?.copyWith(
                          color: TemaSquadra.error,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 4),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                runSpacing: 8,
                children: [
                  Semantics(
                    header: true,
                    child: Text('Reparto', style: textos.titleMedium),
                  ),
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(
                        value: false,
                        label: Text('A partes iguales'),
                      ),
                      ButtonSegment(value: true, label: Text('Personalizado')),
                    ],
                    selected: {_personalizado},
                    onSelectionChanged: _editable
                        ? (valor) =>
                              setState(() => _personalizado = valor.single)
                        : null,
                  ),
                ],
              ),
              Card(
                child: Column(
                  children: [
                    for (final (i, m) in widget.miembros.indexed) ...[
                      if (i > 0) const Divider(),
                      _FilaParticipante(
                        miembro: m,
                        posicion: _orden.indexOf(m.usuarioId),
                        importe: _orden.contains(m.usuarioId)
                            ? importes[_orden.indexOf(m.usuarioId)]
                            : null,
                        personalizado: _personalizado,
                        campo: _partes[m.usuarioId]!,
                        editable: _editable,
                        alMarcar: (marcado) => _marcar(m.usuarioId, marcado),
                        alCambiar: () => setState(() {}),
                      ),
                    ],
                  ],
                ),
              ),
              Semantics(
                liveRegion: true,
                child: Text(
                  _orden.isEmpty
                      ? 'Marca quién comparte el gasto. Los céntimos sobrantes '
                            'se asignan en el orden de selección.'
                      : 'Suma ${euros(suma)} de ${euros(_total ?? 0)}.'
                            '${errorReparto == null ? '' : ' $errorReparto'}',
                  style: textos.bodySmall?.copyWith(
                    fontFeatures: TemaSquadra.cifras,
                    color:
                        _intentado && (errorReparto != null || _orden.isEmpty)
                        ? TemaSquadra.error
                        : null,
                  ),
                ),
              ),
              if (_error != null)
                Semantics(
                  liveRegion: true,
                  child: Text(
                    _error!.mensaje,
                    style: const TextStyle(color: TemaSquadra.error),
                  ),
                ),
              if (_guardando)
                const LinearProgressIndicator(
                  semanticsLabel: 'Guardando gasto',
                ),
              if (_error is TemporadaSoloLectura)
                FilledButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Volver a los gastos'),
                )
              else
                FilledButton(
                  onPressed: _editable ? _guardar : null,
                  child: Text(
                    widget.original == null
                        ? 'Guardar gasto'
                        : 'Guardar rectificación',
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilaParticipante extends StatelessWidget {
  const _FilaParticipante({
    required this.miembro,
    required this.posicion,
    required this.importe,
    required this.personalizado,
    required this.campo,
    required this.editable,
    required this.alMarcar,
    required this.alCambiar,
  });

  final MiembroEquipo miembro;

  /// Índice en el orden de selección, o -1 si no participa.
  final int posicion;
  final int? importe;
  final bool personalizado, editable;
  final TextEditingController campo;
  final ValueChanged<bool> alMarcar;
  final VoidCallback alCambiar;

  @override
  Widget build(BuildContext context) {
    final marcado = posicion >= 0;
    final (fondo, tinta) = TemaSquadra.tonoPersona(miembro.usuarioId);
    return InkWell(
      onTap: editable ? () => alMarcar(!marcado) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: Row(
          children: [
            Checkbox(
              value: marcado,
              onChanged: editable ? (valor) => alMarcar(valor!) : null,
              semanticLabel: marcado
                  ? '${miembro.nombre}, participante ${posicion + 1}'
                  : miembro.nombre,
            ),
            CircleAvatar(
              radius: 15,
              backgroundColor: fondo,
              foregroundColor: tinta,
              child: ExcludeSemantics(
                child: Text(
                  miembro.nombre.characters.firstOrNull?.toUpperCase() ?? '·',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                marcado ? '${posicion + 1}. ${miembro.nombre}' : miembro.nombre,
              ),
            ),
            if (marcado && personalizado)
              Semantics(
                label: 'Parte de ${miembro.nombre}',
                child: SizedBox(
                  width: 104,
                  child: TextFormField(
                    controller: campo,
                    enabled: editable,
                    textAlign: TextAlign.end,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    style: const TextStyle(fontFeatures: TemaSquadra.cifras),
                    decoration: const InputDecoration(
                      isDense: true,
                      suffixText: '€',
                      hintText: '0,00',
                    ),
                    onChanged: (_) => alCambiar(),
                    validator: (valor) => leerEuros(valor ?? '') == null
                        ? 'Importe no válido.'
                        : null,
                  ),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(
                  importe == null ? '—' : euros(importe!),
                  style: TextStyle(
                    fontWeight: marcado ? FontWeight.w600 : FontWeight.w400,
                    color: marcado ? TemaSquadra.tinta : TemaSquadra.tenue,
                    fontFeatures: TemaSquadra.cifras,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
